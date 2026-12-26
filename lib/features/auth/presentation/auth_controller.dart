import 'dart:async';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/session/account_data_purge.dart';
import 'package:anilord/core/session/firestore_cache.dart';
import 'package:anilord/core/session/session_scope.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/startup/startup_providers.dart';
import 'package:anilord/core/utils/app_log.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/auth/data/firebase_auth_repository.dart';
import 'package:anilord/features/auth/domain/account_deletion.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/domain/auth_failure.dart';
import 'package:anilord/features/auth/domain/auth_flow.dart';
import 'package:anilord/features/auth/domain/auth_repository.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';
import 'package:anilord/features/notifications/data/notification_store.dart';
import 'package:anilord/features/sync/data/sync_providers.dart';
import 'package:anilord/features/sync/data/sync_service.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The authentication backend used by every screen. Swapping this provider's
/// implementation for Firebase is the only change the screens ever need.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final repository = FirebaseAuthRepository();
  ref.onDispose(repository.dispose);
  return repository;
});

/// The saved session, kept in sync with the router so redirects are immediate.
final authControllerProvider = AsyncNotifierProvider<AuthController, AppUser?>(
  AuthController.new,
);

class AuthController extends AsyncNotifier<AppUser?> {
  /// Set by [signOut] so a deliberate exit is not reported as an ended
  /// session (and never clears the data twice).
  bool _intentionalSignOut = false;

  /// Cached correction between the device clock and server time.
  Duration? _serverOffset;

  /// When the last successful re-authentication happened. Account deletion
  /// requires this to be fresh (Firebase's recent-login window).
  DateTime? _lastReauthAt;

  static const Duration _recentLoginWindow = Duration(minutes: 5);

  Timer? _profileRetryTimer;
  int _profileRetryAttempt = 0;
  bool _profileRetryInFlight = false;

  /// Kept locally until the backend is ready: the first frame sets the
  /// language before Firebase starts, so this must never touch the repository.
  String _languageCode = 'ar';
  AuthRepository? _readyRepository;

  @override
  Future<AppUser?> build() async {
    final SharedPreferences preferences = ref.read(sharedPreferencesProvider);
    // Firebase starts behind the splash; a pending Firestore cache wipe must
    // finish after Firebase is ready and before any Firestore read or
    // auth-controller stream starts. The splash stays on screen meanwhile.
    await prepareBeforeAuth(
      backend: ref.watch(backendBootstrapperProvider),
      preferences: preferences,
      wipe: ref.watch(firestorePendingWipeProvider),
    );
    final AuthRepository repository = ref.watch(authRepositoryProvider);
    _readyRepository = repository;
    repository.setLanguageCode(_languageCode);
    final Completer<AppUser?> first = Completer<AppUser?>();
    late final StreamSubscription<AppUser?> subscription;
    subscription = repository.authStateChanges().listen(
      (AppUser? user) {
        if (!first.isCompleted) {
          first.complete(user);
          return;
        }
        _onSessionChanged(user);
      },
      onError: (Object error, StackTrace stack) {
        if (!first.isCompleted) first.complete(null);
      },
    );
    ref.onDispose(subscription.cancel);
    ref.onDispose(() => _profileRetryTimer?.cancel());
    final AppUser? user = await first.future;
    // A device that still holds an earlier session's data is cleaned before
    // this session is allowed to read anything.
    await _enterSession(SessionScope.forUser(user));
    final PendingDeletion? pending = PendingDeletion.fromJson(
      preferences.getString(StorageKeys.pendingDeletion),
    );
    if (pending != null) {
      if (user == null) {
        // The Auth account is gone; finish the local cleanup and marker.
        try {
          await _wipeAccountData();
        } catch (_) {}
        await preferences.remove(StorageKeys.pendingDeletion);
        return null;
      }
      if (user.id == pending.uid) {
        return user.copyWith(deletionPending: true);
      }
      await preferences.remove(StorageKeys.pendingDeletion);
    }
    if (user != null && !user.profileKnown) _scheduleProfileRetry();
    return user;
  }

  /// Keeps the router in step with changes made elsewhere: a deleted or
  /// disabled account signs out cleanly and its synced data is cleared.
  void _onSessionChanged(AppUser? user) {
    final AppUser? previous = state.asData?.value;
    unawaited(
      _adoptSession(SessionScope.forUser(previous), user).catchError((
        Object error,
        StackTrace stack,
      ) {
        logError('session', error);
      }),
    );
  }

