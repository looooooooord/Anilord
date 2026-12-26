import 'dart:async';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/l10n/locale_fade.dart';
import 'package:anilord/core/navigation/focus_policy.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/session/session_providers.dart';
import 'package:anilord/core/session/session_scope.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/config/source_config_provider.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/sources/support/cover_placeholder.dart';
import 'package:anilord/core/system/connectivity_status.dart';
import 'package:anilord/core/system/launcher_icon.dart';
import 'package:anilord/core/system/orientation_guard.dart';
import 'package:anilord/core/theme/accent_controller.dart';
import 'package:anilord/core/theme/accent_theme.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/core/theme/theme_reveal.dart';
import 'package:anilord/core/updates/app_update.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/app_offline_strip.dart';
import 'package:anilord/core/widgets/app_scroll_behavior.dart';
import 'package:anilord/core/widgets/system_ui_frame.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/downloads/data/download_notifications.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/explore/data/recent_searches.dart';
import 'package:anilord/features/library/data/continue_watching.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/notifications/data/library_alert_index.dart';
import 'package:anilord/features/notifications/data/notification_settings_controller.dart';
import 'package:anilord/features/notifications/data/notification_worker.dart';
import 'package:anilord/features/notifications/domain/notification_target.dart';
import 'package:anilord/features/sync/data/sync_providers.dart';
import 'package:anilord/features/sync/data/sync_scheduler.dart';
import 'package:anilord/features/sync/domain/sync_mode.dart';
import 'package:anilord/features/watch_stats/data/watch_stats_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class AnilordApp extends ConsumerStatefulWidget {
  const AnilordApp({super.key});

  @override
  ConsumerState<AnilordApp> createState() => _AnilordAppState();
}

