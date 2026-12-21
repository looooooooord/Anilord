import 'dart:async';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/domain/auth_failure.dart';
import 'package:anilord/features/auth/domain/auth_repository.dart';
import 'package:anilord/features/auth/domain/change_limits.dart';
import 'package:anilord/features/auth/domain/google_client_id.dart';
import 'package:anilord/features/auth/domain/google_failure_mapping.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository();

  final FirebaseAuth _auth = FirebaseAuth.instance;

  /// Replaced after a cache wipe, so the next read starts a fresh instance
  /// that cannot serve the previous account's documents.
  FirebaseFirestore? _firestoreInstance;

  FirebaseFirestore get _firestore =>
      _firestoreInstance ??= FirebaseFirestore.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;

  bool _googleInitialized = false;
  Future<AppUser>? _completionInFlight;
  bool _verificationInFlight = false;
  bool _resetInFlight = false;

  static String _normalizeEmail(String value) => value.trim().toLowerCase();

  /// Waits out the 60-second gate before a new mail is requested.
  Future<void> _checkCooldown(String key, Duration wait) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final int last = prefs.getInt(key) ?? 0;
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (last > 0 && now - last < wait.inMilliseconds) {
      throw const AuthTooManyRequestsFailure();
    }
  }

  /// Starts the gate only after the server accepted the request, so a send
  /// that failed can be retried at once instead of after a minute.
  Future<void> _recordCooldown(String key) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setInt(key, DateTime.now().millisecondsSinceEpoch);
  }

  /// Initializes the Google SDK once per process.
  ///
  /// On Android the app is identified by its package name and the SHA-1 of its
  /// signing certificate, so [kGoogleServerClientId] must be the *web* OAuth
  /// client of the same Firebase project (client_type 3 in google-services.json).
  /// `GoogleSignIn.instance.initialize` throws when called twice, and the
  /// plugin has no reset, so a failure here leaves the flag unset and the next
  /// attempt retries the initialization.
  Future<void> _ensureGoogle() async {
    if (_googleInitialized) return;
    try {
      await _googleSignIn.initialize(serverClientId: kGoogleServerClientId);
      _googleInitialized = true;
    } on GoogleSignInException catch (error) {
      DiagnosticsLog.instance.event(
        'auth',
        'google init failed code=${error.code.name} ${_short(error.description)}',
      );
      throw _googleFailure(error);
    } on Object catch (error) {
      DiagnosticsLog.instance.error('auth', error);
      throw const AuthGoogleConfigurationFailure();
    }
  }

  /// One place that turns a Google SDK failure into a typed, visible failure.
  ///
  /// `providerConfigurationError` is the one the SDK returns for a signing
  /// certificate that does not match the registered OAuth client (ApiException
  /// 10, DEVELOPER_ERROR), a missing `serverClientId`, or Play Services that is
  /// too old; `clientConfigurationError` is the missing server client id.
  /// Runs the Google chooser once and returns the ID token it produced. All
  /// Google entry points share this so the chooser and the null-token check
  /// cannot drift apart.
  Future<({GoogleSignInAccount account, String idToken})>
  _authenticateGoogle() async {
    await _ensureGoogle();
    try {
      final GoogleSignInAccount account = await _googleSignIn.authenticate();
      final String? idToken = account.authentication.idToken;
      if (idToken == null) {
        DiagnosticsLog.instance.event('auth', 'google auth has no idToken');
        throw const AuthGoogleMissingTokenFailure();
      }
      return (account: account, idToken: idToken);
    } on GoogleSignInException catch (error) {
      throw _googleFailure(error);
    }
  }

  AuthFailure _googleFailure(GoogleSignInException error) {
    final AuthFailure failure = googleFailureFor(error.code);
    DiagnosticsLog.instance.event(
      'auth',
      'google failed code=${error.code.name} -> ${failure.runtimeType} '
          'package=$kAndroidPackageName '
          'serverClientId=${kGoogleServerClientId.isEmpty ? 'missing' : 'set'} '
          '${_short(error.description)}',
    );
    return failure;
  }

  /// A short, log-safe slice of an SDK message (never a token or an address).
  static String _short(String? value) {
    if (value == null || value.isEmpty) return '';
    final String flat = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    return flat.length <= 160 ? flat : '${flat.substring(0, 160)}…';
  }

  /// Cache-first session stream: the cached profile is emitted immediately,
  /// then the token is refreshed and the profile is validated in the
  /// background. A dead/revoked session signs out cleanly.
  @override
  Stream<AppUser?> authStateChanges() {
    // Each listener owns its broadcast controller through the subscription;
    // there is no single owner that could close the sink for every listener.
    // ignore: close_sinks
    late final StreamController<AppUser?> controller;
    StreamSubscription<User?>? subscription;

    Future<void> handleUser(User? user) async {
      if (user == null) {
        if (!controller.isClosed) controller.add(null);
        return;
      }
      AppUser? last;
      try {
        final AppUser cached = await _loadUser(user, cacheOnly: true);
        last = cached;
        if (!controller.isClosed) controller.add(cached);
      } on Object {
        // No cached profile yet: read the normal source once.
      }
      if (last == null) {
        try {
          final AppUser loaded = await _loadUser(user);
          last = loaded;
          if (!controller.isClosed) controller.add(loaded);
        } on Object {
          final AppUser optimistic = _userFromToken(user);
          last = optimistic;
          if (!controller.isClosed) controller.add(optimistic);
        }
      }
      // Background validation and token refresh; never blocks the first UI.
      try {
        await user.reload();
      } on FirebaseAuthException catch (error) {
        if (_isDeadSession(error.code)) {
          await _auth.signOut();
          return;
        }
      } catch (_) {
        return; // Offline: keep the cached session.
      }
      try {
        await user.getIdToken(true);
      } catch (_) {
        // A failed refresh does not invalidate a cached session.
      }
      try {
        final AppUser fresh = await _loadUser(user);
        if (fresh != last && !controller.isClosed) controller.add(fresh);
      } catch (_) {
        // Keep the last known profile when offline.
      }
    }

    controller = StreamController<AppUser?>.broadcast(
      onListen: () {
        subscription = _auth.idTokenChanges().listen((User? user) {
          unawaited(handleUser(user));
        });
      },
      onCancel: () async {
        await subscription?.cancel();
      },
    );
    return controller.stream;
  }

  /// A safe placeholder from the token when Firestore is unreachable.
  AppUser _userFromToken(User user) {
    final List<String> providers = _providerIds(user);
    return AppUser(
      id: user.uid,
      displayName: user.displayName ?? '',
      username: null,
      email: user.email,
      avatarUrl: user.photoURL,
      isGuest: false,
      joinedAt: user.metadata.creationTime,
      providers: providers,
      syncEnabled: true,
      emailVerified: user.emailVerified,
      profileComplete: false,
    );
  }

  static bool _isDeadSession(String code) =>
      code == 'user-not-found' ||
      code == 'user-disabled' ||
      code == 'user-token-expired' ||
      code == 'user-token-revoked' ||
      code == 'invalid-user-token';

  @override
  void setLanguageCode(String languageCode) {
    _auth.setLanguageCode(languageCode);
  }

  @override
  Future<AppUser> completeGoogleLink({
    required String email,
    required String password,
  }) async {
    try {
      // Ask Google first: cancelling the chooser must not sign the user into
      // the password account halfway through the link flow.
      final ({GoogleSignInAccount account, String idToken}) google =
          await _authenticateGoogle();
      final UserCredential credential = await _auth.signInWithEmailAndPassword(
        email: _normalizeEmail(email),
        password: password,
      );
      final User user = credential.user!;
      final AuthCredential googleCredential = GoogleAuthProvider.credential(
        idToken: google.idToken,
      );
      await user.linkWithCredential(googleCredential);
      await _firestore.collection('users').doc(user.uid).set(<String, Object?>{
        'providers': FieldValue.arrayUnion(<String>['google']),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      return await _loadUser(user);
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } on GoogleSignInException catch (error) {
      throw _googleFailure(error);
    } on FirebaseException catch (error) {
      throw _mapFirestoreError(error);
    } on AuthFailure {
      rethrow;
    } catch (error) {
      DiagnosticsLog.instance.error('auth', error);
      throw const AuthUnknownFailure();
    }
  }

  Future<AppUser> _loadUser(User firebaseUser, {bool cacheOnly = false}) async {
    final GetOptions? options = cacheOnly
        ? const GetOptions(source: Source.cache)
        : null;
    final Future<DocumentSnapshot<Map<String, dynamic>>> profileFuture =
        _firestore.collection('users').doc(firebaseUser.uid).get(options);
    final Future<DocumentSnapshot<Map<String, dynamic>>?> avatarFuture =
        () async {
          try {
            return await _firestore
                .doc('users/${firebaseUser.uid}/meta/avatar')
                .get(options);
          } catch (_) {
            return null;
          }
        }();
    final List<DocumentSnapshot<Map<String, dynamic>>?> results =
        await Future.wait(<Future<DocumentSnapshot<Map<String, dynamic>>?>>[
          profileFuture,
          avatarFuture,
        ]);
    final DocumentSnapshot<Map<String, dynamic>> snap = results[0]!;
    final Map<String, dynamic>? data = snap.data();
    if (cacheOnly && !snap.exists) {
      throw StateError('profile is not cached yet');
    }
    // Avatar lives in a separate, light document (meta/avatar). Fall back to
    // the legacy avatarUrl field for accounts created before the move.
    String? avatarUrl = data?['avatarUrl'] as String?;
    final String? metaData = results[1]?.data()?['data'] as String?;
    if (metaData != null && metaData.isNotEmpty) {
      avatarUrl = metaData;
    }
    // A Google account already has a photo: show it until one is chosen.
    if (avatarUrl == null || avatarUrl.isEmpty) {
      final String? googlePhoto = firebaseUser.photoURL;
      if (googlePhoto != null && googlePhoto.isNotEmpty) {
        avatarUrl = googlePhoto;
      }
    }
    final List<String> providers = firebaseUser.providerData
        .map((UserInfo info) => info.providerId)
        .map(_mapProvider)
        .where((String value) => value.isNotEmpty)
        .toSet()
        .toList(growable: false);
    return AppUser(
      id: firebaseUser.uid,
      displayName:
          (data?['displayName'] as String?) ?? firebaseUser.displayName ?? '',
      username: data?['username'] as String?,
      email: firebaseUser.email,
      avatarUrl: avatarUrl,
      isGuest: false,
      age: (data?['age'] as num?)?.toInt(),
      birthDate: (data?['birthDate'] as Timestamp?)?.toDate(),
      countryCode: data?['country'] as String?,
      preferredLanguage: data?['preferredLanguage'] as String?,
      joinedAt: _asDate(data?['createdAt']),
      usernameChangedAt: _asDate(data?['usernameChangedAt']),
      displayNameChangedAt: _asDate(data?['displayNameChangedAt']),
      providers: providers.isEmpty
          ? (data?['providers'] is List
                ? (data!['providers'] as List).whereType<String>().toList()
                : const <String>[])
          : providers,
      syncEnabled: data?['syncEnabled'] as bool? ?? true,
      emailVerified: firebaseUser.emailVerified,
      // A missing profile document is never treated as a complete profile:
      // the auth listener can fire before the minimal document is written.
      profileComplete: data == null
          ? false
          : (data['profileComplete'] as bool? ?? true),
    );
  }

  String _mapProvider(String providerId) {
    switch (providerId) {
      case 'password':
        return 'email';
      case 'google.com':
        return 'google';
      default:
        return providerId;
    }
  }

  DateTime? _asDate(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  @override
  Future<AppUser> signInWithEmail(String email, String password) async {
    try {
      final UserCredential credential = await _auth.signInWithEmailAndPassword(
        email: _normalizeEmail(email),
        password: password,
      );
      final User user = credential.user!;
      await user.reload();
      return await _loadUser(user);
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } catch (_) {
      throw const AuthUnknownFailure();
    }
  }

  @override
  Future<AppUser> registerWithEmail({
    required String email,
    required String password,
    String displayName = '',
    String username = '',
  }) async {
    try {
      final UserCredential credential = await _auth
          .createUserWithEmailAndPassword(
            email: _normalizeEmail(email),
            password: password,
          );
      final User user = credential.user!;
      if (displayName.trim().isNotEmpty) {
        await user.updateDisplayName(
          displayName.trim().length > 30
              ? displayName.trim().substring(0, 30)
              : displayName.trim(),
        );
      }
      // The account starts with a minimal, incomplete profile. The completion
      // transaction writes all required fields and reserves the handle.
      await _firestore.collection('users').doc(user.uid).set(<String, Object?>{
        'displayName': '',
        'username': '',
        'email': user.email,
        'providers': <String>['email'],
        'syncEnabled': true,
        'profileComplete': false,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return await _loadUser(user);
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } on FirebaseException catch (error) {
      throw _mapFirestoreError(error);
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw const AuthUnknownFailure();
    }
  }

  @override
  Future<AppUser> signInWithGoogle() async {
    try {
      // No scopeHint: the ID token already carries the identity, and
      // email/profile are not authorization scopes for the button flow.
      final ({GoogleSignInAccount account, String idToken}) google =
          await _authenticateGoogle();
      final OAuthCredential credential = GoogleAuthProvider.credential(
        idToken: google.idToken,
      );
      final UserCredential userCredential = await _auth.signInWithCredential(
        credential,
      );
      final User user = userCredential.user!;
      // Create a minimal profile doc for a brand-new Google user. No username
      // is reserved here: the atomic completion write reserves the chosen one.
      final DocumentReference<Map<String, dynamic>> userRef = _firestore
          .collection('users')
          .doc(user.uid);
      await _firestore.runTransaction((Transaction transaction) async {
        final DocumentSnapshot<Map<String, dynamic>> snap = await transaction
            .get(userRef);
        if (!snap.exists) {
          final String rawName = user.displayName ?? '';
          transaction.set(userRef, <String, Object?>{
            'displayName': rawName.length > 30
                ? rawName.substring(0, 30)
                : rawName,
            'username': '',
            'email': user.email,
            'providers': <String>['google'],
            'syncEnabled': true,
            'profileComplete': false,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      });
      return await _loadUser(user);
    } on FirebaseAuthException catch (error) {
      DiagnosticsLog.instance.event(
        'auth',
        'google firebase code=${error.code}',
      );
      final AuthFailure mapped = _mapAuthError(error);
      throw mapped is AuthUnknownFailure
          ? const AuthGoogleSignInFailure()
          : mapped;
    } on GoogleSignInException catch (error) {
      throw _googleFailure(error);
    } on FirebaseException catch (error) {
      throw _mapFirestoreError(error);
    } on AuthFailure {
      rethrow;
    } catch (error) {
      DiagnosticsLog.instance.error('auth', error);
      throw const AuthGoogleSignInFailure();
    }
  }

  /// Completes the profile in one atomic transaction: all required fields,
  /// the username reservation, `profileComplete = true` and the avatar.
  @override
  Future<AppUser> completeProfile({
    required String username,
    required String displayName,
    required DateTime birthDate,
    required String countryCode,
    String? avatarUrl,
  }) {
    final Future<AppUser>? pending = _completionInFlight;
    if (pending != null) return pending;
    final Future<AppUser> future = _completeProfileInternal(
      username: username,
      displayName: displayName,
      birthDate: birthDate,
      countryCode: countryCode,
      avatarUrl: avatarUrl,
    );
    _completionInFlight = future;
    return future.whenComplete(() {
      if (identical(_completionInFlight, future)) _completionInFlight = null;
    });
  }

  Future<AppUser> _completeProfileInternal({
    required String username,
    required String displayName,
    required DateTime birthDate,
    required String countryCode,
    String? avatarUrl,
  }) async {
    final User? firebaseUser = _auth.currentUser;
    if (firebaseUser == null) throw const AuthInvalidCredentialsFailure();
    final String normalized = username.trim().toLowerCase();
    final String name = displayName.trim();
    if (!isValidUsername(normalized)) {
      throw const AuthUsernameTakenFailure();
    }
    if (name.length < 2 || name.length > 30) {
      throw const AuthInvalidCredentialsFailure();
    }
    final DateTime day = DateTime(
      birthDate.year,
      birthDate.month,
      birthDate.day,
    );
    final int age = ageFromBirthDate(day);
    if (!isOldEnough(age)) throw const AuthAgeRestrictedFailure();
    if (countryCode.trim().isEmpty || countryCode.trim().length > 8) {
      throw const AuthInvalidCredentialsFailure();
    }
    final String country = countryCode.trim();
    try {
      final DocumentReference<Map<String, dynamic>> userRef = _firestore
          .collection('users')
          .doc(firebaseUser.uid);
      final DocumentReference<Map<String, dynamic>> usernameRef = _firestore
          .collection('usernames')
          .doc(normalized);
      String resolvedName = name;
      bool alreadyComplete = false;
      await _firestore.runTransaction((Transaction transaction) async {
        final DocumentSnapshot<Map<String, dynamic>> userSnap =
            await transaction.get(userRef);
        final Map<String, dynamic>? data = userSnap.data();
        if (data != null && data['profileComplete'] == true) {
          // Idempotent: a repeated call never creates a second reservation.
          alreadyComplete = true;
          resolvedName = (data['displayName'] as String?) ?? name;
          return;
        }
        final String oldUsername = (data?['username'] as String?) ?? '';
        final DocumentSnapshot<Map<String, dynamic>> handleSnap =
            await transaction.get(usernameRef);
        if (handleSnap.exists) {
          final String? owner = handleSnap.data()?['uid'] as String?;
          if (owner != firebaseUser.uid) {
            throw const AuthUsernameTakenFailure();
          }
        }
        if (oldUsername.isNotEmpty && oldUsername != normalized) {
          final DocumentReference<Map<String, dynamic>> oldRef = _firestore
              .collection('usernames')
              .doc(oldUsername);
          final DocumentSnapshot<Map<String, dynamic>> oldSnap =
              await transaction.get(oldRef);
          if (oldSnap.exists && oldSnap.data()?['uid'] == firebaseUser.uid) {
            transaction.delete(oldRef);
          }
        }
        final Map<String, Object?> fields = <String, Object?>{
          'displayName': name,
          'username': normalized,
          'birthDate': Timestamp.fromDate(day),
          'age': age,
          'country': country,
          'profileComplete': true,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        if (data == null) {
          transaction.set(userRef, <String, Object?>{
            ...fields,
            'email': firebaseUser.email,
            'providers': _providerIds(firebaseUser),
            'syncEnabled': true,
            'createdAt': FieldValue.serverTimestamp(),
          });
        } else {
          transaction.update(userRef, fields);
        }
        if (!handleSnap.exists) {
          transaction.set(usernameRef, <String, Object?>{
            'uid': firebaseUser.uid,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
        if (avatarUrl != null && avatarUrl.isNotEmpty) {
          transaction.set(
            _firestore.doc('users/${firebaseUser.uid}/meta/avatar'),
            <String, Object?>{
              'data': avatarUrl,
              'contentType': 'image/jpeg',
              'updatedAt': FieldValue.serverTimestamp(),
            },
          );
        }
      });
      if (!alreadyComplete && resolvedName.isNotEmpty) {
        try {
          if (firebaseUser.displayName != resolvedName) {
            await firebaseUser.updateDisplayName(resolvedName);
          }
        } catch (_) {}
      }
      return await _loadUser(firebaseUser);
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } on FirebaseException catch (error) {
      throw _mapFirestoreError(error);
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw const AuthUnknownFailure();
    }
  }

  List<String> _providerIds(User user) {
    final List<String> providers = user.providerData
        .map((UserInfo info) => _mapProvider(info.providerId))
        .where((String value) => value.isNotEmpty)
        .toSet()
        .toList(growable: false);
    return providers.isEmpty ? <String>['google'] : providers;
  }

  @override
  Future<AppUser> continueAsGuest() async {
    return const AppUser.guest();
  }

  @override
  Future<void> sendEmailVerification() async {
    final User? user = _auth.currentUser;
    if (user == null) throw const AuthInvalidCredentialsFailure();
    if (_verificationInFlight) throw const AuthTooManyRequestsFailure();
    _verificationInFlight = true;
    const String cooldownKey = 'auth.lastVerificationSent';
    try {
      await _checkCooldown(cooldownKey, const Duration(seconds: 60));
      await user.sendEmailVerification();
      await _recordCooldown(cooldownKey);
    } on FirebaseAuthException catch (error) {
      DiagnosticsLog.instance.error('auth', error);
      throw _mapAuthError(error);
    } on AuthFailure {
      rethrow;
    } catch (error) {
      DiagnosticsLog.instance.error('auth', error);
      throw const AuthUnknownFailure();
    } finally {
      _verificationInFlight = false;
    }
  }

  @override
  Future<EmailVerificationCheck> checkEmailVerified() async {
    final User? user = _auth.currentUser;
    if (user == null) return EmailVerificationCheck.unreachable;
    try {
      // reload() is the only way to learn about a link opened elsewhere: it
      // changes the current user without emitting on authStateChanges().
      await user.reload();
    } catch (error) {
      DiagnosticsLog.instance.error('auth', error);
      return EmailVerificationCheck.unreachable;
    }
    if (!(_auth.currentUser?.emailVerified ?? false)) {
      return EmailVerificationCheck.pending;
    }
    // The claim in the current token predates verification, so refresh it
    // before any sync write (the rules require it). A failure here does not
    // undo the verification, so the answer stays `verified`.
    try {
      await _auth.currentUser?.getIdToken(true);
    } catch (error) {
      DiagnosticsLog.instance.error('auth', error);
    }
    return EmailVerificationCheck.verified;
  }

  @override
  Future<void> verifyBeforeUpdateEmail(String newEmail) async {
    final User? user = _auth.currentUser;
    if (user == null) throw const AuthInvalidCredentialsFailure();
    try {
      await user.verifyBeforeUpdateEmail(_normalizeEmail(newEmail));
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } catch (_) {
      throw const AuthUnknownFailure();
    }
  }

  @override
  Future<bool> checkUsernameAvailable(String username) async {
    final String normalized = username.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    try {
      final DocumentSnapshot<Map<String, dynamic>> snap = await _firestore
          .collection('usernames')
          .doc(normalized)
          .get();
      if (!snap.exists) return true;
      // The account's own current handle is never reported as taken.
      final String? owner = snap.data()?['uid'] as String?;
      return owner != null && owner == _auth.currentUser?.uid;
    } catch (_) {
      // A lookup that failed cannot prove availability.
      throw const AuthUnknownFailure();
    }
  }

  @override
  Future<DateTime> fetchServerTime() async {
    final User? firebaseUser = _auth.currentUser;
    if (firebaseUser == null) throw const AuthInvalidCredentialsFailure();
    try {
      final DocumentReference<Map<String, dynamic>> clockRef = _firestore.doc(
        'users/${firebaseUser.uid}/meta/clock',
      );
      await clockRef.set(<String, Object?>{
        'updatedAt': FieldValue.serverTimestamp(),
      });
      final DocumentSnapshot<Map<String, dynamic>> snap = await clockRef.get(
        const GetOptions(source: Source.server),
      );
      final Object? value = snap.data()?['updatedAt'];
      if (value is Timestamp) return value.toDate().toUtc();
      throw const AuthUnknownFailure();
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw const AuthUnknownFailure();
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    if (_resetInFlight) throw const AuthTooManyRequestsFailure();
    _resetInFlight = true;
    final String cooldownKey = 'auth.lastResetSent.${_normalizeEmail(email)}';
    try {
      await _checkCooldown(cooldownKey, const Duration(seconds: 60));
      await _auth.sendPasswordResetEmail(email: _normalizeEmail(email));
      await _recordCooldown(cooldownKey);
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw const AuthUnknownFailure();
    } finally {
      _resetInFlight = false;
    }
  }

  @override
  Future<AppUser> updateProfile({
    required String displayName,
    required String username,
    String? avatarUrl,
    bool clearAvatar = false,
  }) => _updateIdentity(
    displayName: displayName.trim(),
    username: username.trim().toLowerCase(),
    avatarUrl: avatarUrl,
    clearAvatar: clearAvatar,
  );

  @override
  Future<AppUser> updateDisplayName(String displayName) =>
      _updateIdentity(displayName: displayName.trim());

  @override
  Future<AppUser> updateUsername(String username) =>
      _updateIdentity(username: username.trim().toLowerCase());

  Future<AppUser> _updateIdentity({
    String? displayName,
    String? username,
    String? avatarUrl,
    bool clearAvatar = false,
  }) async {
    final User? firebaseUser = _auth.currentUser;
    if (firebaseUser == null) throw const AuthInvalidCredentialsFailure();
    if (username != null && !isValidUsername(username)) {
      throw const AuthUsernameTakenFailure();
    }
    try {
      final DocumentReference<Map<String, dynamic>> userRef = _firestore
          .collection('users')
          .doc(firebaseUser.uid);
      String? resolvedDisplayName;
      await _firestore.runTransaction((Transaction transaction) async {
        // Read inside the transaction so a concurrent rename cannot slip
        // between the cooldown check, the reservation and the write.
        final DocumentSnapshot<Map<String, dynamic>> userSnap =
            await transaction.get(userRef);
        final Map<String, dynamic> data = userSnap.data() ?? const {};
        final String currentDisplayName =
            (data['displayName'] as String?) ?? '';
        final String currentUsername = (data['username'] as String?) ?? '';
        final bool onboarding = data['profileComplete'] == false;
        final String nextDisplayName = displayName ?? currentDisplayName;
        final String nextUsername = username ?? currentUsername;
        resolvedDisplayName = nextDisplayName;
        final bool displayChanging =
            nextDisplayName.isNotEmpty && nextDisplayName != currentDisplayName;
        final bool usernameChanging =
            nextUsername.isNotEmpty && nextUsername != currentUsername;

        if (usernameChanging) {
          final bool firstClaim = currentUsername.isEmpty;
          if (!firstClaim && !onboarding) {
            final DateTime? next = changeAllowedAt(
              _asDate(data['usernameChangedAt']),
              cooldown: kUsernameCooldownLimit,
            );
            if (next != null) {
              throw AuthUsernameCooldownFailure(nextAllowed: next);
            }
          }
          final DocumentReference<Map<String, dynamic>> newRef = _firestore
              .collection('usernames')
              .doc(nextUsername);
          final DocumentSnapshot<Map<String, dynamic>> existing =
              await transaction.get(newRef);
          if (existing.exists) {
            final String? owner = existing.data()?['uid'] as String?;
            if (owner != firebaseUser.uid) {
              throw const AuthUsernameTakenFailure();
            }
          } else {
            transaction.set(newRef, <String, Object?>{
              'uid': firebaseUser.uid,
              'createdAt': FieldValue.serverTimestamp(),
            });
          }
          if (!firstClaim) {
            transaction.delete(
              _firestore.collection('usernames').doc(currentUsername),
            );
          }
        }

        if (displayChanging && currentDisplayName.isNotEmpty && !onboarding) {
          final DateTime? next = changeAllowedAt(
            _asDate(data['displayNameChangedAt']),
            cooldown: kDisplayNameCooldownLimit,
          );
          if (next != null) {
            throw AuthDisplayNameCooldownFailure(nextAllowed: next);
          }
        }

        final Map<String, Object?> updates = <String, Object?>{
          'displayName': nextDisplayName,
          'username': nextUsername,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        if (usernameChanging && currentUsername.isNotEmpty && !onboarding) {
          updates['usernameChangedAt'] = FieldValue.serverTimestamp();
        }
        if (displayChanging && currentDisplayName.isNotEmpty && !onboarding) {
          updates['displayNameChangedAt'] = FieldValue.serverTimestamp();
        }
        transaction.update(userRef, updates);
      });
      // The Auth profile mirrors the chosen name; a failure here never undoes
      // the Firestore write.
      if (resolvedDisplayName != null &&
          resolvedDisplayName!.isNotEmpty &&
          firebaseUser.displayName != resolvedDisplayName) {
        try {
          await firebaseUser.updateDisplayName(resolvedDisplayName);
        } catch (_) {}
      }
      // Write/remove the avatar in its own document.
      final DocumentReference<Map<String, dynamic>> avatarRef = _firestore.doc(
        'users/${firebaseUser.uid}/meta/avatar',
      );
      if (clearAvatar) {
        try {
          await avatarRef.delete();
        } catch (_) {}
      } else if (avatarUrl != null && avatarUrl.isNotEmpty) {
        await avatarRef.set(<String, Object?>{
          'data': avatarUrl,
          'contentType': 'image/jpeg',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      return await _loadUser(firebaseUser);
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw const AuthUnknownFailure();
    }
  }

  @override
  Future<AppUser> updateDetails({
    int? age,
    DateTime? birthDate,
    String? countryCode,
    String? preferredLanguage,
    bool? syncEnabled,
    bool? profileComplete,
  }) async {
    final User? firebaseUser = _auth.currentUser;
    if (firebaseUser == null) throw const AuthInvalidCredentialsFailure();
    try {
      final int? resolvedAge = birthDate == null
          ? age
          : ageFromBirthDate(birthDate);
      if (resolvedAge != null && !isOldEnough(resolvedAge)) {
        throw const AuthAgeRestrictedFailure();
      }
      final Map<String, Object?> updates = <String, Object?>{
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (resolvedAge != null) updates['age'] = resolvedAge;
      if (birthDate != null) {
        updates['birthDate'] = Timestamp.fromDate(birthDate);
      }
      if (countryCode != null) updates['country'] = countryCode;
      if (preferredLanguage != null) {
        updates['preferredLanguage'] = preferredLanguage;
      }
      if (syncEnabled != null) updates['syncEnabled'] = syncEnabled;
      if (profileComplete != null) updates['profileComplete'] = profileComplete;
      await _firestore
          .collection('users')
          .doc(firebaseUser.uid)
          .set(updates, SetOptions(merge: true));
      return await _loadUser(firebaseUser);
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } on FirebaseException catch (error) {
      throw _mapFirestoreError(error);
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw const AuthUnknownFailure();
    }
  }

  AuthFailure _mapFirestoreError(FirebaseException error) {
    switch (error.code) {
      case 'permission-denied':
      case 'unauthenticated':
        return const AuthPermissionDeniedFailure();
      case 'unavailable':
      case 'deadline-exceeded':
      case 'cancelled':
        return const AuthNetworkFailure();
      case 'already-exists':
      case 'aborted':
        return const AuthUsernameTakenFailure();
      default:
        return const AuthUnknownFailure();
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final User? firebaseUser = _auth.currentUser;
    if (firebaseUser == null || firebaseUser.email == null) {
      throw const AuthInvalidCredentialsFailure();
    }
    try {
      final AuthCredential credential = EmailAuthProvider.credential(
        email: firebaseUser.email!,
        password: currentPassword,
      );
      await firebaseUser.reauthenticateWithCredential(credential);
      await firebaseUser.updatePassword(newPassword);
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } catch (_) {
      throw const AuthUnknownFailure();
    }
  }

  @override
  Future<AppUser> linkProvider(String provider) async {
    final User? firebaseUser = _auth.currentUser;
    if (firebaseUser == null) throw const AuthInvalidCredentialsFailure();
    try {
      if (provider == 'google') {
        final ({GoogleSignInAccount account, String idToken}) google =
            await _authenticateGoogle();
        final AuthCredential credential = GoogleAuthProvider.credential(
          idToken: google.idToken,
        );
        await firebaseUser.linkWithCredential(credential);
      } else if (provider == 'email') {
        throw const AuthInvalidCredentialsFailure();
      }
      await _firestore.collection('users').doc(firebaseUser.uid).update(
        <String, Object?>{
          'providers': FieldValue.arrayUnion(<String>[provider]),
          'updatedAt': FieldValue.serverTimestamp(),
        },
      );
      return await _loadUser(firebaseUser);
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } on GoogleSignInException catch (error) {
      throw _googleFailure(error);
    } on FirebaseException catch (error) {
      throw _mapFirestoreError(error);
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw const AuthUnknownFailure();
    }
  }

  /// Removes one linked provider. A sensitive action: callers must have
  /// reauthenticated recently; otherwise Firebase returns requires-recent-login.
  @override
  Future<AppUser> unlinkProvider(String provider) async {
    final User? firebaseUser = _auth.currentUser;
    if (firebaseUser == null) throw const AuthInvalidCredentialsFailure();
    final String providerId = provider == 'google' ? 'google.com' : 'password';
    final List<String> remaining = firebaseUser.providerData
        .map((UserInfo info) => info.providerId)
        .where((String id) => id != providerId)
        .toList(growable: false);
    if (remaining.isEmpty) throw const AuthOperationNotAllowedFailure();
    try {
      await firebaseUser.unlink(providerId);
      await _firestore.collection('users').doc(firebaseUser.uid).update(
        <String, Object?>{
          'providers': FieldValue.arrayRemove(<String>[provider]),
          'updatedAt': FieldValue.serverTimestamp(),
        },
      );
      return await _loadUser(firebaseUser);
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } on FirebaseException catch (error) {
      throw _mapFirestoreError(error);
    } catch (_) {
      throw const AuthUnknownFailure();
    }
  }

  @override
  Future<AppUser> linkEmailPassword({required String password}) async {
    final User? firebaseUser = _auth.currentUser;
    if (firebaseUser == null || firebaseUser.email == null) {
      throw const AuthInvalidCredentialsFailure();
    }
    try {
      final AuthCredential credential = EmailAuthProvider.credential(
        email: firebaseUser.email!,
        password: password,
      );
      await firebaseUser.linkWithCredential(credential);
      await _firestore.collection('users').doc(firebaseUser.uid).set(
        <String, Object?>{
          'providers': FieldValue.arrayUnion(<String>['email']),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      return await _loadUser(firebaseUser);
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } catch (_) {
      throw const AuthUnknownFailure();
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    // Disconnecting forgets the granted account as well, so the chooser
    // appears next time instead of silently reusing the previous address.
    try {
      await _googleSignIn.disconnect();
    } catch (_) {}
    await _auth.signOut();
  }

  @override
  Future<void> clearLocalCaches() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    try {
      await _firestore.terminate();
      await _firestore.clearPersistence();
      await preferences.remove(StorageKeys.firestorePendingWipe);
    } on Object catch (error) {
      // The wipe is retried before the first Firestore use of the next start.
      DiagnosticsLog.instance.error('firestore', error);
      await preferences.setBool(StorageKeys.firestorePendingWipe, true);
    } finally {
      _firestoreInstance = null;
    }
  }

  @override
  Future<void> reauthenticate({String? password, bool google = false}) async {
    final User? firebaseUser = _auth.currentUser;
    if (firebaseUser == null) throw const AuthInvalidCredentialsFailure();
    try {
      if (google) {
        final ({GoogleSignInAccount account, String idToken}) google =
            await _authenticateGoogle();
        final AuthCredential credential = GoogleAuthProvider.credential(
          idToken: google.idToken,
        );
        await firebaseUser.reauthenticateWithCredential(credential);
      } else if (password != null && firebaseUser.email != null) {
        final AuthCredential credential = EmailAuthProvider.credential(
          email: firebaseUser.email!,
          password: password,
        );
        await firebaseUser.reauthenticateWithCredential(credential);
      }
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } catch (_) {
      throw const AuthUnknownFailure();
    }
  }

  @override
  Future<void> deleteAccount() async {
    final User? firebaseUser = _auth.currentUser;
    if (firebaseUser == null) return;
    try {
      final DocumentSnapshot<Map<String, dynamic>> userSnap = await _firestore
          .collection('users')
          .doc(firebaseUser.uid)
          .get();
      final String? username = userSnap.data()?['username'] as String?;
      // Delete subcollections in batches.
      await _deleteSubcollections(firebaseUser.uid);
      // Release the handle and remove the profile in one atomic batch so the
      // rules can verify the handle is no longer the active one.
      final WriteBatch finalBatch = _firestore.batch();
      if (username != null && username.isNotEmpty) {
        final DocumentSnapshot<Map<String, dynamic>> handle = await _firestore
            .collection('usernames')
            .doc(username)
            .get();
        if (handle.data()?['uid'] == firebaseUser.uid) {
          finalBatch.delete(_firestore.collection('usernames').doc(username));
        }
      }
      finalBatch.delete(_firestore.collection('users').doc(firebaseUser.uid));
      await finalBatch.commit();
      await firebaseUser.delete();
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } on FirebaseException catch (error) {
      throw _mapFirestoreError(error);
    } catch (_) {
      throw const AuthUnknownFailure();
    }
  }

  /// Removes the account data 500 documents at a time: a single delete per
  /// document would fail on a large library part-way through.
  Future<void> _deleteSubcollections(String uid) async {
    const List<String> collections = <String>[
      'library',
      'progress',
      'settings',
      'stats',
      'meta',
    ];
    const int page = 500;
    for (final String name in collections) {
      while (true) {
        final QuerySnapshot<Map<String, dynamic>> snap = await _firestore
            .collection('users/$uid/$name')
            .limit(page)
            .get();
        if (snap.docs.isEmpty) break;
        final WriteBatch batch = _firestore.batch();
        for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
            in snap.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
        if (snap.docs.length < page) break;
      }
    }
  }

  AuthFailure _mapAuthError(FirebaseAuthException error) {
    switch (error.code) {
      case 'user-not-found':
        return const AuthUserNotFoundFailure();
      case 'wrong-password':
        return const AuthWrongPasswordFailure();
      case 'invalid-credential':
        return const AuthInvalidCredentialsFailure();
      case 'email-already-in-use':
        return const AuthEmailInUseFailure();
      case 'credential-already-in-use':
        return AuthAccountExistsWithDifferentCredentialFailure(error.email);
      case 'weak-password':
        return const AuthWeakPasswordFailure();
      case 'user-disabled':
        return const AuthUserDisabledFailure();
      case 'too-many-requests':
        return const AuthTooManyRequestsFailure();
      case 'network-request-failed':
        return const AuthNetworkFailure();
      case 'operation-not-allowed':
        return const AuthOperationNotAllowedFailure();
      case 'requires-recent-login':
        return const AuthRequiresRecentLoginFailure();
      case 'account-exists-with-different-credential':
        return AuthAccountExistsWithDifferentCredentialFailure(error.email);
      case 'email-not-verified':
        return const AuthEmailNotVerifiedFailure();
      case 'expired-action-code':
      case 'invalid-action-code':
      case 'invalid-oob-code':
        return const AuthExpiredLinkFailure();
      default:
        return const AuthUnknownFailure();
    }
  }

  void dispose() {}
}