  /// Moves the device to the scope of [user], wiping the previous account's
  /// data when the two scopes are not a continuation of each other.
  Future<void> _adoptSession(SessionScope previous, AppUser? user) async {
    final SessionScope next = SessionScope.forUser(user);
    final bool deliberateExit = _intentionalSignOut && user == null;
    final bool endedElsewhere =
        user == null &&
        !_intentionalSignOut &&
        previous.id != SessionScope.none.id;
    if (endedElsewhere) {
      // Deleted, disabled or revoked from another device: leave a notice for
      // the sign-in screen and no data behind.
      await _endSession();
    } else if (!deliberateExit && SessionScope.requiresPurge(previous, next)) {
      await _wipeAccountData();
    }
    if (user != null) {
      _intentionalSignOut = false;
    }
    if (!_intentionalSignOut) {
      final SharedPreferences preferences = ref.read(sharedPreferencesProvider);
      if (next.isAccount) {
        await preferences.setString(StorageKeys.sessionScope, next.id);
      } else {
        await preferences.remove(StorageKeys.sessionScope);
      }
    }
    final AppUser? nextUser = user;
    if (nextUser != null && !nextUser.profileKnown) {
      _profileRetryAttempt = 0;
      _scheduleProfileRetry();
    } else {
      _profileRetryTimer?.cancel();
      _profileRetryTimer = null;
    }
    state = AsyncData(user);
  }

  /// Applies the scope of a session that is being established, so no caller
  /// can start reading the new account before the previous one is gone.
  Future<void> _enterSession(SessionScope next) async {
    final SharedPreferences preferences = ref.read(sharedPreferencesProvider);
    final String? stored = preferences.getString(StorageKeys.sessionScope);
    final bool foreign = next.isAccount && stored != null && stored != next.id;
    // An account's data left on a device that now has no session was never
    // cleaned: the app was killed mid sign-out, or the account was disabled.
    final bool leftover = !next.isAccount && !next.isGuest && stored != null;
    if (foreign || leftover) {
      await _wipeAccountData();
    }
    if (next.isAccount) {
      await preferences.setString(StorageKeys.sessionScope, next.id);
    } else {
      await preferences.remove(StorageKeys.sessionScope);
    }
  }

  /// The session ended outside this device: clear the account's data and
  /// leave a one-time notice for the sign-in screen.
  Future<void> _endSession() async {
    await _wipeAccountData();
    try {
      await ref
          .read(sharedPreferencesProvider)
          .setBool('auth.sessionEnded', true);
    } catch (_) {}
  }

  Future<void> signInWithEmail(String email, String password) async {
    final user = await _repository.signInWithEmail(email, password);
    await _enterSession(SessionScope.forUser(user));
    state = AsyncData(user);
    await _setCrashlyticsUser(user);
  }

  Future<void> registerWithEmail({
    required String email,
    required String password,
    String displayName = '',
    String username = '',
  }) async {
    final user = await _repository.registerWithEmail(
      email: email,
      password: password,
      displayName: displayName,
      username: username,
    );
    await _enterSession(SessionScope.forUser(user));
    state = AsyncData(user);
    await _setCrashlyticsUser(user);
  }

  Future<void> signInWithGoogle() async {
    final user = await _repository.signInWithGoogle();
    await _enterSession(SessionScope.forUser(user));
    state = AsyncData(user);
    await _setCrashlyticsUser(user);
  }

  Future<void> continueAsGuest() async {
    final user = await _repository.continueAsGuest();
    await _enterSession(SessionScope.forUser(user));
    state = AsyncData(user);
    await _setCrashlyticsUser(user);
  }

  Future<void> sendPasswordReset(String email) =>
      _repository.sendPasswordReset(email);

  /// Links Google to an email account whose address already exists.
  Future<AppUser> completeGoogleLink({
    required String email,
    required String password,
  }) async {
    final AppUser user = await _repository.completeGoogleLink(
      email: email,
      password: password,
    );
    await _enterSession(SessionScope.forUser(user));
    state = AsyncData(user);
    await _setCrashlyticsUser(user);
    return user;
  }

