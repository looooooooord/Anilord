import 'dart:io';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/features/watch_stats/data/hive_watch_stats_repository.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('watch_stats_test');
    Hive.init(dir.path);
    await Hive.openBox<dynamic>('watch_stats');
  });

  tearDown(() async {
    await Hive.close();
    try {
      await dir.delete(recursive: true);
    } on Object {
      // ignored: best-effort cleanup
    }
  });

  test('records watch seconds and counts episodes once', () async {
    final repo = HiveWatchStatsRepository(Hive.box<dynamic>('watch_stats'));
    const anime = AnimeRef(sourceId: 's', key: 'a');
    await repo.recordSeconds(
      at: DateTime(2025, 1, 1, 10),
      seconds: 120,
      animeRef: anime,
      title: 'Title',
      coverUrl: '',
      genres: const <String>['Action'],
    );
    final daily = await repo.watchDaily().first;
    expect(daily.single.watchedSeconds, 120);
    final totals = await repo.watchTotals().first;
    expect(totals.totalWatchedSeconds, 120);

    final first = await repo.markEpisodeWatched(
      'ep1',
      day: DateTime(2025, 1, 1),
    );
    final second = await repo.markEpisodeWatched(
      'ep1',
      day: DateTime(2025, 1, 1),
    );
    expect(first, isTrue);
    expect(second, isFalse);
    final totals2 = await repo.watchTotals().first;
    expect(totals2.uniqueEpisodes, 1);
    repo.dispose();
  });

  test('an imported day counts its episodes even when time is equal', () async {
    final repo = HiveWatchStatsRepository(Hive.box<dynamic>('watch_stats'));
    final DailyWatchStats first = DailyWatchStats(
      date: DateTime(2025, 1, 2),
      watchedSeconds: 600,
      episodes: 2,
      hourSeconds: List<int>.filled(24, 0),
    );
    await repo.importRemote(first);
    expect((await repo.watchTotals().first).uniqueEpisodes, 2);

    // Another device watched the same day for the same time but one more
    // episode; the old code compared the seconds alone and dropped it.
    await repo.importRemote(first.copyWith(episodes: 3));
    final WatchStatsTotals totals = await repo.watchTotals().first;
    expect(totals.uniqueEpisodes, 3);
    expect(totals.totalWatchedSeconds, 600);
    expect((await repo.watchDaily().first).single.episodes, 3);
    repo.dispose();
  });

  test('a second imported day adds to the totals', () async {
    final repo = HiveWatchStatsRepository(Hive.box<dynamic>('watch_stats'));
    await repo.importRemote(
      DailyWatchStats(
        date: DateTime(2025, 1, 2),
        watchedSeconds: 600,
        episodes: 2,
        hourSeconds: List<int>.filled(24, 0),
      ),
    );
    await repo.importRemote(
      DailyWatchStats(
        date: DateTime(2025, 1, 3),
        watchedSeconds: 300,
        episodes: 1,
        hourSeconds: List<int>.filled(24, 0),
      ),
    );
    final WatchStatsTotals totals = await repo.watchTotals().first;
    expect(totals.totalWatchedSeconds, 900);
    expect(totals.uniqueEpisodes, 3);
    repo.dispose();
  });

  test('streak counts a day with at least 5 minutes', () async {
    final repo = HiveWatchStatsRepository(Hive.box<dynamic>('watch_stats'));
    const anime = AnimeRef(sourceId: 's', key: 'a');
    await repo.recordSeconds(
      at: DateTime(2025, 1, 1, 10),
      seconds: 300,
      animeRef: anime,
      title: 'Title',
      coverUrl: '',
      genres: const <String>[],
    );
    final totals = await repo.watchTotals().first;
    expect(totals.currentStreak, 1);
    repo.dispose();
  });
}
