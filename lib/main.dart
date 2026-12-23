import 'dart:async';
import 'dart:ui';

import 'package:anilord/app.dart';
import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/startup/startup_guard.dart';
import 'package:anilord/core/system/night_mode.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/app_error_fallback.dart';
import 'package:anilord/features/downloads/data/download_background.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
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

  WidgetsFlutterBinding.ensureInitialized();
  final StartupGuard startup = StartupGuard();

  // The diagnostics log is the first thing that opens, so every later startup
  // phase is traced even when one of those phases fails.
  await startup.step('diagnostics', DiagnosticsLog.instance.initialize);

  SharedPreferences? preferences = await startup.step(
    'preferences',
    SharedPreferences.getInstance,
  );
  if (preferences == null) {
    // A broken preference store must not exit the app on launch: continue
    // with an empty in-memory store so the first screen still paints.
    try {
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues(<String, Object>{});
      preferences = await SharedPreferences.getInstance();
    } on Object {
      preferences = null;
    }
  }

  await startup.step('nativeNightMode', () async {
    if (preferences == null) return;
    await syncNativeNightMode(
      AppThemeModeX.fromName(preferences.getString(StorageKeys.themeMode)).name,
    );
  });
  startup.stepSync('systemChrome', () {
    unawaited(
      SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
        DeviceOrientation.portraitUp,
      ]),
    );
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  });

  await startup.step(
    'firebase',
    Firebase.initializeApp,
    timeout: const Duration(seconds: 6),
  );
  _crashlyticsReady = true;

  await startup.step(
    'hive',
    Hive.initFlutter,
    timeout: const Duration(seconds: 3),
  );
  // Three independent boxes: opening them one after another made the first
  // frame wait for each disk round trip in turn.
  await startup.step(
    'storage',
    () => Future.wait<void>(<Future<void>>[
      openDownloadStorage(),
      openLibraryStorage(),
      openWatchStatsStorage(),
    ]),
  );

  if (preferences == null) {
    // No preference store at all: paint the fallback rather than crashing.
    runApp(const AppErrorFallback());
    return;
  }
  final SharedPreferences ready = preferences;
  final ProviderContainer container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(ready)],
  );
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const AnilordApp(),
    ),
  );
  unawaited(_startHeadlessDownloads(container));

  // Nothing below is needed for the first frame. Every step is guarded, so a
  // missing notification plugin, media engine or cache never breaks the app.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    startup.firstFrame();
    unawaited(_afterFirstFrame(ready, startup));
  });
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

/// Deferred start-up work, run once the first frame is on screen.
Future<void> _afterFirstFrame(
  SharedPreferences preferences,
  StartupGuard startup,
) async {
  // The pending Firestore wipe runs inside AuthController.build before any
  // Firestore read, so it is not started here in parallel.
  startup.stepSync('mediaKit', MediaKit.ensureInitialized);
  await startup.step('splashMark', _warmBottomLayer);
  await startup.step('notificationStore', NotificationStore.open);
  await startup.step('watchStatsBackfill', _backfillWatchStats);
  await startup.step('notifications', () => _startNotifications(preferences));
}

/// Decodes the splash mark before the first frame, so the hand-off from the
/// native splash never shows an empty frame.
Future<void> _warmBottomLayer() async {
  // The source is 1024 px for a 158 px mark: decode only what is drawn.
  const ImageProvider<Object> mark = ResizeImage(
    AssetImage('assets/branding/splash_mark.png'),
    width: 480,
    allowUpscaling: false,
  );
  final ImageStream stream = mark.resolve(ImageConfiguration.empty);
  final Completer<void> ready = Completer<void>();
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (ImageInfo info, bool synchronous) {
      if (!ready.isCompleted) ready.complete();
      stream.removeListener(listener);
    },
    onError: (Object error, StackTrace? stack) {
      if (!ready.isCompleted) ready.complete();
      stream.removeListener(listener);
    },
  );
  stream.addListener(listener);
  await ready.future.timeout(const Duration(seconds: 2), onTimeout: () {});
}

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
    DiagnosticsLog.instance.error('notify', error);
  }

  try {
    final NotificationPreferences alerts = NotificationPreferences.load(
      preferences,
    );
    await NotificationScheduler.initialize();
    await NotificationScheduler.sync(alerts);
    // Both alerts are on by default, so no switch ever asked for the Android
    // 13+ permission. Ask once here; the system shows its dialog only once.
    if (alerts.anyEnabled &&
        !await NotificationService.instance.areEnabled()) {
      await NotificationService.instance.requestPermission();
    }
    await NotificationRunner.flushIfDue(preferences);
  } on Object catch (error) {
    DiagnosticsLog.instance.error('notify', error);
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
    DiagnosticsLog.instance.error('notify', error);
  }

  // The newest episodes reach the shade as the app opens; waiting for the
  // periodic check would leave a fresh launch silent.
  unawaited(NotificationRunner.checkNow(preferences));
  try {
    await NotificationService.instance.consumeLaunch();
  } on Object catch (error) {
    DiagnosticsLog.instance.error('notify', error);
  }
}

/// The last-resort frame: nothing readable, just the app's own surface.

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
