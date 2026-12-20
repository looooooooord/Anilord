import 'dart:io';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/features/watch_stats/data/hive_watch_stats_repository.dart';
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
