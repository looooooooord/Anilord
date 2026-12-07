import 'dart:async';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/session/account_data_purge.dart';
import 'package:anilord/core/session/session_scope.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/features/auth/data/firebase_auth_repository.dart';
import 'package:anilord/features/auth/domain/account_verification.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/domain/auth_repository.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/devices/data/device_providers.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';
import 'package:anilord/features/notifications/data/notification_store.dart';
import 'package:anilord/features/sync/data/sync_providers.dart';
import 'package:anilord/features/sync/data/sync_service.dart';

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

  /// The one revoke already handled for this session, so the guard and the
  /// session stream cannot purge the same account twice.
  bool _revokedHandled = false;

  /// The wipe a scope change is running, awaited before the new account's
  /// sync starts so nothing of the previous one is written or read.
  Future<void>? _transition;

  /// The wipe in flight, so a sign-in and the session stream never remove the
  /// same data twice at once.
  Future<void>? _wiping;

  @override
  Future<AppUser?> build() async {
    final AuthRepository repository = ref.watch(authRepositoryProvider);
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
    final AppUser? user = await first.future;
    // A device that still holds an earlier session's data is cleaned before
    // this session is allowed to read anything.
    await _enterSession(SessionScope.forUser(user));
    // Cold start after the account was deleted on another device: the stored
    // session is only a claim. A confirmed answer ends it here, before the app
    // shows anything, and leaves no data behind. An offline launch keeps the
    // session and the in-app guard re-checks when the network returns.
    if (user != null && !user.isGuest) {
      final AccountVerification check = await _repository.verifyAccount();
      if (check == AccountVerification.deleted) {
        DiagnosticsLog.instance.event('account', 'deleted before launch');
        _intentionalSignOut = true;
        await _revokeSession();
        return null;
      }
      // A device signed out from another phone also leaves at launch, with no
      // popup. Offline answers `null` and keeps the session.
      try {
        final bool? revoked = await ref
            .read(deviceRepositoryProvider)
            .ownRevokedOnServer(user.id);
        if (revoked == true) {
          DiagnosticsLog.instance.event('devices', 'revoked before launch');
          _intentionalSignOut = true;
          await _revokeSession();
          return null;
        }
      } on Object catch (error) {
        DiagnosticsLog.instance.error('devices', error);
      }
    }
    return user;
  }

  /// Keeps the router in step with changes made elsewhere: a deleted or
  /// disabled account signs out cleanly and its synced data is cleared.
  void _onSessionChanged(AppUser? user) {
    final AppUser? previous = state.asData?.value;
    _transition = _adoptSession(
      SessionScope.forUser(previous),
      user,
    ).catchError((Object error, StackTrace stack) {
      DiagnosticsLog.instance.error('session', error);
    });
  }

  /// Moves the device to the scope of [user], wiping the previous account's
  /// data when the two scopes are not a continuation of each other.
  Future<void> _adoptSession(SessionScope previous, AppUser? user) async {
    final SessionScope next = SessionScope.forUser(user);
    final bool deliberateExit = _intentionalSignOut && user == null;
    final bool endedElsewhere =
        user == null && !_intentionalSignOut && previous.id != SessionScope.none.id;
    if (endedElsewhere) {
      // Deleted, disabled or revoked from another device: leave a notice for
      // the sign-in screen and no data behind.
      await _endSession();
    } else if (!deliberateExit && SessionScope.requiresPurge(previous, next)) {
      await _wipeAccountData();
    }
    if (user != null) {
      _intentionalSignOut = false;
      _revokedHandled = false;
    }
    if (!_intentionalSignOut) {
      final SharedPreferences preferences = ref.read(
        sharedPreferencesProvider,
      );
      if (next.isAccount) {
        await preferences.setString(StorageKeys.sessionScope, next.id);
      } else {
        await preferences.remove(StorageKeys.sessionScope);
      }
    }
    state = AsyncData(user);
  }

  /// Applies the scope of a session that is being established, so no caller
  /// can start reading the new account before the previous one is gone.
  Future<void> _enterSession(SessionScope next) async {
    final SharedPreferences preferences = ref.read(sharedPreferencesProvider);
    final String? stored = preferences.getString(StorageKeys.sessionScope);
    // Only a scope that still names an account can belong to somebody else.
    // A guest session never stores one, and turning a guest into an account is
    // a continuation: the guest's library becomes the account's library.
    final bool storedAccount = stored != null && stored.startsWith('user:');
    final bool foreign = next.isAccount && storedAccount && stored != next.id;
    // An account's data left on a device that now has no session was never
    // cleaned: the app was killed mid sign-out, or the account was disabled.
    final bool leftover = !next.isAccount && storedAccount;
    if (foreign || leftover) {
      await _wipeAccountData();
    }
    if (next.isAccount) {
      await preferences.setString(StorageKeys.sessionScope, next.id);
    } else {
      await preferences.remove(StorageKeys.sessionScope);
    }
  }

  /// The session ended outside this device: clear the account's data. No
  /// notice is left for the next launch — a deletion the app learns about
  /// while it is open gets a dialog, a cold start gets none.
  Future<void> _endSession() async {
    await _wipeAccountData();
  }

  /// Ends the current session because the server says the account is gone,
  /// in the fixed order every exit uses: stop the account's work, wipe what it
  /// left, then sign the backend out.
  Future<void> _revokeSession() async {
    try {
      await ref.read(syncServiceProvider).detach();
    } catch (_) {}
    await _pauseAccountDownloads();
    await _wipeAccountData();
    try {
      await _repository.signOut();
    } catch (_) {}
    try {
      await ref
          .read(sharedPreferencesProvider)
          .remove(StorageKeys.sessionScope);
    } catch (_) {}
  }

  /// Called by the in-app guard when a server answer proves the account was
  /// deleted or revoked while the app was open. The caller shows the dialog.
  Future<void> handleAccountRevoked() async {
    if (_revokedHandled) return;
    _revokedHandled = true;
    _intentionalSignOut = true;
    await _revokeSession();
    state = const AsyncData(null);
  }

  Future<void> signInWithEmail(String email, String password) async {
    final user = await _repository.signInWithEmail(email, password);
    await _enterSession(SessionScope.forUser(user));
    state = AsyncData(user);
    await _setCrashlyticsUser(user);
    await _syncFor(user);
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
    await _syncFor(user);
  }

  Future<void> signInWithGoogle() async {
    final user = await _repository.signInWithGoogle();
    await _enterSession(SessionScope.forUser(user));
    state = AsyncData(user);
    await _setCrashlyticsUser(user);
    await _syncFor(user);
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
    await _syncFor(user);
    return user;
  }

  /// Sets the language of verification and reset emails.
  void setLanguageCode(String languageCode) =>
      _repository.setLanguageCode(languageCode);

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

  /// Whether the address already belongs to an account.
  Future<bool> isEmailRegistered(String email) =>
      _repository.isEmailRegistered(email);

  /// Asks the server whether this session's account still exists.
  Future<AccountVerification> verifyAccount() => _repository.verifyAccount();

  Future<AppUser> updateProfile({
    required String displayName,
    required String username,
    String? avatarUrl,
    bool clearAvatar = false,
    bool initialProfile = false,
  }) async {
    final AppUser user = await _repository.updateProfile(
      displayName: displayName,
      username: username,
      avatarUrl: avatarUrl,
      clearAvatar: clearAvatar,
      initialProfile: initialProfile,
    );
    state = AsyncData(user);
    return user;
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

  Future<void> reauthenticate({String? password, bool google = false}) =>
      _repository.reauthenticate(password: password, google: google);

  Future<void> deleteAccount() async {
    _intentionalSignOut = true;
    await _repository.deleteAccount();
    try {
      await ref.read(syncServiceProvider).detach();
    } catch (_) {}
    await _pauseAccountDownloads();
    await _wipeAccountData();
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

  /// Removes every record of the current account from the device, once.
  ///
  /// Two paths can ask for it in the same moment (the session stream and the
  /// sign-in call). They share the work instead of clearing boxes underneath
  /// each other while a screen is reading them.
  Future<void> _wipeAccountData() {
    final Future<void>? running = _wiping;
    if (running != null) return running;
    final Future<void> run = _wipeAccountDataNow();
    _wiping = run;
    return run.whenComplete(() {
      if (identical(_wiping, run)) _wiping = null;
    });
  }

  Future<void> _wipeAccountDataNow() async {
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
    state = AsyncData(user);
  }

  AuthRepository get _repository => ref.read(authRepositoryProvider);

  Future<void> _syncFor(AppUser? user) async {
    if (user == null || user.isGuest) return;
    if (!user.syncEnabled) return;
    // The rules refuse sync data until the address is verified and the profile
    // complete; attaching earlier only produced silent permission failures.
    if (!user.emailVerified || !user.profileComplete) return;
    // Never start the new account's sync before the previous one is wiped.
    final Future<void>? transition = _transition;
    if (transition != null) {
      try {
        await transition;
      } catch (_) {}
    }
    try {
      await ref.read(syncServiceProvider).attach(user.id, enabled: true);
    } catch (_) {
      // Sync is best-effort; the app works offline.
    }
  }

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