  /// Sets the language of verification and reset emails. Stored locally and
  /// applied as soon as the backend repository exists, so calling it before
  /// Firebase is initialized can never fail.
  void setLanguageCode(String languageCode) {
    _languageCode = languageCode;
    _readyRepository?.setLanguageCode(languageCode);
  }

  Future<void> sendEmailVerification() => _repository.sendEmailVerification();

  /// Asks the backend, then pushes the fresh user into the state by hand:
  /// `reload()` never emits on `authStateChanges()`, so nothing else would.
  Future<EmailVerificationCheck> checkEmailVerified() async {
    final EmailVerificationCheck result = await _repository
        .checkEmailVerified();
    if (result == EmailVerificationCheck.verified) {
      final AppUser? user = state.asData?.value;
      if (user != null && !user.emailVerified) {
        state = AsyncData(user.copyWith(emailVerified: true));
      }
    }
    return result;
  }

  Future<void> verifyBeforeUpdateEmail(String newEmail) =>
      _repository.verifyBeforeUpdateEmail(newEmail);

  Future<bool> checkUsernameAvailable(String username) =>
      _repository.checkUsernameAvailable(username);

  // ------------------------------------------------- unknown profile retry

  void _scheduleProfileRetry() {
    _profileRetryTimer?.cancel();
    final Duration delay = const ProfileRetryBackoff().delayFor(
      _profileRetryAttempt,
    );
    _profileRetryTimer = Timer(delay, () {
      unawaited(_retryProfileInBackground());
    });
  }

  Future<void> _retryProfileInBackground() async {
    if (_profileRetryInFlight) return;
    final AppUser? current = state.asData?.value;
    if (current == null || current.profileKnown) return;
    _profileRetryInFlight = true;
    try {
      final AppUser? fresh = await _repository.refreshProfile();
      if (state.asData?.value?.id != current.id) return;
      if (fresh != null && fresh.profileKnown) {
        _profileRetryAttempt = 0;
        state = AsyncData(fresh);
        return;
      }
    } catch (_) {
      // Keep the neutral unknown state and try again later.
    } finally {
      _profileRetryInFlight = false;
    }
    final AppUser? now = state.asData?.value;
    if (now != null && !now.profileKnown) {
      _profileRetryAttempt++;
      _scheduleProfileRetry();
    }
  }

  /// Manual retry from the neutral unknown-profile screen.
  Future<void> retryProfileLoad() async {
    final AppUser? current = state.asData?.value;
    if (current == null) return;
    _profileRetryTimer?.cancel();
    _profileRetryTimer = null;
    _profileRetryAttempt = 0;
    try {
      final AppUser? fresh = await _repository.refreshProfile();
      if (fresh != null &&
          fresh.profileKnown &&
          state.asData?.value?.id == current.id) {
        state = AsyncData(fresh);
        return;
      }
    } catch (_) {
      // The screen keeps the retry button available.
    }
    final AppUser? now = state.asData?.value;
    if (now != null && !now.profileKnown) {
      _scheduleProfileRetry();
    }
  }

  /// Completes the profile in one atomic write and moves the session state
  /// so the router leaves the completion flow immediately.
  Future<AppUser> completeProfile({
    required String username,
    required String displayName,
    required DateTime birthDate,
    required String countryCode,
    String? avatarUrl,
  }) async {
    final AppUser user = await _repository.completeProfile(
      username: username,
      displayName: displayName,
      birthDate: birthDate,
      countryCode: countryCode,
      avatarUrl: avatarUrl,
    );
    state = AsyncData(user);
    await _setCrashlyticsUser(user);
    return user;
  }

  Future<AppUser> updateProfile({
    required String displayName,
    required String username,
    String? avatarUrl,
    bool clearAvatar = false,
  }) async {
    final AppUser user = await _repository.updateProfile(
      displayName: displayName,
      username: username,
      avatarUrl: avatarUrl,
      clearAvatar: clearAvatar,
    );
    state = AsyncData(user);
    return user;
  }

  /// Changes only the display name; the 24-hour limit is enforced on the
  /// server and rechecked in the repository transaction.
  Future<AppUser> updateDisplayName(String displayName) async {
    final AppUser user = await _repository.updateDisplayName(displayName);
    state = AsyncData(user);
    return user;
  }

