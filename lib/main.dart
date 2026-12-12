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

/// True once `Firebase.initializeApp` has answered. Crashlytics must not be
/// touched before that: in a release build the call throws, and an exception
/// raised inside the error handler itself takes the whole process down — which
/// is exactly how a single early failure became «the app closes on the first
/// launch».
bool _crashlyticsReady = false;

Future<void> main() async {
  final Stopwatch launchClock = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  // The hidden log starts before any handler is installed, so a crash during
  // start-up still reaches it. It runs in release too, and is bounded: a slow
  // disk must never hold the first frame.
  await _safe(
    'start',
    DiagnosticsLog.instance.initialize,
    timeout: const Duration(seconds: 2),
  );
  DiagnosticsLog.instance.event('start', 'main');

  // A failing frame shows the calm placeholder instead of the red screen.
  ErrorWidget.builder = (FlutterErrorDetails details) =>
      const AppErrorFallback();

  FlutterError.onError = (FlutterErrorDetails details) {
    DiagnosticsLog.instance.error('crash', details.exception, details.stack);
    _reportFatal(details.exception, details.stack, details);
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    DiagnosticsLog.instance.error('crash', error, stack);
    _reportFatal(error, stack);
    return true;
  };
  // Covers are small; a bounded image cache keeps a long scroll from holding
  // whole posters in memory until the process is killed.
  PaintingBinding.instance.imageCache
    ..maximumSize = 400
    ..maximumSizeBytes = 80 << 20;

  // The one value the very first frame cannot be built without.
  final SharedPreferences preferences;
  try {
    preferences = await SharedPreferences.getInstance();
  } on Object catch (error, stack) {
    DiagnosticsLog.instance.error('start', error, stack);
    runApp(const _StartupFailureApp());
    return;
  }

  // A copy signed with another key stops here: no account, no sync, no
  // content, no update check and no background work starts behind it.
  final bool trusted =
      await _safe<bool>(
        'signing',
        OfficialSignature.isTrusted,
        orElse: true,
      ) ??
      true;
  if (!trusted) {
    runApp(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
        child: const UnofficialCopyApp(),
      ),
    );
    return;
  }

  // Firebase brings Crashlytics and the account. A build whose configuration
  // is missing or refused keeps running without it instead of closing, and a
  // start that stalls stops waiting after [firebaseTimeout].
  final DiagnosticsSpan firebaseSpan = DiagnosticsLog.instance.startSpan(
    'start',
    'firebase',
  );
  _crashlyticsReady = await _safe(
    'firebase',
    () async {
      await Firebase.initializeApp();
      return true;
    },
    timeout: const Duration(seconds: 6),
  ) ?? false;
  firebaseSpan.stop();
  // A sign-out that could not finish its cache wipe retries here, before any
  // screen can read a document of the previous account.
  await _safe('firestore', clearPendingFirestoreWipe, timeout: _quick);
  await _safe(
    'system',
    () => SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
      DeviceOrientation.portraitUp,
    ]),
    timeout: _quick,
  );
  await _safe(
    'system',
    () => SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge),
    timeout: _quick,
  );
  // The player is reachable straight from a notification, so its native
  // library is loaded before the first frame; it is cheap and local.
  await _safe(
    'player',
    () async {
      MediaKit.ensureInitialized();
    },
    timeout: _quick,
  );
  // Hive only needs its folder, not its boxes: this is the synchronous part.
  await _safe('storage', Hive.initFlutter, timeout: _quick);
  // The library read is not needed by the first frame: the feed is. A slow or
  // broken box must not stop the app from opening.
  await _safe(
    'storage',
    openLibraryStorage,
    timeout: const Duration(seconds: 3),
  );
  // The gate answers before any provider is read.
  await _safe(
    'privacy',
    () async {
      IncognitoGate.setActive(
        preferences.getBool(StorageKeys.incognito) ?? false,
      );
    },
    timeout: _quick,
  );

  DiagnosticsLog.instance.event(
    'start',
    'first frame ${launchClock.elapsedMilliseconds}ms',
  );
  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
      child: const AnilordApp(),
    ),
  );

  // Nothing below is needed for the first frame: the remaining storage, the
  // refresh rate, the native splash colour and the notifications all wait for
  // it, so a cold start paints as early as the splash allows.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_afterFirstFrame(preferences));
  });
}