class _AnilordAppState extends ConsumerState<AnilordApp>
    with SingleTickerProviderStateMixin {
  String? _syncedUserId;
  SyncMode? _syncedMode;
  bool _verifiedSynced = false;

  /// The language switch fades the live tree; it never captures the screen.
  late final LocaleFadeController _localeFade = LocaleFadeController(
    vsync: this,
    initial: ref.read(localeControllerProvider),
    onApply: () => setState(() {}),
  );

  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: () {
      launcherIcons.lifecycle(AppLifecycleState.resumed);
      ref.read(sourceConfigProvider.notifier).refreshIfStale();
      // Coming back to the app pulls what the other devices wrote meanwhile.
      _syncOnResume();
      // A launch that lasted for hours still gets the newest episodes, instead
      // of waiting for the next periodic background check.
      unawaited(
        NotificationRunner.checkNow(ref.read(sharedPreferencesProvider)),
      );
    },
    onPause: () {
      // The launcher icon is switched only now, never while the app is on
      // screen: flipping the activity-alias under a running app makes some
      // launchers close it.
      launcherIcons.lifecycle(AppLifecycleState.paused);
      // Flush the content cache index while paused instead of on every read.
      try {
        final AnimeRepository repository = ref.read(animeRepositoryProvider);
        unawaited(repository.flushCache());
      } on Object {
        // Nothing to flush before the content stack exists.
      }
      if (_hasAccount()) {
        unawaited(ref.read(syncServiceProvider).onBackground());
      }
    },
  );

  bool _hasAccount() {
    final AppUser? user = ref.read(authControllerProvider).asData?.value;
    return user != null && !user.isGuest && user.emailVerified;
  }

  /// Resume only flushes dirty items and reattaches listeners with the
  /// stored cursor. It never reads a collection.
  void _syncOnResume() {
    final AppUser? user = ref.read(authControllerProvider).asData?.value;
    if (user == null || user.isGuest || !user.emailVerified) return;
    final SyncMode mode = SyncModeX.fromName(
      ref.read(sharedPreferencesProvider).getString(SyncModeX.preferenceKey),
    );
    if (mode.isOff) return;
    unawaited(ref.read(syncServiceProvider).onResume());
  }

  @override
  void initState() {
    super.initState();
    // Verification and reset emails follow the app language.
    ref
        .read(authControllerProvider.notifier)
        .setLanguageCode(ref.read(localeControllerProvider).languageCode);
    notificationIntent.addListener(_openNotification);
    downloadNotificationIntent.addListener(_applyDownloadIntent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openNotification();
      // Warms the downloader so interrupted episodes resume on start-up.
      ref.read(downloadServiceProvider);
      // An action pressed while the app was closed arrives before this
      // widget exists, so it is applied once the first frame is up.
      _applyDownloadIntent();
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _localeFade.dispose();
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
          case DownloadNotificationAction.retry:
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
    if (router.state.uri.path == AppRoutes.entry) return;
    notificationIntent.value = null;
    router.push(target.path);
  }

  @override
  Widget build(BuildContext context) {
    final GoRouter router = ref.watch(routerProvider);
    final AppThemeMode themeMode = ref.watch(themeControllerProvider);
    final AccentTheme accent = ref.watch(accentThemeProvider);
    final bool amoled = ref.watch(amoledModeProvider);
    final AppSettings settings = ref.watch(appSettingsProvider);
    final bool offline = ref.watch(offlineProvider);

    // Verification and reset emails follow the app language.
    ref.listen<Locale>(localeControllerProvider, (
      Locale? previous,
      Locale next,
    ) {
      ref
          .read(authControllerProvider.notifier)
          .setLanguageCode(next.languageCode);
    });
    ref.listen<AsyncValue<AppUser?>>(authControllerProvider, (
      AsyncValue<AppUser?>? previous,
      AsyncValue<AppUser?> next,
    ) {
      final AppUser? user = next.asData?.value;
      if (user == null || user.isGuest) {
        if (_syncedUserId != null) {
          _syncedUserId = null;
          _syncedMode = null;
          _verifiedSynced = false;
          unawaited(ref.read(syncServiceProvider).detach());
          unawaited(SyncScheduler.apply(SyncMode.off));
        }
        return;
      }
      final SyncMode mode = SyncModeX.fromName(
        ref.read(sharedPreferencesProvider).getString(SyncModeX.preferenceKey),
      );
      if (_syncedUserId == user.id && _syncedMode == mode) {
        // The account data only becomes readable after the address is
        // verified, so a fresh sign-in on a new device pulls the library at
        // that moment instead of waiting for the next start.
        if (user.emailVerified && !_verifiedSynced) {
          _verifiedSynced = true;
          unawaited(
            ref
                .read(syncServiceProvider)
                .attach(user.id, enabled: true, mode: mode, verified: true),
          );
        }
        return;
      }
      _syncedUserId = user.id;
      _syncedMode = mode;
      _verifiedSynced = user.emailVerified;
      unawaited(
        ref
            .read(syncServiceProvider)
            .attach(
              user.id,
              enabled: true,
              mode: mode,
              verified: user.emailVerified,
            ),
      );
      unawaited(SyncScheduler.apply(mode));
    });

    // A language switch is a soft sequence on the live tree: fade out, apply
    // the locale and its direction, fade in. State, scroll offsets and the
    // navigation stack are untouched, and a second tap restarts it.
    ref.listen<Locale>(localeControllerProvider, (
      Locale? previous,
      Locale next,
    ) {
      unawaited(
        _localeFade.switchTo(
          next,
          reduceMotion:
              MediaQuery.maybeDisableAnimationsOf(context) ?? false,
        ),
      );
    });

    // The launcher icon may not change during the first-run, sign-in or
    // registration flows, where a task switch may be in progress.
    final String path = router.routerDelegate.currentConfiguration.uri.path;
    launcherIcons.blocked(
      path == AppRoutes.entry ||
          path.startsWith(AppRoutes.setup) ||
          path.startsWith(AppRoutes.signIn) ||
          path.startsWith(AppRoutes.register),
    );

    // The device holds one account at a time. When the scope changes, every
    // preference-backed state is rebuilt from the new, empty scope; the
    // providers that read a box already watch the scope themselves.
    ref.listen<SessionScope>(sessionScopeProvider, (
      SessionScope? previous,
      SessionScope next,
    ) {
      if (previous?.id == next.id) return;
      // Learned cover signals belong to the previous session only.
      CoverPlaceholderDetector.instance.reset();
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

    // Changing the content-type choice enables or disables a catalogue
    // immediately: the repository is rebuilt and every visible list refills.
    ref.listen<ContentPreferences>(contentPreferencesProvider, (
      ContentPreferences? previous,
      ContentPreferences next,
    ) {
      if (previous?.kinds == next.kinds) return;
      ref.invalidate(animeRepositoryProvider);
      ref.invalidate(latestFeedProvider);
      ref.invalidate(featuredBatchesProvider);
      ref.invalidate(featuredFeedProvider);
      ref.invalidate(searchFeedProvider);
      ref.invalidate(libraryEntriesProvider);
      ref.invalidate(continueWatchingProvider);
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

    // The bottom messages are drawn by `AppToast` in the root overlay, above
    // every page and every popup.
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
        onGenerateTitle: (BuildContext context) =>
            AppLocalizations.of(context).appName,
        theme: AppTheme.lightFor(accent),
        darkTheme: amoled ? AppTheme.blackFor(accent) : AppTheme.darkFor(accent),
        themeMode: themeMode.themeMode,
        // The appearance changes at once; `ThemeReveal` carries the new one
        // over the old canvas with a circle instead of a crossfade.
        themeAnimationDuration: Duration.zero,
        locale: _localeFade.applied,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        routerConfig: router,
        scrollBehavior: const AppScrollBehavior(),
        builder: (BuildContext context, Widget? child) => AppFocusLifecycle(
          child: SystemUiFrame(
            child: Column(
              children: <Widget>[
                if (offline) const AppOfflineStrip(),
                Expanded(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: offline,
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        textScaler: TextScaler.linear(
                          settings.textScale.factor,
                        ),
                      ),
                      child: OrientationGuard(
                        router: router,
                        child: AppUpdateGate(
                          // The language switch fades the live page tree only:
                          // the dock, the system bars and the app background
                          // stay still, and the navigator keeps every entry.
                          child: ThemeReveal(
                            child: _LauncherIconSync(
                              child: FadeTransition(
                                opacity: _localeFade.animation,
                                child: child ?? const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
    );
  }
}

/// Records the launcher variant the effective theme asks for.
///
/// It never applies it: the alias is flipped only when the app goes to the
/// background, because changing it under a running app makes some launchers
/// close the app.
class _LauncherIconSync extends StatefulWidget {
  const _LauncherIconSync({required this.child});

  final Widget child;

  @override
  State<_LauncherIconSync> createState() => _LauncherIconSyncState();
}

class _LauncherIconSyncState extends State<_LauncherIconSync> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _LauncherIconSync oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    launcherIcons.request(
      dark: Theme.of(context).brightness == Brightness.dark,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
