import 'dart:convert';
import 'dart:ui';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/config/source_config.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/features/notifications/data/notification_ids.dart';
import 'package:anilord/features/notifications/data/notification_inbox.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';
import 'package:anilord/features/notifications/domain/alert_rules.dart';
import 'package:anilord/features/notifications/domain/app_notification.dart';
import 'package:anilord/features/notifications/domain/notification_preferences.dart';
import 'package:anilord/features/sync/data/sync_scheduler.dart';
import 'package:anilord/features/sync/domain/sync_mode.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

const String _checkTask = 'anilord_episode_check';
const String _flushTask = 'anilord_episode_flush';

/// The entry point workmanager calls in its own isolate.
@pragma('vm:entry-point')
void notificationCallbackDispatcher() {
  Workmanager().executeTask((String task, Map<String, dynamic>? data) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      DartPluginRegistrant.ensureInitialized();
      if (task == SyncModeX.taskName) {
        await SyncBackgroundRunner.run();
        return true;
      }
      await NotificationRunner.run(flushOnly: task == _flushTask);
    } on Object {
      // A failed check simply runs again on the next period.
    }
    return true;
  });
}

/// Registers and cancels the periodic check as the switches change.
abstract final class NotificationScheduler {
  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized) return;
    try {
      await Workmanager().initialize(notificationCallbackDispatcher);
      _initialized = true;
    } on Object {
      // Without workmanager the app still runs; alerts resume next launch.
    }
  }

  /// The check runs every twenty minutes, on a network, with enough battery.
  static Future<void> sync(NotificationPreferences preferences) async {
    await initialize();
    if (!_initialized) return;
    try {
      if (preferences.anyEnabled) {
        await Workmanager().registerPeriodicTask(
          _checkTask,
          _checkTask,
          frequency: const Duration(minutes: 20),
          constraints: Constraints(
            networkType: NetworkType.connected,
            requiresBatteryNotLow: true,
          ),
          existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
        );
      } else {
        await Workmanager().cancelByUniqueName(_checkTask);
        await Workmanager().cancelByUniqueName(_flushTask);
      }
    } on Object {
      // The switch stays where the user put it; scheduling retries on launch.
    }
  }

  /// Wakes once the quiet window ends to deliver what was queued.
  static Future<void> scheduleFlush(Duration delay) async {
    await initialize();
    if (!_initialized) return;
    try {
      await Workmanager().registerOneOffTask(
        _flushTask,
        _flushTask,
        initialDelay: delay,
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingWorkPolicy.replace,
      );
    } on Object {
      // The queue is also flushed on the next regular check or app launch.
    }
  }
}

/// The check itself: one page of the latest feed, compared against the
/// episode handles already seen.
abstract final class NotificationRunner {
  static Future<void> run({required bool flushOnly}) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    final NotificationPreferences settings = NotificationPreferences.load(
      preferences,
    );
    if (!settings.anyEnabled) return;

    await _ensureService(preferences);

    if (flushOnly) {
      await _flushIfDue(preferences, settings);
      return;
    }

