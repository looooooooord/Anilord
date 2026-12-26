import 'dart:async';
import 'dart:ui' as ui;

import 'package:anilord/app.dart';
import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/removed_source_migration.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/sources/support/cover_placeholder.dart';
import 'package:anilord/core/startup/app_bootstrap.dart';
import 'package:anilord/core/startup/entry_startup.dart';
import 'package:anilord/core/startup/startup_guard.dart';
import 'package:anilord/core/startup/startup_providers.dart';
import 'package:anilord/core/system/night_mode.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/core/utils/app_log.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/app_error_fallback.dart';
import 'package:anilord/features/downloads/data/download_background.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/entry/data/entry_logo_loader.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/notifications/data/library_alert_index.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';
import 'package:anilord/features/notifications/data/notification_store.dart';
import 'package:anilord/features/notifications/data/notification_worker.dart';
import 'package:anilord/features/notifications/domain/notification_preferences.dart';
import 'package:anilord/features/watch_stats/data/hive_watch_stats_repository.dart';
import 'package:anilord/features/watch_stats/data/watch_stats_providers.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

bool _crashlyticsReady = false;

Future<void> main() async {
  // A failing frame shows the calm placeholder instead of the red screen.
  ErrorWidget.builder = (FlutterErrorDetails details) =>
      const AppErrorFallback();

  if (kReleaseMode) {
    FlutterError.onError = (FlutterErrorDetails details) {
      if (_crashlyticsReady) {
        FirebaseCrashlytics.instance.recordFlutterFatalError(details);
      }
      FlutterError.presentError(details);
    };
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      if (_crashlyticsReady) {
        FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      }
      return true;
    };
  } else {
    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
    };
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      return true;
    };
  }

  final WidgetsBinding binding = WidgetsFlutterBinding.ensureInitialized();
  binding.deferFirstFrame();
  final FirstFrameDeferral deferral = FirstFrameDeferral(
    allowFrame: binding.allowFirstFrame,
  );
  // Unconditional release: even if everything below throws or hangs, the
  // first frame is allowed within 1.5 s (the local reads above are bounded to
  // 0.9 s, so normally the release happens right after runApp).
  deferral.hold(const Duration(milliseconds: 1500));
  final StartupGuard startup = StartupGuard();
  final AppBootstrap bootstrap = AppBootstrap(
    guard: startup,
    loadPreferences: _loadPreferences,
    openMinimumStorage: _openMinimumStorage,
    preferencesTimeout: const Duration(milliseconds: 700),
    storageTimeout: const Duration(milliseconds: 900),
  );
  // Only local state needed for the first frame: saved preferences, the two
  // small boxes the first screen reads and the decoded logo. Everything else
  // starts after the first frame, staggered. Any failure still paints a frame.
  SharedPreferences? preferences;
  ui.Image? logo;
  try {
    final Future<ui.Image?> logoFuture = loadEntryLogo();
    final StartupResult result = await bootstrap.prepareFirstFrame();
    preferences = result.preferences;
    logo = await logoFuture;
  } on Object catch (error, stack) {
    logError('startup', error, stack);
  }
  if (preferences == null) {
    // No preference store at all: paint the fallback rather than crashing.
    // runApp is called before the first frame is released, so the warm-up
    // frame already contains the widget tree.
    runApp(const AppErrorFallback());
    deferral.ready();
    return;
  }
  final SharedPreferences readyPreferences = preferences;

  // The saved theme, accent and language are read synchronously by the
  // controllers from this store, so the very first MaterialApp already uses
  // them. Firebase and auth restore start after the first frame.
  // Firebase starts after the entry glide has finished, even if the session
  // provider is read at the moment the stage leaves the splash state. The
  // pending Firestore wipe still runs before any Firestore access.
  final Completer<void> animationGate = Completer<void>();
  // Independent bound on the backend gate, so auth can never wait forever on
  // a missing post-frame callback.
  Timer(const Duration(milliseconds: 2500), () {
    if (!animationGate.isCompleted) animationGate.complete();
  });
  final BackendBootstrap backend = BackendBootstrap(() async {
    await animationGate.future;
    await _initializeBackend(startup);
  });
  final ProviderContainer container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(readyPreferences),
      backendBootstrapperProvider.overrideWithValue(backend),
      entryLogoImageProvider.overrideWithValue(logo),
    ],
  );
  // runApp queued the root attach before the first warm-up frame; release the
  // first frame now so that frame already contains the widget tree. Release in
  // a finally block so a throwing runApp still allows the fallback frame.
  bool started = false;
  try {
    runApp(
      UncontrolledProviderScope(
        container: container,
        child: const AnilordApp(),
      ),
    );
    started = true;
  } on Object catch (error, stack) {
    logError('startup', error, stack);
  } finally {
    deferral.ready();
  }
  if (!started) {
    runApp(const AppErrorFallback());
    return;
  }

  // Nothing below is needed for the first frame. Every step is deferred with a
  // small stagger and guarded, so it never competes with the entry stage.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    Timer(const Duration(milliseconds: 700), () {
      if (!animationGate.isCompleted) animationGate.complete();
    });
    CoverPlaceholderDetector.instance.bind(readyPreferences);
    unawaited(_configureSystemChrome());
    unawaited(
      runRemovedSourceCleanup(
        preferences: readyPreferences,
        purgeCache: (String sourceId) =>
            container.read(animeRepositoryProvider).purgeSourceCache(sourceId),
      ),
    );
    unawaited(_afterFirstFrame(readyPreferences, startup, container));
  });
}

