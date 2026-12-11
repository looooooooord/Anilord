import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/sources/config/source_config_provider.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/session/account_notice.dart';
import 'package:anilord/core/session/session_providers.dart';
import 'package:anilord/core/session/session_scope.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/system/launcher_icon.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/system/orientation_guard.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/core/updates/app_update.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_skeleton.dart';
import 'package:anilord/core/widgets/app_scroll_behavior.dart';
import 'package:anilord/core/widgets/snapshot_transition.dart';
import 'package:anilord/core/widgets/system_ui_frame.dart';
import 'package:anilord/features/devices/data/device_providers.dart';
import 'package:anilord/features/devices/data/device_session.dart';
import 'package:anilord/features/downloads/data/download_notifications.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/auth/data/account_guard.dart';
import 'package:anilord/features/auth/domain/account_state.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/sync/data/sync_providers.dart';
import 'package:anilord/features/explore/data/recent_searches.dart';
import 'package:anilord/features/library/data/continue_watching.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/notifications/data/notification_settings_controller.dart';
import 'package:anilord/features/watch_stats/data/watch_stats_providers.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/notifications/data/library_alert_index.dart';
import 'package:anilord/features/notifications/data/notification_status.dart';
import 'package:anilord/features/notifications/data/notification_store.dart';
import 'package:anilord/features/notifications/data/notification_worker.dart';
import 'package:anilord/features/notifications/domain/notification_target.dart';

class AnilordApp extends ConsumerStatefulWidget {
  const AnilordApp({super.key});

  @override
  ConsumerState<AnilordApp> createState() => _AnilordAppState();
}

