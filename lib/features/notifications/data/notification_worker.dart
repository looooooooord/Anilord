import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/config/source_config.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';
import 'package:anilord/features/notifications/domain/episode_alerts.dart';
import 'package:anilord/features/notifications/domain/notification_preferences.dart';

const String _checkTask = 'anilord_episode_check';
const String _flushTask = 'anilord_episode_flush';

/// The content kind that owns each catalogue, mirroring the app's own choice.
const Map<String, String> _kindSources = <String, String>{
  'anime': 'catalogue',
  'dubbed': 'cartoon-sp',
  'cartoons': 'cartoon-tg',
};

/// The entry point workmanager calls in its own isolate.
///
/// It is top-level and marked as an entry point so the AOT compiler keeps it
/// in release builds. Everything it touches is initialized here, inside the
/// background isolate: no state is shared with the app isolate.
@pragma('vm:entry-point')
void notificationCallbackDispatcher() {
  Workmanager().executeTask((String task, Map<String, dynamic>? data) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      DartPluginRegistrant.ensureInitialized();
      await DiagnosticsLog.instance.initialize();
      DiagnosticsLog.instance.event('notify', 'worker start task=$task');
      final bool ok = await NotificationRunner.run(flushOnly: task == _flushTask);
      DiagnosticsLog.instance.event('notify', 'worker end ok=$ok');
      return ok;
    } on Object catch (error, stack) {
      DiagnosticsLog.instance.error('notify', error, stack);
      return false;
    }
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
    } on Object catch (error, stack) {
      DiagnosticsLog.instance.error('notify', error, stack);
    }
  }

  /// One unique periodic task, every twenty minutes (Android's floor is
  /// fifteen), only with a network. WorkManager itself survives a reboot and
  /// an app update; registering again with `update` keeps that single task.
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
        DiagnosticsLog.instance.event('notify', 'periodic registered');
      } else {
        await Workmanager().cancelByUniqueName(_checkTask);
        await Workmanager().cancelByUniqueName(_flushTask);
        DiagnosticsLog.instance.event('notify', 'periodic cancelled');
      }
    } on Object catch (error, stack) {
      DiagnosticsLog.instance.error('notify', error, stack);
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
    } on Object catch (error, stack) {
      DiagnosticsLog.instance.error('notify', error, stack);
    }
  }
}

/// The check itself: the first page of the latest feed, compared with the
/// episode handles already announced.
abstract final class NotificationRunner {
  /// Runs inside the background isolate.
  static Future<bool> run({required bool flushOnly}) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    // The app isolate may have written newer values; this isolate keeps its
    // own cached copy otherwise.
    await preferences.reload();
    final NotificationPreferences settings = NotificationPreferences.load(
      preferences,
    );
    if (!settings.anyEnabled) return true;

    if (!await _ensureService(preferences)) return false;