/// How long a small start-up step may take before the app moves on.
const Duration _quick = Duration(seconds: 2);

/// Runs [step] and returns its value, or null after logging the failure: no
/// start-up step may stop the app.
Future<T?> _safe<T>(
  String scope,
  Future<T> Function() step, {
  T? orElse,
  Duration? timeout,
}) async {
  final DiagnosticsSpan span = DiagnosticsLog.instance.startSpan(
    scope,
    'step',
  );
  try {
    return await (timeout == null ? step() : step().timeout(timeout));
  } on Object catch (error, stack) {
    DiagnosticsLog.instance.error(scope, error, stack);
    return orElse;
  } finally {
    span.stop();
  }
}

/// Sends a fatal error to Crashlytics only when it exists, and never lets the
/// reporting itself raise.
void _reportFatal(
  Object error, [
  StackTrace? stack,
  FlutterErrorDetails? details,
]) {
  if (!kReleaseMode || !_crashlyticsReady) return;
  try {
    final Future<void> sent = details != null
        ? FirebaseCrashlytics.instance.recordFlutterFatalError(details)
        : stack != null
        ? FirebaseCrashlytics.instance.recordError(error, stack, fatal: true)
        : Future<void>.value();
    unawaited(sent.catchError((Object _) {}));
  } on Object {
    // The hidden log already holds the failure.
  }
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
///
/// Each step is independent: one failure never stops the next.
Future<void> _afterFirstFrame(SharedPreferences preferences) async {
  await _safe('system', _enableHighRefreshRate, timeout: _quick);
  // The notification channels and the launch payload are only needed once the
  // app is on screen; a tap is not lost, the splash reads the payload itself.
  await _safe(
    'notify',
    () async {
      final AppLocalizations l10n = _localizationsOf(preferences);
      await NotificationService.instance
          .initialize(
            episodesChannelName: l10n.notificationNewEpisodesChannel,
            libraryChannelName: l10n.notificationLibraryChannel,
            downloadsChannelName: l10n.downloadNotificationChannel,
            updatesChannelName: l10n.notificationUpdatesChannel,
          )
          .timeout(const Duration(seconds: 5));
      await NotificationService.instance.consumeLaunch();
    },
    timeout: const Duration(seconds: 6),
  );
  // The native splash follows the same appearance on the next launch.
  await _safe(
    'system',
    () => syncNativeNightMode(
      AppThemeModeX.fromName(
        preferences.getString(StorageKeys.themeMode),
      ).name,
    ),
    timeout: _quick,
  );
  // Boxes no first frame reads: downloads, artwork, statistics and the
  // notification centre. Each one is bounded, so a locked box cannot stall the
  // steps behind it.
  await _safe('storage', openDownloadStorage, timeout: _quick);
  await _safe('storage', openCoverArtStorage, timeout: _quick);
  await _safe('storage', openWatchStatsStorage, timeout: _quick);
  await _safe('notify', NotificationStore.open, timeout: _quick);
  await _backfillWatchStats();
  await _startNotifications(preferences);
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
    // permission was never requested on a fresh install. This runs after the
    // first frame, never during start-up.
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
    // The newest episodes reach the shade as the app opens, but never in the
    // first seconds and never when a check already ran a short while ago. A
    // second full read of every catalogue at launch competed with the newest
    // feed for the network and the main thread, and the feed's skeleton stood
    // still while both were parsing.
    final DateTime? lastCheck = DateTime.tryParse(
      preferences.getString(StorageKeys.notificationLastCheck) ?? '',
    );
    final bool checkDue =
        lastCheck == null ||
        DateTime.now().difference(lastCheck) >=
            const Duration(minutes: 10);
    if (checkDue) {
      unawaited(
        Future<void>.delayed(
          const Duration(seconds: 12),
          () => NotificationRunner.checkNow(preferences),
        ),
      );
    }
  } on Object catch (error, stack) {
    // Notifications are an extra; the app itself always starts.
    DiagnosticsLog.instance.error('notify', error, stack);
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

/// The last-resort frame when even the preferences cannot be read: the app's
/// own surface and one short line, never the red screen.
class _StartupFailureApp extends StatelessWidget {
  const _StartupFailureApp();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(body: AppErrorFallback()),
    );
  }
}