class _AnilordAppState extends ConsumerState<AnilordApp> {
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: () {
      ref.read(sourceConfigProvider.notifier).refreshIfStale();
      // The bell and the shade are checked again on every return to the app.
      unawaited(_refreshNotifications());
      // A long background can hide a deletion: ask the server directly once.
      unawaited(_guard?.verifyNow() ?? Future<void>.value());
      unawaited(_deviceSession?.resume() ?? Future<void>.value());
      // Back in the foreground: re-attach a start that was offline or
      // unverified, then send anything the outbox still holds.
      unawaited(ref.read(syncServiceProvider).ensureAttached());
    },
    onPause: () {
      unawaited(ref.read(syncServiceProvider).flushProgress());
      unawaited(ref.read(syncServiceProvider).flushStats());
      unawaited(ref.read(syncServiceProvider).flushOutbox());
    },
    onInactive: () {
      unawaited(ref.read(syncServiceProvider).flushProgress());
      unawaited(ref.read(syncServiceProvider).flushStats());
      unawaited(ref.read(syncServiceProvider).flushOutbox());
    },
  );

  @override
  void initState() {
    super.initState();
    // Verification and reset emails follow the app language.
    ref
        .read(authControllerProvider.notifier)
        .setLanguageCode(ref.read(localeControllerProvider).languageCode);
    ref.listen<Locale>(localeControllerProvider, (
      Locale? previous,
      Locale next,
    ) {
      ref
          .read(authControllerProvider.notifier)
          .setLanguageCode(next.languageCode);
    });
    ref.listen<AsyncValue<AppUser?>>(
      authControllerProvider,
      (AsyncValue<AppUser?>? previous, AsyncValue<AppUser?> next) =>
          _applySession(next.asData?.value),
    );
    accountNotice.addListener(_showAccountNotice);
    notificationIntent.addListener(_openNotification);
    downloadNotificationIntent.addListener(_applyDownloadIntent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // A cold start with an existing session never emits on the listener
      // above, which left sync and the device registration switched off until
      // something changed the account: another phone then showed nothing and
      // the devices list stayed empty. Apply the session already in hand.
      _applySession(ref.read(authControllerProvider).asData?.value);
      _openNotification();
      // One clean question, once, after the splash has settled.
      unawaited(
        Future<void>.delayed(const Duration(seconds: 3), () {
          final BuildContext? context = appNavigatorKey.currentContext;
          if (!mounted || context == null || !context.mounted) return;
          unawaited(
            maybeAskBatteryOptimization(
              ref.read(sharedPreferencesProvider),
              context,
            ),
          );
        }),
      );
      // Warms the downloader so interrupted episodes resume on start-up.
      ref.read(downloadServiceProvider);
      // An action pressed while the app was closed arrives before this
      // widget exists, so it is applied once the first frame is up.
      _applyDownloadIntent();
    });
  }

  AccountGuard? _guard;
  DeviceSession? _deviceSession;
  Timer? _noticeRetry;

  /// Everything tied to the current session: the account watcher, the device
  /// registration and the sync service. Called for every session, including
  /// the one a cold start already has.
  void _applySession(AppUser? user) {
    _watchAccount(user);
    // The rules only accept sync data from a verified, complete account;
    // attaching earlier meant the first pulls and writes were refused and
    // looked like an empty account.
    final bool syncable =
        user != null &&
        !user.isGuest &&
        user.syncEnabled &&
        accountStateOf(user) == AccountState.complete;
    if (!syncable) {
      unawaited(ref.read(syncServiceProvider).detach());
      return;
    }
    unawaited(ref.read(syncServiceProvider).attach(user.id, enabled: true));
  }

  /// Folds what the background check wrote, then checks again, so a phone
  /// left closed for hours is current the moment it opens.
  Future<void> _refreshNotifications() async {
    final SharedPreferences preferences = ref.read(sharedPreferencesProvider);
    try {
      await NotificationStore.instance?.mergeInbox();
      await NotificationRunner.flushIfDue(preferences);
      // A phone unlocked every minute must not read every catalogue every
      // time; ten minutes is close enough to «on resume».
      final DateTime? last = DateTime.tryParse(
        preferences.getString(StorageKeys.notificationLastCheck) ?? '',
      );
      final bool stale =
          last == null ||
          DateTime.now().difference(last) >= const Duration(minutes: 10);
      if (stale) await NotificationRunner.checkNow(preferences);
      await NotificationStore.instance?.mergeInbox();
    } on Object {
      // A failed check is logged inside the runner; the app keeps running.
    }
  }

  /// Watches the account's document only while the app is inside it.
  void _watchAccount(AppUser? user) {
    // A device belongs to any signed-in account, verified or not: the rules
    // let the owner manage its own devices, and a phone that only appears
    // after verification was missing from the list for the whole registration.
    final bool watchable = user != null && !user.isGuest;
    if (!watchable) {
      _guard?.stop();
      _guard = null;
      _deviceSession?.stop();
      _deviceSession = null;
      return;
    }
    if (_guard?.uid == user.id) return;
    _guard?.stop();
    _deviceSession?.stop();
    _deviceSession = DeviceSession(
      repository: ref.read(deviceRepositoryProvider),
      uid: user.id,
      onRevoked: () {
        accountNotice.value = AccountNotice.deviceRevoked;
        unawaited(
          ref.read(authControllerProvider.notifier).handleAccountRevoked(),
        );
      },
    )..start();
    _guard = AccountGuard(
      firestore: FirebaseFirestore.instance,
      uid: user.id,
      verify: () => ref.read(authControllerProvider.notifier).verifyAccount(),
      onDeleted: () {
        accountNotice.value = AccountNotice.deleted;
        unawaited(
          ref.read(authControllerProvider.notifier).handleAccountRevoked(),
        );
      },
    )..start();
  }

  /// One non-dismissible note over the sign-in screen for a session that ended
  /// while the app was open. A cold start never needs it.
  void _showAccountNotice() {
    final AccountNotice? notice = accountNotice.value;
    if (notice == null) return;
    _noticeRetry?.cancel();
    _noticeRetry = Timer(const Duration(milliseconds: 250), () async {
      final BuildContext? context = appNavigatorKey.currentContext;
      if (context == null) {
        if (accountNotice.value != null) _showAccountNotice();
        return;
      }
      final AppLocalizations l10n = AppLocalizations.of(context);
      accountNotice.value = null;
      await AppSheets.dialog<void>(
        context,
        title: switch (notice) {
          AccountNotice.deleted => l10n.accountDeletedTitle,
          AccountNotice.deviceRevoked => l10n.deviceRevokedTitle,
        },
        primaryLabel: l10n.okay,
        dismissible: false,
      );
    });
  }

  @override
  void dispose() {
    accountNotice.removeListener(_showAccountNotice);
    _noticeRetry?.cancel();
    _guard?.stop();
    _deviceSession?.stop();
    _lifecycle.dispose();
    notificationIntent.removeListener(_openNotification);
    downloadNotificationIntent.removeListener(_applyDownloadIntent);
    super.dispose();
  }

  /// A notification button pauses, resumes or cancels the very task the
  /// interface is showing, whether the app was in the background or closed.
  void _applyDownloadIntent() {
    final DownloadNotificationIntent? intent = downloadNotificationIntent.value;
    if (intent == null) return;
    downloadNotificationIntent.value = null;
    unawaited(() async {
      try {
        final DownloadService service = await ref.read(
          downloadServiceProvider.future,
        );
        switch (intent.action) {
          case DownloadNotificationAction.pause:
            await service.pause(intent.downloadId);
          case DownloadNotificationAction.resume:
            await service.resume(intent.downloadId);
          case DownloadNotificationAction.cancel:
            await service.cancel(intent.downloadId);
        }
      } on Object {
        // A notification action is a shortcut; the page stays authoritative.
      }
    }());
  }

  /// A notification tapped while the app is running opens its own screen: the
  /// player for a library episode, the latest tab for the digest.
  void _openNotification() {
    final NotificationTarget? target = notificationIntent.value;
    if (target == null || !mounted) return;
    final GoRouter router = ref.read(routerProvider);
    // The splash decides where the entrance lands and reads the same target.
    if (router.state.uri.path == AppRoutes.splash) return;
    notificationIntent.value = null;
    router.push(target.path);
  }

  @override
  Widget build(BuildContext context) {
    final GoRouter router = ref.watch(routerProvider);
    final Locale locale = ref.watch(localeControllerProvider);
    final AppThemeMode themeMode = ref.watch(themeControllerProvider);
    final bool amoled = ref.watch(amoledModeProvider);
    final AppSettings settings = ref.watch(appSettingsProvider);

    // The device holds one account at a time. When the scope changes, every
    // preference-backed state is rebuilt from the new, empty scope; the
    // providers that read a box already watch the scope themselves.
    ref.listen<SessionScope>(sessionScopeProvider, (
      SessionScope? previous,
      SessionScope next,
    ) {
      if (previous?.id == next.id) return;
      ref.invalidate(contentPreferencesProvider);
      ref.invalidate(adultContentPreferenceProvider);
      ref.invalidate(recentSearchesProvider);
      ref.invalidate(notificationSettingsProvider);
      ref.invalidate(appSettingsProvider);
      ref.invalidate(libraryEntriesProvider);
      ref.invalidate(watchProgressProvider);
      ref.invalidate(watchStatsDailyProvider);
      ref.invalidate(watchStatsTotalsProvider);
      ref.invalidate(continueWatchingProvider);
      ref.invalidate(downloadStoreFutureProvider);
      ref.invalidate(downloadItemsProvider);
    });

    // Turning +18 content on or off, or the age lock lifting, applies to every
    // open list at once instead of after a restart.
    ref.listen<bool>(adultContentEnabledProvider, (bool? previous, bool next) {
      if (previous == next) return;
      ref.invalidate(animeRepositoryProvider);
      ref.invalidate(latestFeedProvider);
      ref.invalidate(featuredBatchesProvider);
      ref.invalidate(featuredFeedProvider);
      ref.invalidate(searchFeedProvider);
      ref.invalidate(libraryEntriesProvider);
      ref.invalidate(downloadItemsProvider);
      ref.invalidate(continueWatchingProvider);
    });

    ref.listen<AsyncValue<List<LibraryEntry>>>(libraryEntriesProvider, (
      AsyncValue<List<LibraryEntry>>? previous,
      AsyncValue<List<LibraryEntry>> next,
    ) {
      final List<LibraryEntry>? entries = next.asData?.value;
      if (entries == null) return;
      updateLibraryAlertIndex(ref.read(sharedPreferencesProvider), entries);
    });

    return ToastificationWrapper(
      config: const ToastificationConfig(
        alignment: AlignmentDirectional.bottomCenter,
        animationDuration: AppDurations.toast,
        maxToastLimit: 1,
        applyMediaQueryViewInsets: true,
      ),
      child: SnapshotBoundary(
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          onGenerateTitle: (BuildContext context) =>
              AppLocalizations.of(context).appName,
          theme: AppTheme.light,
          darkTheme: amoled ? AppTheme.black : AppTheme.dark,
          themeMode: themeMode.themeMode,
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: <LocalizationsDelegate<dynamic>>[
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          routerConfig: router,
          scrollBehavior: const AppScrollBehavior(),
          builder: (BuildContext context, Widget? child) => LauncherIconSync(
            themeMode: themeMode,
            child: SystemUiFrame(
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  // Keep the device font size instead of replacing it, and let
                  // the app's own «حجم الخط» multiply it. One cap at 1.3 keeps
                  // every layout inside the range the app was checked for.
                  textScaler: TextScaler.linear(
                    resolveTextScale(
                      MediaQuery.textScalerOf(context).scale(1),
                      settings.textScale,
                    ),
                  ),
                ),
                child: OrientationGuard(
                  router: router,
                  child: AppSkeleton.root(
                    context,
                    AppUpdateGate(child: child ?? const SizedBox.shrink()),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