    await _flushIfDue(preferences, settings);
    await _check(preferences, settings);
  }

  /// The check that runs when the app opens, so the newest episodes are in the
  /// shade without waiting for the next periodic wake-up. It reads the same
  /// «seen» list as the periodic check, so an episode is announced once.
  static Future<void> checkNow(SharedPreferences preferences) async {
    final NotificationPreferences settings = NotificationPreferences.load(
      preferences,
    );
    if (!settings.anyEnabled) return;
    await _ensureService(preferences);
    // The app is in front here, so this is the right moment to ask for the
    // Android 13+ permission when it was never granted.
    try {
      if (!await NotificationService.instance.areEnabled()) {
        await NotificationService.instance.requestPermission();
      }
    } on Object {
      // Without the permission the cards stay off; the check still records.
    }
    await _flushIfDue(preferences, settings);
    await _check(preferences, settings);
  }

  /// Delivers anything queued by the quiet hours, if they are over.
  static Future<void> flushIfDue(SharedPreferences preferences) async {
    final NotificationPreferences settings = NotificationPreferences.load(
      preferences,
    );
    if (!settings.anyEnabled) return;
    await _ensureService(preferences);
    await _flushIfDue(preferences, settings);
  }

  static Future<void> _ensureService(SharedPreferences preferences) async {
    if (NotificationService.instance.isReady) return;
    final AppLocalizations l10n = _localizations(preferences);
    try {
      await NotificationService.instance.initialize(
        episodesChannelName: l10n.notificationNewEpisodesChannel,
        libraryChannelName: l10n.notificationLibraryChannel,
        downloadsChannelName: l10n.downloadNotificationChannel,
      );
    } on Object {
      // Notifications stay off for this run.
    }
  }

  /// The remote catalogue configuration the app last accepted, so a domain
  /// change applies to the background check too.
  static SourceConfig _sourceConfig(SharedPreferences preferences) =>
      SourceConfig.tryParse(preferences.getString(StorageKeys.sourceConfig)) ??
      SourceConfig.bundled;

  static AppLocalizations _localizations(SharedPreferences preferences) {
    final String? code = preferences.getString(StorageKeys.locale);
    return lookupAppLocalizations(
      code == 'en' ? const Locale('en') : const Locale('ar'),
    );
  }

  static Future<void> _check(
    SharedPreferences preferences,
    NotificationPreferences settings,
  ) async {
    final ContentGate gate = ContentGate(
      hidesAdult: !(preferences.getBool(StorageKeys.adultContent) ?? false),
    );
    final SourceConfig config = applyContentPreferences(
      _sourceConfig(preferences),
      ContentPreferences.fromStored(
        preferences.getString(StorageKeys.contentKinds),
      ),
    );
    final AnimeRepository repository = buildAnimeRepository(
      config: config,
      gate: () => gate,
    );
    final PagedResult<LatestEpisode> feed;
    try {
      feed = await repository.latestEpisodes();
    } on Object {
      return;
    }
    final List<LatestEpisode> items = feed.items;
    if (items.isEmpty) return;

    final bool primed =
        preferences.getBool(StorageKeys.notificationPrimed) ?? false;
    final Set<String> seen = <String>{
      ...?preferences.getStringList(StorageKeys.notificationSeenEpisodes),
    };
    final List<LatestEpisode> fresh = <LatestEpisode>[
      for (final LatestEpisode item in items)
        if (!seen.contains(item.episodeRef.opaque)) item,
    ];

    final List<String> nextSeen = <String>{
      ...seen,
      for (final LatestEpisode item in items) item.episodeRef.opaque,
    }.toList();
    // Keep the history bounded; the feed only ever shows the newest episodes.
    final List<String> trimmed = nextSeen.length > 600
        ? nextSeen.sublist(nextSeen.length - 600)
        : nextSeen;
    await preferences.setStringList(
      StorageKeys.notificationSeenEpisodes,
      trimmed,
    );

    // The very first run only records the current state.
    if (!primed) {
      await preferences.setBool(StorageKeys.notificationPrimed, true);
      return;
    }
    if (fresh.isEmpty) return;

    if (settings.isQuietAt(DateTime.now())) {
      await _queue(preferences, fresh);
      await NotificationScheduler.scheduleFlush(
        settings.quietRemaining(DateTime.now()),
      );
      return;
    }

    await _deliver(preferences, settings, fresh);
  }

  static Future<void> _queue(
    SharedPreferences preferences,
    List<LatestEpisode> items,
  ) async {
    final List<Map<String, Object?>> queued = <Map<String, Object?>>[
      ..._readQueue(preferences),
      for (final LatestEpisode item in items)
        <String, Object?>{'item': item.toJson()},
    ];
    final List<Map<String, Object?>> bounded = queued.length > 60
        ? queued.sublist(queued.length - 60)
        : queued;
    await preferences.setString(
      StorageKeys.notificationQueue,
      jsonEncode(bounded),
    );
  }

  static List<Map<String, Object?>> _readQueue(SharedPreferences preferences) {
    final String? raw = preferences.getString(StorageKeys.notificationQueue);
    if (raw == null || raw.isEmpty) return const <Map<String, Object?>>[];
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return const <Map<String, Object?>>[];
      return <Map<String, Object?>>[
        for (final Object? entry in decoded)
          if (entry is Map) entry.cast<String, Object?>(),
      ];
    } on Object {
      return const <Map<String, Object?>>[];
    }
  }

  static Future<void> _flushIfDue(
    SharedPreferences preferences,
    NotificationPreferences settings,
  ) async {
    if (preferences.getString(StorageKeys.notificationQueue) == null) return;
    if (settings.isQuietAt(DateTime.now())) return;

    final List<LatestEpisode> queued = <LatestEpisode>[
      for (final Map<String, Object?> entry in _readQueue(preferences))
        if (entry['item'] is Map)
          LatestEpisode.fromJson(
            (entry['item']! as Map).cast<String, Object?>(),
          ),
    ];
    await preferences.remove(StorageKeys.notificationQueue);
    if (queued.isEmpty) return;
    await _deliver(preferences, settings, queued);
  }

  static Future<void> _deliver(
    SharedPreferences preferences,
    NotificationPreferences settings,
    List<LatestEpisode> items,
  ) async {
    final Set<String> library = <String>{
      ...?preferences.getStringList(StorageKeys.libraryAlertIndex),
    };
    final List<LatestEpisode> libraryItems = <LatestEpisode>[];
    final List<LatestEpisode> otherItems = <LatestEpisode>[];
    for (final LatestEpisode item in items) {
      if (library.contains(item.animeRef.opaque)) {
        libraryItems.add(item);
      } else {
        otherItems.add(item);
      }
    }

    final AppLocalizations l10n = _localizations(preferences);
    final AppNumbers numbers = AppNumbers.fromPreferences(preferences);

    // Library titles first, then the rest; at most three individual cards and
    // one grouped summary for everything beyond them.
    final List<EpisodeAlert> candidates = <EpisodeAlert>[
      for (final LatestEpisode item in <LatestEpisode>[
        ...libraryItems,
        ...otherItems,
      ])
        EpisodeAlert(
          workId: item.animeRef.opaque,
          episodeId: item.episodeRef.opaque,
          title: item.animeTitle,
          episodeNumber: item.episodeNumber,
          coverUrl: item.coverUrl,
        ),
    ];
    final AlertPlan plan = planEpisodeAlerts(
      candidates: candidates,
      notifiedKeys: const <String>{},
      libraryWorkIds: library,
      newEpisodes: settings.newEpisodes,
      libraryAlerts: settings.libraryAlerts,
    );
    if (plan.isEmpty) return;

    for (final EpisodeAlert alert in plan.individual) {
      final bool inLibrary = library.contains(alert.workId);
      final String body = numbers.text(
        inLibrary
            ? '${l10n.episodeAvailableBanner(alert.episodeNumber)} • '
                  '${l10n.notificationFromLibrary}'
            : l10n.episodeAvailableBanner(alert.episodeNumber),
      );
      final String route = '/watch/${alert.episodeId}';
      await NotificationService.instance.showLibraryEpisode(
        id: notificationIdFor('episode:${alert.key}'),
        title: alert.title,
        body: body,
        coverUrl: alert.coverUrl,
        route: route,
        highPriority: inLibrary,
      );
      // The same episode reaches the in-app centre, so the bell is not empty
      // when the shade card was missed.
      await addToNotificationInbox(
        preferences,
        AppNotification(
          id: 'episode:${alert.key}',
          kind: AppNotificationKind.episode,
          title: alert.title,
          body: body,
          coverUrl: alert.coverUrl,
          route: route,
          createdAt: DateTime.now(),
        ),
      );
    }
    if (plan.digest.isNotEmpty) {
      await NotificationService.instance.showDigest(
        title: numbers.text(l10n.notificationsEpisodeGroup(plan.digest.length)),
        lines: <String>[
          for (final EpisodeAlert alert in plan.digest.take(8)) alert.title,
        ],
        route: AppRoutes.notifications,
      );
      for (final EpisodeAlert alert in plan.digest) {
        await addToNotificationInbox(
          preferences,
          AppNotification(
            id: 'episode:${alert.key}',
            kind: AppNotificationKind.episode,
            title: alert.title,
            body: numbers.text(
              l10n.episodeAvailableBanner(alert.episodeNumber),
            ),
            coverUrl: alert.coverUrl,
            route: '/watch/${alert.episodeId}',
            createdAt: DateTime.now(),
          ),
        );
      }
    }
  }
}