  /// Changes only the username; the reservation and the 7-day limit are
  /// enforced atomically in the repository transaction.
  Future<AppUser> updateUsername(String username) async {
    final AppUser user = await _repository.updateUsername(username);
    state = AsyncData(user);
    return user;
  }

  /// The one-time server-clock offset for the change-limit countdowns.
  Future<DateTime> serverNow({bool refresh = false}) async {
    if (_serverOffset == null || refresh) {
      final DateTime server = await _repository.fetchServerTime();
      _serverOffset = server.toUtc().difference(DateTime.now().toUtc());
    }
    return DateTime.now().toUtc().add(_serverOffset!);
  }

  Future<AppUser> updateDetails({
    int? age,
    DateTime? birthDate,
    String? countryCode,
    String? preferredLanguage,
    bool? syncEnabled,
    bool? profileComplete,
  }) async {
    final AppUser user = await _repository.updateDetails(
      age: age,
      birthDate: birthDate,
      countryCode: countryCode,
      preferredLanguage: preferredLanguage,
      syncEnabled: syncEnabled,
      profileComplete: profileComplete,
    );
    state = AsyncData(user);
    return user;
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) => _repository.changePassword(
    currentPassword: currentPassword,
    newPassword: newPassword,
  );

  Future<AppUser> linkProvider(String provider) async {
    final AppUser user = await _repository.linkProvider(provider);
    state = AsyncData(user);
    return user;
  }

  /// Adds a password sign-in to a Google account.
  Future<AppUser> linkEmailPassword({required String password}) async {
    final AppUser user = await _repository.linkEmailPassword(
      password: password,
    );
    state = AsyncData(user);
    return user;
  }

  Future<AppUser> unlinkProvider(String provider) async {
    final AppUser user = await _repository.unlinkProvider(provider);
    state = AsyncData(user);
    return user;
  }

  Future<void> reauthenticate({String? password, bool google = false}) async {
    await _repository.reauthenticate(password: password, google: google);
    _lastReauthAt = DateTime.now();
  }

  bool get _hasFreshReauth {
    final DateTime? at = _lastReauthAt;
    if (at == null) return false;
    return DateTime.now().difference(at) <= _recentLoginWindow;
  }

  /// Starts account deletion. Requires a fresh re-authentication immediately
  /// before this call; the marker, cloud data and Auth user are handled by the
  /// repository, then local data is cleared last.
  Future<void> deleteAccount() async {
    final AppUser? current = state.asData?.value;
    if (current == null || current.isGuest) {
      throw const AuthInvalidCredentialsFailure();
    }
    if (!_hasFreshReauth) throw const AuthRequiresRecentLoginFailure();
    await _repository.deleteAccount();
    await _finishLocalDeletion(current.id);
  }

  /// Resumes an interrupted deletion after the user re-authenticated.
  Future<void> resumeAccountDeletion() async {
    final AppUser? current = state.asData?.value;
    if (!_hasFreshReauth) throw const AuthRequiresRecentLoginFailure();
    await _repository.resumeDeleteAccount();
    await _finishLocalDeletion(current?.id ?? '');
  }

  Future<void> _finishLocalDeletion(String uid) async {
    _intentionalSignOut = true;
    try {
      await ref.read(syncServiceProvider).detach();
    } catch (_) {}
    await _pauseAccountDownloads();
    await _wipeAccountData();
    try {
      final SharedPreferences preferences = ref.read(sharedPreferencesProvider);
      if (uid.isNotEmpty) {
        await preferences.remove('${StorageKeys.profileCompletePrefix}$uid');
      }
      await preferences.remove(StorageKeys.pendingDeletion);
      await preferences.remove(StorageKeys.sessionScope);
    } catch (_) {}
    _lastReauthAt = null;
    state = const AsyncData(null);
  }