Future<SharedPreferences?> _loadPreferences() async {
  try {
    return await SharedPreferences.getInstance();
  } on Object {
    // A broken preference store must not exit the app on launch: continue
    // with an empty in-memory store so the first screen still paints.
    try {
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues(<String, Object>{});
      return await SharedPreferences.getInstance();
    } on Object {
      return null;
    }
  }
}

/// Only Hive and the two boxes the first screen reads: library entries and
/// watch progress. The downloads, lists and watch-stats boxes open later or on
/// demand.
Future<void> _openMinimumStorage() async {
  await Hive.initFlutter();
  await openMinimumLibraryStorage();
}

Future<void> _configureSystemChrome() async {
  await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
    DeviceOrientation.portraitUp,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
}

Future<void> _initializeBackend(StartupGuard startup) async {
  final Object? firebase = await startup.step<Object?>('firebase', () async {
    await Firebase.initializeApp();
    return true;
  }, timeout: const Duration(seconds: 6));
  _crashlyticsReady = firebase != null;
}

/// Warms the downloader when the foreground service started this process
/// without an activity, and registers the wake callback for a service restart.
Future<void> _startHeadlessDownloads(ProviderContainer container) async {
  try {
    final DownloadBackground background = DownloadBackground();
    background.bindWake(() async {
      await container.read(downloadServiceProvider.future);
    });
    final bool wake = await background.consumeWake();
    if (wake) {
      await container.read(downloadServiceProvider.future);
    }
  } on Object {
    // A missing service (tests, another platform) is harmless.
  }
}

/// Deferred start-up work, run once the first frame is on screen. Delays are
/// cumulative: each step starts only after the previous delay has passed, and
/// no step waits for another.
Future<void> _afterFirstFrame(
  SharedPreferences preferences,
  StartupGuard startup,
  ProviderContainer container,
) async {
  // The pending Firestore wipe runs inside AuthController.build before any
  // Firestore read, so it is not started here in parallel. Each step is
  // delayed past the entry glide so no heavy work competes with animation.
  await runDeferredSteps(startup, <DeferredStep>[
    DeferredStep(
      name: 'nativeNightMode',
      delay: const Duration(milliseconds: 700),
      run: () async => syncNativeNightMode(
        AppThemeModeX.fromName(preferences.getString(StorageKeys.themeMode))
            .name,
      ),
      timeout: const Duration(milliseconds: 1200),
    ),
    const DeferredStep(
      name: 'mediaKit',
      delay: Duration(milliseconds: 100),
      run: _initMediaKit,
    ),
    const DeferredStep(
      name: 'downloadStorage',
      delay: Duration(milliseconds: 100),
      run: openDownloadStorage,
    ),
    const DeferredStep(
      name: 'libraryListsStorage',
      delay: Duration(milliseconds: 100),
      run: openLibraryListsStorage,
    ),
    const DeferredStep(
      name: 'watchStatsStorage',
      delay: Duration(milliseconds: 100),
      run: openWatchStatsStorage,
    ),
    const DeferredStep(
      name: 'notificationStore',
      delay: Duration(milliseconds: 150),
      run: NotificationStore.open,
    ),
    const DeferredStep(
      name: 'watchStatsBackfill',
      delay: Duration(milliseconds: 150),
      run: _backfillWatchStats,
    ),
    DeferredStep(
      name: 'notifications',
      delay: const Duration(milliseconds: 200),
      run: () => _startNotifications(preferences),
    ),
    DeferredStep(
      name: 'headlessDownloads',
      delay: const Duration(milliseconds: 150),
      run: () => _startHeadlessDownloads(container),
    ),
  ]);
}