    await _flushIfDue(preferences, settings);
    if (flushOnly) return true;
    await _check(preferences, settings);
    return true;
  }

  /// The check that runs when the app opens or resumes, so the newest
  /// episodes reach the shade without waiting for the next periodic wake-up.
  /// Returns how many episodes were announced.
  static Future<int> checkNow(SharedPreferences preferences) async {
    await preferences.reload();
    final NotificationPreferences settings = NotificationPreferences.load(
      preferences,
    );
    if (!settings.anyEnabled) return 0;
    if (!await _ensureService(preferences)) return 0;
    await _flushIfDue(preferences, settings);
    return _check(preferences, settings);
  }

  /// Delivers anything queued by the quiet hours, if they are over.
  static Future<void> flushIfDue(SharedPreferences preferences) async {
    await preferences.reload();
    final NotificationPreferences settings = NotificationPreferences.load(
      preferences,
    );
    if (!settings.anyEnabled) return;
    if (!await _ensureService(preferences)) return;
    await _flushIfDue(preferences, settings);
  }

  static Future<bool> _ensureService(SharedPreferences preferences) async {
    if (NotificationService.instance.isReady) return true;
    final AppLocalizations l10n = _localizations(preferences);
    try {
      await NotificationService.instance.initialize(
        episodesChannelName: l10n.notificationNewEpisodesChannel,
        libraryChannelName: l10n.notificationLibraryChannel,
        downloadsChannelName: l10n.downloadNotificationChannel,
        updatesChannelName: l10n.notificationUpdatesChannel,
      );
      return true;
    } on Object catch (error, stack) {
      DiagnosticsLog.instance.error('notify', error, stack);
      return false;
    }
  }

  /// The remote catalogue configuration the app last accepted, narrowed by
  /// the content kinds the reader kept — the same sources the app fetches.
  static SourceConfig _sourceConfig(SharedPreferences preferences) {
    final SourceConfig base =
        SourceConfig.tryParse(preferences.getString(StorageKeys.sourceConfig)) ??
        SourceConfig.bundled;
    final String? raw = preferences.getString(StorageKeys.contentKinds);
    if (raw == null || raw.isEmpty) return base;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return base;
      final Set<String> kinds = <String>{
        for (final Object? name in decoded)
          if (name is String) name,
      };
      if (kinds.isEmpty) return base;
      final Map<String, SourceOverride> sources =
          Map<String, SourceOverride>.of(base.sources);
      for (final MapEntry<String, String> entry in _kindSources.entries) {
        final SourceOverride? current = sources[entry.value];
        if (current == null) continue;
        if (kinds.contains(entry.key) && current.enabled) continue;
        sources[entry.value] = SourceOverride(
          enabled: false,
          baseUrl: current.baseUrl,
          mirrors: current.mirrors,
          headers: current.headers,
          userAgent: current.userAgent,
        );
      }
      return SourceConfig(
        version: base.version,
        minAppVersion: base.minAppVersion,
        latestAppVersion: base.latestAppVersion,
        releaseUrl: base.releaseUrl,
        sources: Map<String, SourceOverride>.unmodifiable(sources),
      );
    } on Object catch (error, stack) {
      DiagnosticsLog.instance.error('notify', error, stack);
      return base;
    }
  }

  static AppLocalizations _localizations(SharedPreferences preferences) {
    final String? code = preferences.getString(StorageKeys.locale);
    return lookupAppLocalizations(
      code == 'en' ? const Locale('en') : const Locale('ar'),
    );
  }

  /// Reads the feed and applies the same +18 gate the app applies.
  static Future<int> _check(
    SharedPreferences preferences,
    NotificationPreferences settings,
  ) async {
    final ContentGate gate = ContentGate(
      hidesAdult: !(preferences.getBool(StorageKeys.adultContent) ?? false),
    );
    final AnimeRepository repository = buildAnimeRepository(
      config: _sourceConfig(preferences),
      gate: () => gate,
    );
    final PagedResult<LatestEpisode> feed;
    try {
      feed = await repository.latestEpisodes();
    } on Object catch (error, stack) {
      DiagnosticsLog.instance.error('notify', error, stack);
      return 0;
    }
    final List<LatestEpisode> items = feed.items;
    if (items.isEmpty) {
      await _stampCheck(preferences);
      return 0;
    }

    final bool primed =
        preferences.getBool(StorageKeys.notificationPrimed) ?? false;
    final Set<String> seen = <String>{
      ...?preferences.getStringList(StorageKeys.notificationSeenEpisodes),
    };
    final Set<String> library = <String>{
      ...?preferences.getStringList(StorageKeys.libraryAlertIndex),
    };

    final AlertPlan plan = planEpisodeAlerts(
      items: items,
      seen: seen,
      primed: primed,
      settings: settings,
      library: library,
    );

    if (plan.baselineOnly) {
      await preferences.setStringList(
        StorageKeys.notificationSeenEpisodes,
        plan.nextSeen,
      );
      await preferences.setBool(StorageKeys.notificationPrimed, true);
      await _stampCheck(preferences);
      DiagnosticsLog.instance.event(
        'notify',
        'baseline saved=${plan.nextSeen.length}',
      );
      return 0;
    }

    // A hidden system switch is not an empty feed: keep the handles unseen,
    // so the episodes are announced once the permission is back.
    if (!await NotificationService.instance.areEnabled()) {
      DiagnosticsLog.instance.event('notify', 'check skipped: not allowed');
      await _stampCheck(preferences);
      return 0;
    }

    if (plan.isEmpty) {
      // Only the switch that is off filtered these out; remember them so a
      // switch turned on later does not replay old episodes.
      if (plan.freshCount > 0) {
        await preferences.setStringList(
          StorageKeys.notificationSeenEpisodes,
          plan.nextSeen,
        );
      }
      await _stampCheck(preferences);
      return 0;
    }

    await preferences.setStringList(
      StorageKeys.notificationSeenEpisodes,
      plan.nextSeen,
    );

    if (settings.isQuietAt(DateTime.now())) {
      await _queue(preferences, <LatestEpisode>[
        for (final EpisodeAlert alert in plan.alerts) alert.episode,
      ]);
      await NotificationScheduler.scheduleFlush(
        settings.quietRemaining(DateTime.now()),
      );
      await _stampCheck(preferences);
      DiagnosticsLog.instance.event(
        'notify',
        'queued=${plan.alerts.length}',
      );
      return 0;
    }

    final int posted = await _deliver(preferences, plan.alerts);
    await _stampCheck(preferences);
    return posted;
  }

  static Future<void> _stampCheck(SharedPreferences preferences) =>
      preferences.setString(
        StorageKeys.notificationLastCheck,
        DateTime.now().toIso8601String(),
      );

  /// Writes the shared inbox the app folds into its Hive centre. The
  /// background isolate never opens the Hive box, so two isolates never write
  /// one database file.
  static Future<void> _recordInbox(
    SharedPreferences preferences,
    List<EpisodeAlert> alerts,
    AppLocalizations l10n,
    AppNumbers numbers,
  ) async {
    if (alerts.isEmpty) return;
    final List<String> raw =
        preferences.getStringList(StorageKeys.notificationInbox) ??
        const <String>[];
    final DateTime now = DateTime.now();
    final List<String> entries = <String>[
      for (final EpisodeAlert alert in alerts)
        jsonEncode(<String, Object?>{
          'id': 'episode:${alert.key}',
          'kind': 'episode',
          'title': alert.inLibrary
              ? '⭐ ${l10n.notificationFromLibrary}: '
                    '${alert.episode.animeTitle}'
              : alert.episode.animeTitle,
          'body': alert.episode.isMovie
              ? l10n.notificationMovieAvailable
              : numbers.text(
                  l10n.episodeAvailableBanner(alert.episode.episodeNumber),
                ),
          'coverUrl': alert.episode.coverUrl,
          'route': '/watch/${alert.episode.episodeRef.opaque}',
          'createdAt': now.toIso8601String(),
          'read': false,
        }),
    ];
    final List<String> merged = <String>[...raw, ...entries];
    final List<String> bounded = merged.length > 200
        ? merged.sublist(merged.length - 200)
        : merged;
    await preferences.setStringList(StorageKeys.notificationInbox, bounded);
  }

  /// Posts the cards: library first, a short pause between them so the shade
  /// stays under Android's per-app limit, then one summary for the rest.
  static Future<int> _deliver(
    SharedPreferences preferences,
    List<EpisodeAlert> alerts,
  ) async {
    if (alerts.isEmpty) return 0;
    final AppLocalizations l10n = _localizations(preferences);
    final AppNumbers numbers = AppNumbers.fromPreferences(preferences);
    final NotificationService service = NotificationService.instance;

    final List<EpisodeAlert> cards = <EpisodeAlert>[];
    final List<EpisodeAlert> overflow = <EpisodeAlert>[];
    for (int index = 0; index < alerts.length; index++) {
      if (index < kMaxEpisodeAlerts) {
        cards.add(alerts[index]);
      } else {
        overflow.add(alerts[index]);
      }
    }

    var posted = 0;
    for (final EpisodeAlert alert in cards) {
      final LatestEpisode item = alert.episode;
      await service.showEpisodeAlert(
        id: episodeAlertId(alert),
        title: alert.inLibrary
            ? '⭐ ${l10n.notificationFromLibrary}: ${item.animeTitle}'
            : item.animeTitle,
        body: item.isMovie
            ? l10n.notificationMovieAvailable
            : numbers.text(l10n.episodeAvailableBanner(item.episodeNumber)),
        coverUrl: item.coverUrl,
        route: '/watch/${item.episodeRef.opaque}',
        fromLibrary: alert.inLibrary,
        actionLabel: alert.inLibrary ? l10n.heroWatchNow : '',
      );
      posted++;
      await Future<void>.delayed(const Duration(milliseconds: 220));
    }

    if (overflow.isNotEmpty) {
      await service.showGroupSummary(
        title: numbers.text(l10n.notificationsEpisodeGroup(overflow.length)),
        lines: <String>[
          for (final EpisodeAlert alert in overflow) alert.episode.animeTitle,
        ],
        route: AppRoutes.notifications,
      );
      posted++;
    }

    await _recordInbox(preferences, alerts, l10n, numbers);
    DiagnosticsLog.instance.event(
      'notify',
      'posted=$posted overflow=${overflow.length} '
          'library=${alerts.where((EpisodeAlert a) => a.inLibrary).length}',
    );
    return posted;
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
    } on Object catch (error, stack) {
      DiagnosticsLog.instance.error('notify', error, stack);
      return const <Map<String, Object?>>[];
    }
  }

  static Future<void> _flushIfDue(
    SharedPreferences preferences,
    NotificationPreferences settings,
  ) async {
    if (preferences.getString(StorageKeys.notificationQueue) == null) return;
    if (settings.isQuietAt(DateTime.now())) return;
    // Keep the queue while the system refuses cards; it is delivered on the
    // first check after the permission is back.
    if (!await NotificationService.instance.areEnabled()) return;

    final List<LatestEpisode> queued = <LatestEpisode>[
      for (final Map<String, Object?> entry in _readQueue(preferences))
        if (entry['item'] is Map)
          LatestEpisode.fromJson(
            (entry['item']! as Map).cast<String, Object?>(),
          ),
    ];
    await preferences.remove(StorageKeys.notificationQueue);
    if (queued.isEmpty) return;
    final Set<String> library = <String>{
      ...?preferences.getStringList(StorageKeys.libraryAlertIndex),
    };
    final List<EpisodeAlert> alerts = <EpisodeAlert>[
      for (final LatestEpisode item in queued)
        if (library.contains(item.animeRef.opaque)
            ? settings.libraryAlerts
            : settings.newEpisodes)
          EpisodeAlert(
            episode: item,
            inLibrary: library.contains(item.animeRef.opaque),
          ),
    ]..sort(
      (EpisodeAlert a, EpisodeAlert b) =>
          (a.inLibrary ? 0 : 1).compareTo(b.inLibrary ? 0 : 1),
    );
    await _deliver(preferences, alerts);
  }
}
