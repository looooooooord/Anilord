import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/features/auth/domain/account_verification.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/domain/auth_failure.dart';
import 'package:anilord/features/auth/domain/google_client_id.dart';
import 'package:anilord/features/auth/domain/google_failure_mapping.dart';
import 'package:anilord/features/auth/domain/auth_repository.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';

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

  @override
  Stream<AppUser?> authStateChanges() async* {
    await for (final User? user in _auth.authStateChanges()) {
      if (user == null) {
        yield null;
        continue;
      }
      // Session safety: an account deleted from another device, or disabled,
      // must leave this device signed out cleanly instead of failing later.
      try {
        await user.reload();
      } on FirebaseAuthException catch (error) {
        if (_isDeadSession(error.code)) {
          await _auth.signOut();
          yield null;
          continue;
        }
      } catch (_) {
        // Offline: the cached session is used as is.
      }
      yield await _loadUser(user);
    }
  }

  @override
  Future<AccountVerification> verifyAccount() async {
    User? user = _auth.currentUser;
    if (user == null) return AccountVerification.deleted;
    try {
      await user.reload();
    } on FirebaseAuthException catch (error) {
      if (_isDeadSession(error.code)) return AccountVerification.deleted;
      return AccountVerification.unreachable;
    } on Object catch (error) {
      DiagnosticsLog.instance.error('auth', error);
      return AccountVerification.unreachable;
    }
    user = _auth.currentUser;
    if (user == null || user.uid.isEmpty) return AccountVerification.deleted;
    try {
      // The profile document is removed together with the account; reading it
      // from the server (never the cache) is the second proof.
      final DocumentSnapshot<Map<String, dynamic>> snap = await _firestore
          .collection('users')
          .doc(user.uid)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 5));
      return snap.exists
          ? AccountVerification.alive
          : AccountVerification.deleted;
    } on Object catch (error) {
      DiagnosticsLog.instance.error('auth', error);
      return AccountVerification.unreachable;
    }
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
      final UserCredential credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final User user = credential.user!;
      await _ensureGoogle();
      final GoogleSignInAccount googleUser =
          await _googleSignIn.authenticate();
      final GoogleSignInAuthentication googleAuth =
          googleUser.authentication;
      final String? idToken = googleAuth.idToken;
      if (idToken == null) {
        DiagnosticsLog.instance.event('auth', 'google link has no idToken');
        throw const AuthGoogleMissingTokenFailure();
      }
      final AuthCredential googleCredential = GoogleAuthProvider.credential(
        idToken: idToken,
      );
      await user.linkWithCredential(googleCredential);
      await _firestore.collection('users').doc(user.uid).set(
        <String, Object?>{
          'providers': FieldValue.arrayUnion(<String>['google']),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      return await _loadUser(user);
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } on GoogleSignInException catch (error) {
      throw _googleFailure(error);
    } on AuthFailure {
      rethrow;
    } catch (error) {
      DiagnosticsLog.instance.error('auth', error);
      throw const AuthUnknownFailure();
    }
  }

  Future<AppUser> _loadUser(User firebaseUser) async {
    final DocumentSnapshot<Map<String, dynamic>> snap =
        await _firestore.collection('users').doc(firebaseUser.uid).get();
    final Map<String, dynamic>? data = snap.data();
    // The stored address mirrors the token exactly: it is the account's real
    // address, and the rules only accept a write with a matching token.
    final String? tokenEmail = firebaseUser.email;
    if (tokenEmail != null && data?['email'] != tokenEmail) {
      try {
        await _firestore
            .collection('users')
            .doc(firebaseUser.uid)
            .update(<String, Object?>{
          'email': tokenEmail,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {}
    }
    // Avatar lives in a separate, light document (meta/avatar). Fall back to
    // the legacy avatarUrl field for accounts created before the move.
    String? avatarUrl = data?['avatarUrl'] as String?;
    try {
      final DocumentSnapshot<Map<String, dynamic>> avatarSnap =
          await _firestore.doc('users/${firebaseUser.uid}/meta/avatar').get();
      final String? metaData = avatarSnap.data()?['data'] as String?;
      if (metaData != null && metaData.isNotEmpty) {
        avatarUrl = metaData;
      }
    } catch (_) {}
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
      displayName: (data?['displayName'] as String?) ??
          firebaseUser.displayName ??
          '',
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
      profileComplete: data?['profileComplete'] as bool? ?? true,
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
      final UserCredential credential =
          await _auth.signInWithEmailAndPassword(
        email: email.trim(),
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
      final UserCredential credential =
          await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final User user = credential.user!;
      if (displayName.trim().isNotEmpty) {
        await user.updateDisplayName(displayName.trim());
      }
      await user.sendEmailVerification();
      final String normalizedUsername = username.trim().toLowerCase();
      final String normalizedEmail = email.trim().toLowerCase();
      final bool complete =
          displayName.trim().isNotEmpty && normalizedUsername.isNotEmpty;
      await _firestore.runTransaction((Transaction transaction) async {
        // The address mirror is what a sign-up reads to say the account is
        // already there. An older document for the same address is left as it
        // is: Firebase itself guarantees the address is unique.
        if (normalizedEmail.isNotEmpty) {
          final DocumentReference<Map<String, dynamic>> emailRef =
              _firestore.collection('emails').doc(normalizedEmail);
          final DocumentSnapshot<Map<String, dynamic>> existingEmail =
              await transaction.get(emailRef);
          if (!existingEmail.exists) {
            transaction.set(emailRef, <String, Object?>{
              'uid': user.uid,
              'createdAt': FieldValue.serverTimestamp(),
            });
          }
        }
        if (normalizedUsername.isNotEmpty) {
          final DocumentReference<Map<String, dynamic>> usernameRef =
              _firestore.collection('usernames').doc(normalizedUsername);
          final DocumentSnapshot<Map<String, dynamic>> existing =
              await transaction.get(usernameRef);
          if (existing.exists) {
            throw const AuthUsernameTakenFailure();
          }
          transaction.set(usernameRef, <String, Object?>{
            'uid': user.uid,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
                  transaction.set(_firestore.collection('users').doc(user.uid),
            <String, Object?>{
          'displayName': displayName.trim(),
          'username': normalizedUsername,
          // Mirrored from the token, so the rules can verify it.
          'email': user.email,
          'providers': <String>['email'],
          'syncEnabled': true,
          'profileComplete': complete,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });
      return await _loadUser(user);
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw const AuthUnknownFailure();
    }
  }

  @override
  Future<AppUser> signInWithGoogle() async {
    try {
      await _ensureGoogle();
      // No scopeHint: the ID token already carries the identity, and
      // email/profile are not authorization scopes for the button flow.
      final GoogleSignInAccount googleUser =
          await _googleSignIn.authenticate();
      final GoogleSignInAuthentication googleAuth =
          googleUser.authentication;
      final String? idToken = googleAuth.idToken;
      // Firebase Auth cannot exchange anything without the ID token: this is
      // a configuration problem, not a user mistake, and it must be visible.
      if (idToken == null) {
        DiagnosticsLog.instance.event('auth', 'google auth has no idToken');
        throw const AuthGoogleMissingTokenFailure();
      }
      final OAuthCredential credential = GoogleAuthProvider.credential(
        idToken: idToken,
      );
      final UserCredential userCredential =
          await _auth.signInWithCredential(credential);
      final User user = userCredential.user!;
      // Create a minimal profile doc for a brand-new Google user.
      final DocumentReference<Map<String, dynamic>> userRef =
          _firestore.collection('users').doc(user.uid);
      final DocumentSnapshot<Map<String, dynamic>> snap = await userRef.get();
      if (!snap.exists) {
        final String username = await _uniqueUsername(user);
        final String normalizedEmail = (user.email ?? '').trim().toLowerCase();
        await _firestore.runTransaction((Transaction transaction) async {
          if (normalizedEmail.isNotEmpty) {
            final DocumentReference<Map<String, dynamic>> emailRef =
                _firestore.collection('emails').doc(normalizedEmail);
            final DocumentSnapshot<Map<String, dynamic>> existingEmail =
                await transaction.get(emailRef);
            if (!existingEmail.exists) {
              transaction.set(emailRef, <String, Object?>{
                'uid': user.uid,
                'createdAt': FieldValue.serverTimestamp(),
              });
            }
          }
          transaction.set(userRef, <String, Object?>{
            'displayName': user.displayName ?? '',
            'username': username,
            'email': user.email,
            'providers': <String>['google'],
            'syncEnabled': true,
            'profileComplete': false,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
          transaction.set(
            _firestore.collection('usernames').doc(username),
            <String, Object?>{
              'uid': user.uid,
              'createdAt': FieldValue.serverTimestamp(),
            },
          );
        });
      }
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
    } on AuthFailure {
      rethrow;
    } catch (error) {
      DiagnosticsLog.instance.error('auth', error);
      throw const AuthGoogleSignInFailure();
    }
  }

  String _suggestUsername(User user) {
    final String base = (user.displayName ?? user.email ?? 'user')
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
    String seed = base.isEmpty ? 'user' : base;
    if (seed.length < 3) seed = '${seed}user';
    if (seed.length > 20) seed = seed.substring(0, 20);
    return seed;
  }

  Future<String> _uniqueUsername(User user) async {
    String candidate = _suggestUsername(user);
    int suffix = 0;
    while (true) {
      final String name = suffix == 0 ? candidate : '$candidate$suffix';
      final String normalized = name.length > 20
          ? name.substring(0, 20)
          : name;
      final DocumentSnapshot<Map<String, dynamic>> snap =
          await _firestore.collection('usernames').doc(normalized).get();
      if (!snap.exists) return normalized;
      suffix++;
      if (suffix > 99) {
        // Fall back to a timestamp-based name to guarantee uniqueness.
        return 'user${DateTime.now().millisecondsSinceEpoch % 100000}';
      }
    }
  }

  @override
  Future<AppUser> continueAsGuest() async {
    return const AppUser.guest();
  }

  @override
  Future<void> sendEmailVerification() async {
    final User? user = _auth.currentUser;
    if (user == null) throw const AuthInvalidCredentialsFailure();
    try {
      await user.sendEmailVerification();
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } catch (_) {
      throw const AuthUnknownFailure();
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
      await user.verifyBeforeUpdateEmail(newEmail.trim());
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } catch (_) {
      throw const AuthUnknownFailure();
    }
  }

  @override
  Future<bool> isEmailRegistered(String email) async {
    final String normalized = email.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    try {
      // One document per address, written when the account is made. An
      // unreachable mirror never blocks a sign-up: the creation itself still
      // refuses a taken address.
      final DocumentSnapshot<Map<String, dynamic>> snap =
          await _firestore.collection('emails').doc(normalized).get();
      return snap.exists;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> checkUsernameAvailable(String username) async {
    final String normalized = username.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    try {
      final DocumentSnapshot<Map<String, dynamic>> snap =
          await _firestore.collection('usernames').doc(normalized).get();
      return !snap.exists;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } catch (_) {
      throw const AuthUnknownFailure();
    }
  }

  @override
  Future<AppUser> updateProfile({
    required String displayName,
    required String username,
    String? avatarUrl,
    bool clearAvatar = false,
    bool initialProfile = false,
  }) async {
    final User? firebaseUser = _auth.currentUser;
    if (firebaseUser == null) throw const AuthInvalidCredentialsFailure();
    try {
      final String normalizedUsername = username.trim().toLowerCase();
      final DocumentReference<Map<String, dynamic>> userRef =
          _firestore.collection('users').doc(firebaseUser.uid);
      await _firestore.runTransaction((Transaction transaction) async {
        // Read inside the transaction so a concurrent rename cannot slip
        // between the cooldown check and the write.
        final DocumentSnapshot<Map<String, dynamic>> userSnap =
            await transaction.get(userRef);
        final Map<String, dynamic>? userData = userSnap.data();
        final String? currentUsername = userData?['username'] as String?;
        final DateTime? changedAt = _asDate(userData?['usernameChangedAt']);
        final String? currentDisplayName =
            userData?['displayName'] as String?;
        final DateTime? nameChangedAt =
            _asDate(userData?['displayNameChangedAt']);
        final String nextDisplayName = displayName.trim();
        final bool renamingName = currentDisplayName != null &&
            currentDisplayName.isNotEmpty &&
            currentDisplayName != nextDisplayName;
        if (renamingName && !initialProfile) {
          final DateTime? next = displayNameChangeAllowedAt(nameChangedAt);
          if (next != null) {
            throw AuthDisplayNameCooldownFailure(nextAllowed: next);
          }
        }
        final bool renaming = currentUsername != null &&
            currentUsername.isNotEmpty &&
            currentUsername != normalizedUsername;
        if (renaming) {
          final DateTime? next = usernameChangeAllowedAt(changedAt);
          if (next != null) {
            throw AuthUsernameCooldownFailure(nextAllowed: next);
          }
          transaction.delete(
            _firestore.collection('usernames').doc(currentUsername),
          );
          final DocumentSnapshot<Map<String, dynamic>> existing =
              await transaction.get(
            _firestore.collection('usernames').doc(normalizedUsername),
          );
          if (existing.exists) throw const AuthUsernameTakenFailure();
          transaction.set(
            _firestore.collection('usernames').doc(normalizedUsername),
            <String, Object?>{
              'uid': firebaseUser.uid,
              'createdAt': FieldValue.serverTimestamp(),
            },
          );
        } else if (currentUsername == null || currentUsername.isEmpty) {
          // A profile that never claimed a handle claims one now.
          final DocumentSnapshot<Map<String, dynamic>> existing =
              await transaction.get(
            _firestore.collection('usernames').doc(normalizedUsername),
          );
          if (existing.exists) throw const AuthUsernameTakenFailure();
          transaction.set(
            _firestore.collection('usernames').doc(normalizedUsername),
            <String, Object?>{
              'uid': firebaseUser.uid,
              'createdAt': FieldValue.serverTimestamp(),
            },
          );
        }
        final Map<String, Object?> updates = <String, Object?>{
          'displayName': displayName.trim(),
          'username': normalizedUsername,
          'profileComplete': true,
          'updatedAt': FieldValue.serverTimestamp(),
          // Avatar moved to meta/avatar; drop the legacy field.
          'avatarUrl': FieldValue.delete(),
        };
        // A Google account arrives with a name and handle Google suggested.
        // Changing them while completing the profile is a real change and
        // must carry its stamp: the rules refuse an unstamped rename, which
        // is what made the first save look like a failed registration. The
        // client-side cooldown check above still skips the first completion.
        if (renaming) {
          updates['usernameChangedAt'] = FieldValue.serverTimestamp();
        }
        if (renamingName) {
          updates['displayNameChangedAt'] = FieldValue.serverTimestamp();
        }
        transaction.update(userRef, updates);
        // Avatar doc handled outside the transaction below.
      });
      await firebaseUser.updateDisplayName(displayName.trim());
      // Write/remove the avatar in its own document.
      final DocumentReference<Map<String, dynamic>> avatarRef =
          _firestore.doc('users/${firebaseUser.uid}/meta/avatar');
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
      final int? resolvedAge =
          birthDate == null ? age : ageFromBirthDate(birthDate);
      if (resolvedAge != null && !isOldEnough(resolvedAge)) {
        throw const AuthAgeRestrictedFailure();
      }
      final Map<String, Object?> updates = <String, Object?>{
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (resolvedAge != null) updates['age'] = resolvedAge;
      if (birthDate != null) updates['birthDate'] = Timestamp.fromDate(birthDate);
      if (countryCode != null) updates['country'] = countryCode;
      if (preferredLanguage != null) {
        updates['preferredLanguage'] = preferredLanguage;
      }
      if (syncEnabled != null) updates['syncEnabled'] = syncEnabled;
      if (profileComplete != null) updates['profileComplete'] = profileComplete;
      if (age != null || countryCode != null || preferredLanguage != null) {
        updates['profileComplete'] = true;
      }
      await _firestore
          .collection('users')
          .doc(firebaseUser.uid)
          .set(updates, SetOptions(merge: true));
      return await _loadUser(firebaseUser);
    } catch (_) {
      throw const AuthUnknownFailure();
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
        await _ensureGoogle();
        final GoogleSignInAccount googleUser =
            await _googleSignIn.authenticate();
        final GoogleSignInAuthentication googleAuth =
            googleUser.authentication;
        final AuthCredential credential = GoogleAuthProvider.credential(
          idToken: googleAuth.idToken,
        );
        await firebaseUser.linkWithCredential(credential);
      } else if (provider == 'email') {
        // Email/password linking requires a password; handled by callers
        // through a dedicated flow. No-op here.
      }
      await _firestore.collection('users').doc(firebaseUser.uid).set(
        <String, Object?>{
          'providers': FieldValue.arrayUnion(<String>[provider]),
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
    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    try {
      // Do not call terminate(): it makes the process-wide Firestore instance
      // unusable, so sync and every other read/write failed until a restart.
      // The listeners are cancelled first, and clearPersistence() is enough to
      // drop the previous account's cache.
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
        await _ensureGoogle();
        final GoogleSignInAccount googleUser =
            await _googleSignIn.authenticate();
        final GoogleSignInAuthentication googleAuth =
            googleUser.authentication;
        final AuthCredential credential = GoogleAuthProvider.credential(
          idToken: googleAuth.idToken,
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
      // The rules check the verified claim; a token minted before it was
      // refreshed could refuse every delete and fail the whole action.
      try {
        await firebaseUser.getIdToken(true);
      } on Object {
        // The cached token is still tried below.
      }

      String? username;
      try {
        final DocumentSnapshot<Map<String, dynamic>> userSnap =
            await _firestore.collection('users').doc(firebaseUser.uid).get();
        username = userSnap.data()?['username'] as String?;
      } on Object {
        // The auth account is deleted even if the document cannot be read.
      }

      // Every cleanup is best-effort: one refused document (an older mirror
      // owned by someone else, a subcollection the rules do not open) must
      // not leave the account undeletable.
      await _deleteSubcollections(firebaseUser.uid);
      if (username != null && username.isNotEmpty) {
        try {
          await _firestore.collection('usernames').doc(username).delete();
        } on Object {
          // Freed on deletion when the owner matches; ignored otherwise.
        }
      }
      final String email = (firebaseUser.email ?? '').trim().toLowerCase();
      if (email.isNotEmpty) {
        try {
          await _firestore.collection('emails').doc(email).delete();
        } on Object {
          // An old mirror may not point at this account; not a blocker.
        }
      }
      try {
        await _firestore.collection('users').doc(firebaseUser.uid).delete();
      } on Object {
        // The auth account is the account; leftover rules-closed data is
        // unreachable once the session ends.
      }

      // The one step that must succeed: the account itself. Its failure is
      // surfaced (recent login, network), so the person can act on it.
      await firebaseUser.delete();
    } on FirebaseAuthException catch (error) {
      throw _mapAuthError(error);
    } on AuthFailure {
      rethrow;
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
      'searches',
      'notifications',
      'devices',
    ];
    const int page = 500;
    for (final String name in collections) {
      try {
        while (true) {
          final QuerySnapshot<Map<String, dynamic>> snap =
              await _firestore.collection('users/$uid/$name').limit(page).get();
          if (snap.docs.isEmpty) break;
          final WriteBatch batch = _firestore.batch();
          for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
              in snap.docs) {
            batch.delete(doc.reference);
          }
          await batch.commit();
          if (snap.docs.length < page) break;
        }
      } on Object catch (error) {
        // A collection that refuses one delete is skipped; the rest and the
        // account deletion still happen.
        DiagnosticsLog.instance.error('auth-delete-$name', error);
      }
    }
    // avatar doc
    try {
      await _firestore.doc('users/$uid/meta/avatar').delete();
    } catch (_) {}
  }

  AuthFailure _mapAuthError(FirebaseAuthException error) {
    switch (error.code) {
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return const AuthInvalidCredentialsFailure();
      case 'email-already-in-use':
        return const AuthEmailInUseFailure();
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
      default:
        return const AuthUnknownFailure();
    }
  }

  void dispose() {}
}