  /// Leaves the account, in a fixed order: flush what can still be saved,
  /// stop everything tied to the account, wipe what it left on the device,
  /// then sign the backend out.
  Future<void> signOut() async {
    _intentionalSignOut = true;
    final SharedPreferences preferences = ref.read(sharedPreferencesProvider);
    final SyncService sync = ref.read(syncServiceProvider);
    // 1. A last flush, bounded so a dead network never holds the screen.
    try {
      await Future.wait<void>(<Future<void>>[
        sync.flushProgress(),
        sync.flushStats(),
      ]).timeout(const Duration(seconds: 5));
    } on Object {
      // Whatever is left is dropped with the account's data below.
    }
    // 2. Stop the listeners and the outbox first: nothing of this account may
    //    be written while it is being removed.
    try {
      await sync.detach();
    } catch (_) {}
    // 3. Transfers belong to this account and are paused, not deleted.
    await _pauseAccountDownloads();
    // 4-6. Notifications, scoped storage and the backend's local cache.
    await _wipeAccountData();
    // 7. Firebase and Google, so the chooser appears next time.
    await _repository.signOut();
    // 8. A clean session for the next account.
    await preferences.remove(StorageKeys.sessionScope);
    state = const AsyncData(null);
  }

  /// Pauses every running transfer of the current scope: it resumes for this
  /// account only, never for the next one.
  Future<void> _pauseAccountDownloads() async {
    try {
      final List<DownloadItem> items =
          ref.read(downloadItemsProvider).asData?.value ??
          const <DownloadItem>[];
      final List<DownloadItem> active = <DownloadItem>[
        for (final DownloadItem item in items)
          if (item.status.isActive) item,
      ];
      if (active.isEmpty) return;
      final DownloadService service = await ref
          .read(downloadServiceProvider.future)
          .timeout(const Duration(seconds: 3));
      for (final DownloadItem item in active) {
        await service.pause(item.id);
      }
    } on Object {
      // A downloader that is not ready has nothing running.
    }
  }

  /// Removes every record of the current account from the device.
  Future<void> _wipeAccountData() async {
    try {
      await NotificationService.instance.cancelAll();
    } catch (_) {}
    try {
      await NotificationStore.instance?.clear();
    } catch (_) {}
    final SharedPreferences preferences = ref.read(sharedPreferencesProvider);
    try {
      await AccountDataPurge.wipePreferences(preferences);
    } catch (_) {}
    await AccountDataPurge.wipeBoxes();
    try {
      await _repository.clearLocalCaches();
    } catch (_) {}
    AccountDataPurge.clearImageCaches();
    await _clearCrashlyticsIdentity();
  }

  /// Nothing of the previous account may stay attached to a crash report.
  Future<void> _clearCrashlyticsIdentity() async {
    try {
      await FirebaseCrashlytics.instance.setUserIdentifier('');
      for (final String key in <String>[
        'sync_enabled',
        'content_kinds',
        'app_version',
        'build_number',
      ]) {
        await FirebaseCrashlytics.instance.setCustomKey(key, '');
      }
    } catch (_) {}
  }

  /// Turns the current guest into a real account.
  ///
  /// The local mock registers a new account; when Firebase replaces it, this
  /// links the guest's data to the new credentials instead of discarding it.
  Future<void> upgradeGuest({
    required String displayName,
    required String username,
    required String email,
    required String password,
  }) async {
    final user = await _repository.registerWithEmail(
      displayName: displayName,
      username: username,
      email: email,
      password: password,
    );
    await _enterSession(SessionScope.forUser(user));
    state = AsyncData(user);
    await _setCrashlyticsUser(user);
  }

  AuthRepository get _repository => ref.read(authRepositoryProvider);

  Future<void> _setCrashlyticsUser(AppUser? user) async {
    try {
      await FirebaseCrashlytics.instance.setUserIdentifier(
        user?.isGuest == true ? 'guest' : (user?.id ?? ''),
      );
      // Custom keys (never email/name).
      try {
        final PackageInfo info = await PackageInfo.fromPlatform();
        await FirebaseCrashlytics.instance.setCustomKey(
          'app_version',
          info.version,
        );
        await FirebaseCrashlytics.instance.setCustomKey(
          'build_number',
          info.buildNumber,
        );
      } catch (_) {}
      if (user != null) {
        await FirebaseCrashlytics.instance.setCustomKey(
          'sync_enabled',
          user.syncEnabled,
        );
        try {
          final ContentPreferences prefs = ref.read(contentPreferencesProvider);
          await FirebaseCrashlytics.instance.setCustomKey(
            'content_kinds',
            prefs.kinds.map((ContentKind k) => k.name).join(','),
          );
        } catch (_) {}
      }
    } catch (_) {
      // Crashlytics is best-effort.
    }
  }
}
