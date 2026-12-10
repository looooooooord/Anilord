import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/app.dart';
import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/session/firestore_cache.dart';
import 'package:anilord/core/signing/official_signature.dart';
import 'package:anilord/core/signing/unofficial_copy_screen.dart';
import 'package:anilord/core/system/night_mode.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/app_error_fallback.dart';
import 'package:anilord/core/images/cover_art.dart';
import 'package:anilord/features/privacy/domain/incognito.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/watch_stats/data/hive_watch_stats_repository.dart';
import 'package:anilord/features/watch_stats/data/watch_stats_providers.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/notifications/data/library_alert_index.dart';
import 'package:anilord/features/notifications/data/notification_store.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';
import 'package:anilord/features/notifications/data/notification_worker.dart';
import 'package:anilord/features/notifications/domain/notification_preferences.dart';

Future<void> main() async {
  // A failing frame shows the calm placeholder instead of the red screen.
  ErrorWidget.builder = (FlutterErrorDetails details) =>
      const AppErrorFallback();

  if (kReleaseMode) {
    FlutterError.onError = (FlutterErrorDetails details) {
      FirebaseCrashlytics.instance.recordFlutterFatalError(details);
      FlutterError.presentError(details);
    };
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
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
  // Covers are small; a bounded image cache keeps a long scroll from holding
  // whole posters in memory until the process is killed.
  PaintingBinding.instance.imageCache
    ..maximumSize = 400
    ..maximumSizeBytes = 80 << 20;
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  // A copy signed with another key stops here: no account, no sync, no
  // content, no update check and no background work starts behind it.
  if (!await OfficialSignature.isTrusted()) {
    runApp(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
        child: const UnofficialCopyApp(),
      ),
    );
    return;
  }

  await Firebase.initializeApp();
  // A sign-out that could not finish its cache wipe retries here, before any
  // screen can read a document of the previous account.
  await clearPendingFirestoreWipe();
  // The diagnostics log runs in release too; it only holds internal ids.
  await DiagnosticsLog.instance.initialize();
  await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
    DeviceOrientation.portraitUp,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // Ask Android for the panel's highest refresh rate so 90/120Hz phones
  // animate smoothly. A device that cannot answer keeps its default mode.
  await _enableHighRefreshRate();
  MediaKit.ensureInitialized();

  // The native splash follows the same appearance on the next launch.
  await syncNativeNightMode(
    AppThemeModeX.fromName(preferences.getString(StorageKeys.themeMode)).name,
  );
  await Hive.initFlutter();
  await _warmBottomLayer();
  await openDownloadStorage();
  await openCoverArtStorage();
  // The gate answers before any provider is read.
  IncognitoGate.setActive(
    preferences.getBool(StorageKeys.incognito) ?? false,
  );
  await openLibraryStorage();
  await openWatchStatsStorage();
  try {
    await NotificationStore.open();
  } on Object {
    // The centre stays empty when storage cannot open.
  }

  // The channels and the launch payload are ready before the first frame, so
  // a tap on a notification that started the app is not lost while the splash
  // decides where to go.
  try {
    final AppLocalizations l10n = _localizationsOf(preferences);
    await NotificationService.instance.initialize(
      episodesChannelName: l10n.notificationNewEpisodesChannel,
      libraryChannelName: l10n.notificationLibraryChannel,
      downloadsChannelName: l10n.downloadNotificationChannel,
      updatesChannelName: l10n.notificationUpdatesChannel,
    );
    await NotificationService.instance.consumeLaunch();
  } on Object catch (error, stack) {
    DiagnosticsLog.instance.error('notify', error, stack);
  }

  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
      child: const AnilordApp(),
    ),
  );

  // Nothing below is needed for the first frame: the statistics backfill, the
  // notification channels and the first episode check all wait for it, so a
  // cold start paints as early as the splash allows.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_afterFirstFrame(preferences));
  });
}

/// Raises the display to its fastest supported mode, harmlessly.
///
/// The call is Android-only and may refuse on a panel that reports no
/// alternative mode; either way the app keeps its current frame rate.
Future<void> _enableHighRefreshRate() async {
  if (!Platform.isAndroid) return;
  try {
    await FlutterDisplayMode.setHighRefreshRate();
  } on Object {
    // Unsupported by this device or display: nothing to change.
  }
}

/// Deferred start-up work, run once the first frame is on screen.
Future<void> _afterFirstFrame(SharedPreferences preferences) async {
  await _backfillWatchStats();
  await _startNotifications(preferences);
}

/// Decodes the splash mark before the first frame, so the hand-off from the
/// native splash never shows an empty frame.
Future<void> _warmBottomLayer() async {
  final ImageProvider<Object> mark = const AssetImage(
    'assets/branding/splash_mark.png',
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

AppLocalizations _localizationsOf(SharedPreferences preferences) {
  final String? language = preferences.getString(StorageKeys.locale);
  return lookupAppLocalizations(
    language == 'en' ? const Locale('en') : const Locale('ar'),
  );
}

/// Asks for the Android 13+ permission once when alerts are on, keeps the
/// periodic check in step with the switches, and delivers anything the quiet
/// hours held back.
Future<void> _startNotifications(SharedPreferences preferences) async {
  final NotificationPreferences settings = NotificationPreferences.load(
    preferences,
  );

  try {
    // The alerts default to on, so waiting for a toggle meant the runtime
    // permission was never requested on a fresh install.
    if (settings.anyEnabled &&
        !(preferences.getBool(StorageKeys.notificationPermissionAsked) ??
            false)) {
      await preferences.setBool(
        StorageKeys.notificationPermissionAsked,
        true,
      );
      await NotificationService.instance.requestPermission();
    }
    await NotificationScheduler.initialize();
    await NotificationScheduler.sync(settings);
    await NotificationRunner.flushIfDue(preferences);
    // The library index is written by the app once its entries load, which
    // happens after this point; read the box directly so the first check
    // already knows which titles are in «أُشاهده» / «سأشاهده قريباً».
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
    } on Object {
      // The index is refreshed again when the library loads.
    }
    // The newest episodes reach the shade as the app opens; waiting for the
    // periodic check would leave a fresh launch silent.
    unawaited(NotificationRunner.checkNow(preferences));
  } on Object catch (error, stack) {
    // Notifications are an extra; the app itself always starts.
    DiagnosticsLog.instance.error('notify', error, stack);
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
