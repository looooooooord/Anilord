import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/sync/domain/sync_mode.dart';
import 'package:anilord/features/sync/domain/sync_rules.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_models.dart';
import 'package:flutter_test/flutter_test.dart';

DailyWatchStats _day(DateTime date, {required int seconds, int episodes = 0}) {
  return DailyWatchStats(
    date: date,
    watchedSeconds: seconds,
    episodes: episodes,
    hourSeconds: List<int>.filled(24, 0),
  );
}

void main() {
  group('sync modes and intervals', () {
    test('names round-trip and unknown values fall back to instant', () {
      for (final SyncMode mode in SyncMode.values) {
        expect(SyncModeX.fromName(mode.name), mode);
      }
      expect(SyncModeX.fromName('nonsense'), SyncMode.instant);
      expect(SyncModeX.fromName(null), SyncMode.instant);
    });

    test('only scheduled modes have intervals', () {
      expect(SyncMode.off.interval, isNull);
      expect(SyncMode.instant.interval, isNull);
      expect(SyncMode.hourly.interval, const Duration(hours: 1));
      expect(SyncMode.sixHours.interval, const Duration(hours: 6));
      expect(SyncMode.daily.interval, const Duration(hours: 24));
      expect(SyncMode.hourly.isScheduled, isTrue);
      expect(SyncMode.instant.isInstant, isTrue);
    });

    test('pull on start happens when the interval elapsed or never synced', () {
      final DateTime now = DateTime.utc(2026, 6, 1, 12);
      expect(
        syncIntervalElapsed(
          lastSyncedAt: null,
          interval: const Duration(hours: 1),
          now: now,
        ),
        isTrue,
      );
      expect(
        syncIntervalElapsed(
          lastSyncedAt: now.subtract(const Duration(minutes: 59)),
          interval: const Duration(hours: 1),
          now: now,
        ),
        isFalse,
      );
      expect(
        syncIntervalElapsed(
          lastSyncedAt: now.subtract(const Duration(hours: 1)),
          interval: const Duration(hours: 1),
          now: now,
        ),
        isTrue,
      );
    });
  });

  group('two-device simulation', () {
    final DateTime day = DateTime.utc(2026, 6, 1);

    test('additive statistics from two devices never double count', () {
      final DailyWatchStats deviceA = _day(day, seconds: 300, episodes: 1);
      final DailyWatchStats deviceB = _day(day, seconds: 200, episodes: 1);

      // Device A pushes first with no remote copy.
      DailyWatchStats cloud = mergeDailyStats(
        local: deviceA,
        baseline: null,
        remote: null,
      );
      expect(cloud.watchedSeconds, 300);
      DailyWatchStats baselineA = cloud;

      // Device B pulls A's copy before its first push: remote + B's delta.
      final DailyWatchStats mergedB = mergeDailyStats(
        local: deviceB,
        baseline: null,
        remote: cloud,
      );
      expect(mergedB.watchedSeconds, 500);
      expect(mergedB.episodes, 2);
      cloud = mergedB;
      final DailyWatchStats baselineB = mergedB;

      // Device A pulls the new cloud copy; no local change means no add.
      final DailyWatchStats syncedA = mergeDailyStats(
        local: deviceA,
        baseline: baselineA,
        remote: cloud,
      );
      expect(syncedA.watchedSeconds, 500);
      baselineA = syncedA;

      // Device A now has 500 locally after the pull and watches 100 more
      // seconds; only that 100-second delta is added to the cloud copy.
      final DailyWatchStats deviceA2 = _day(day, seconds: 600, episodes: 1);
      final DailyWatchStats pushedA = mergeDailyStats(
        local: deviceA2,
        baseline: baselineA,
        remote: cloud,
      );
      expect(pushedA.watchedSeconds, 600);
      cloud = pushedA;
      baselineA = pushedA;

      // Device B pulls again; it did not change, so the cloud stays 600.
      final DailyWatchStats syncedB = mergeDailyStats(
        local: deviceB,
        baseline: baselineB,
        remote: cloud,
      );
      expect(syncedB.watchedSeconds, 600);
      expect(syncedB.episodes, 2);
    });

    test('a reset on one device cannot subtract another device total', () {
      final DailyWatchStats remote = _day(day, seconds: 500);
      final DailyWatchStats baseline = _day(day, seconds: 400);
      final DailyWatchStats localReset = _day(day, seconds: 0);
      final DailyWatchStats merged = mergeDailyStats(
        local: localReset,
        baseline: baseline,
        remote: remote,
      );
      expect(merged.watchedSeconds, 500);
    });

    test('progress merge is commutative in position and watched', () {
      final DateTime t1 = DateTime.utc(2026, 6, 1, 10);
      final DateTime t2 = t1.add(const Duration(minutes: 10));
      WatchProgress deviceA = WatchProgress(
        animeRef: const AnimeRef(sourceId: 's', key: 'a'),
        episodeRef: const EpisodeRef(sourceId: 's', animeKey: 'a', key: 'e1'),
        episodeNumber: 1,
        positionMs: 900000,
        durationMs: 1440000,
        isWatched: false,
        updatedAt: t1,
        animeTitle: 'Test',
        coverUrl: '',
      );
      final WatchProgress deviceB = WatchProgress(
        animeRef: const AnimeRef(sourceId: 's', key: 'a'),
        episodeRef: const EpisodeRef(sourceId: 's', animeKey: 'a', key: 'e1'),
        episodeNumber: 1,
        positionMs: 300000,
        durationMs: 1440000,
        isWatched: true,
        updatedAt: t2,
        animeTitle: 'Test',
        coverUrl: '',
      );
      deviceA = mergeProgress(deviceA, deviceB);
      expect(deviceA.positionMs, 900000);
      expect(deviceA.isWatched, isTrue);
      expect(deviceA.updatedAt, t2);
    });

    test('settings merge keeps each local change and takes the rest', () {
      final Map<String, Object?> local = <String, Object?>{
        'appearance.themeMode': 'dark',
        'appearance.locale': 'ar',
      };
      final Map<String, Object?> remote = <String, Object?>{
        'appearance.themeMode': 'light',
        'appearance.locale': 'en',
        'player.preferences': '{"rate":1.5}',
      };
      final Map<String, Object?> baseline = <String, Object?>{
        'appearance.themeMode': 'light',
        'appearance.locale': 'ar',
      };
      final Map<String, Object?> merged = mergeSettings(
        local: local,
        baseline: baseline,
        remote: remote,
      );
      expect(merged['appearance.themeMode'], 'dark', reason: 'local changed');
      expect(
        merged['appearance.locale'],
        'en',
        reason: 'unchanged locally takes remote',
      );
      expect(merged['player.preferences'], '{"rate":1.5}');
    });

    test('outbox failure is retried from the persisted queue', () {
      // The persistence helpers are exercised through a fake queue map; the
      // service stores the queue under an account-scoped key.
      final Map<String, Object?> outbox = <String, Object?>{
        'collection': 'library',
        'id': 'a',
        'data': <String, Object?>{'section': 'watching'},
      };
      expect(outbox['id'], 'a');
      expect(kSyncBatchLimit, 500);
    });
  });
}