Future<void> _initMediaKit() async => MediaKit.ensureInitialized();

/// Prepares the channels in the app language, keeps the periodic check in
/// step with the switches, and delivers anything the quiet hours held back.
Future<void> _startNotifications(SharedPreferences preferences) async {
  final String? language = preferences.getString(StorageKeys.locale);
  final AppLocalizations l10n = lookupAppLocalizations(
    language == 'en' ? const Locale('en') : const Locale('ar'),
  );

  // Each step is guarded on its own: a missing plugin, channel or icon must
  // never stop scheduling, the permission request or the tap handler.
  try {
    await NotificationService.instance.initialize(
      episodesChannelName: l10n.notificationNewEpisodesChannel,
      libraryChannelName: l10n.notificationLibraryChannel,
      downloadsChannelName: l10n.downloadNotificationChannel,
      updatesChannelName: l10n.updateNotificationChannel,
    );
  } on Object catch (error) {
    logError('notify', error);
  }

  try {
    final NotificationPreferences alerts = NotificationPreferences.load(
      preferences,
    );
    await NotificationScheduler.initialize();
    await NotificationScheduler.sync(alerts);
    // The permission is asked in the first run's notifications page and in
    // Settings, never on its own when the app opens.
    await NotificationRunner.flushIfDue(preferences);
  } on Object catch (error) {
    logError('notify', error);
  }

  // The library index is written by the app once its entries load, which
  // happens after this point; read the box directly so the first check
  // already knows which titles are in «مكتبتي».
  try {
    if (Hive.isBoxOpen('library_entries')) {
      final Box<dynamic> libraryBox = Hive.box<dynamic>('library_entries');
      final List<LibraryEntry> entries = <LibraryEntry>[
        for (final Object? value in libraryBox.values)
          if (value is Map)
            LibraryEntry.fromJson(
              value.map<String, Object?>(
                (Object? key, Object? value) =>
                    MapEntry<String, Object?>(key.toString(), value),
              ),
            ),
      ];
      await updateLibraryAlertIndex(preferences, entries);
    }
  } on Object catch (error) {
    // The index is refreshed again when the library loads.
    logError('notify', error);
  }

  // The newest episodes reach the shade as the app opens; waiting for the
  // periodic check would leave a fresh launch silent.
  unawaited(NotificationRunner.checkNow(preferences));
  try {
    await NotificationService.instance.consumeLaunch();
  } on Object catch (error) {
    logError('notify', error);
  }
}

/// One-time migration of existing watch progress into the new statistics.
Future<void> _backfillWatchStats() async {
  try {
    if (!Hive.isBoxOpen('watch_progress') || !Hive.isBoxOpen('watch_stats')) {
      return;
    }
    final Box<dynamic> progressBox = Hive.box<dynamic>('watch_progress');
    final List<Map<String, Object?>> entries = <Map<String, Object?>>[];
    for (final Object? value in progressBox.values) {
      if (value is! Map) continue;
      final WatchProgress progress = WatchProgress.fromJson(
        value.map<String, Object?>(
          (Object? key, Object? value) =>
              MapEntry<String, Object?>(key.toString(), value),
        ),
      );
      entries.add(<String, Object?>{
        'episodeKey': progress.episodeRef.opaque,
        'isWatched': progress.isWatched,
        'fraction': progress.fraction,
        'seconds': progress.isWatched
            ? (progress.durationMs ~/ 1000)
            : (progress.positionMs ~/ 1000),
        'updatedAt': progress.updatedAt.toIso8601String(),
        'animeRef': progress.animeRef.toJson(),
        'title': progress.animeTitle,
        'coverUrl': progress.coverUrl,
      });
    }
    final HiveWatchStatsRepository repository = HiveWatchStatsRepository(
      Hive.box<dynamic>('watch_stats'),
    );
    await repository.backfillFromProgress(entries);
    repository.dispose();
  } on Object {
    // Backfill is best-effort; stats start empty otherwise.
  }
}
