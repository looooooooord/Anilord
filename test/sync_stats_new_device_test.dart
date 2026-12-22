import 'dart:async';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/library_repository.dart';
import 'package:anilord/features/library/domain/library_section.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/sync/data/sync_service.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_models.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _EmptyLibrary implements LibraryRepository {
  @override
  Stream<List<LibraryEntry>> watchAll() async* {
    yield const <LibraryEntry>[];
  }

  @override
  LibraryEntry? entry(AnimeRef animeRef) => null;

  @override
  Future<void> add(AnimeSummary anime, LibrarySection section) async {}

  @override
  Future<void> move(AnimeRef animeRef, LibrarySection section) async {}

  @override
  Future<void> remove(AnimeRef animeRef) async {}

  @override
  Future<void> importRemote(LibraryEntry entry) async {}

  @override
  Future<void> refreshSnapshot(AnimeSummary anime) async {}

  @override
  Future<void> markWatching(AnimeSummary anime) async {}
}

class _EmptyProgress implements WatchProgressRepository {
  @override
  Stream<List<WatchProgress>> watchAll() async* {
    yield const <WatchProgress>[];
  }

  @override
  WatchProgress? progress(EpisodeRef episodeRef) => null;

  @override
  List<WatchProgress> progressFor(AnimeRef animeRef) =>
      const <WatchProgress>[];

  @override
  WatchProgress? continueEpisode(AnimeRef animeRef, {int? totalEpisodes}) =>
      null;

  @override
  Future<void> importRemote(WatchProgress progress) async {}

  @override
  Future<void> save(WatchProgress progress) async {}

  @override
  Future<void> remove(EpisodeRef episodeRef) async {}

  @override
  Future<void> markWatched(EpisodeRef episodeRef) async {}

  @override
  Future<void> markUnwatched(EpisodeRef episodeRef) async {}
}

class _MemoryStats implements WatchStatsRepository {
  _MemoryStats([Iterable<DailyWatchStats> days = const <DailyWatchStats>[]]) {
    for (final DailyWatchStats day in days) {
      _daily[_key(day.date)] = day;
    }
  }

  final Map<String, DailyWatchStats> _daily = <String, DailyWatchStats>{};
  final StreamController<List<DailyWatchStats>> _changes =
      StreamController<List<DailyWatchStats>>.broadcast();

  static String _key(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  List<DailyWatchStats> get current => _daily.values.toList(growable: false);

  void _emit() => _changes.add(current);

  @override
  Stream<List<DailyWatchStats>> watchDaily() async* {
    yield current;
    yield* _changes.stream;
  }

  @override
  Stream<WatchStatsTotals> watchTotals() async* {
    yield const WatchStatsTotals();
  }

  @override
  Future<void> importRemote(DailyWatchStats remote) async {
    _daily[_key(remote.date)] = remote;
    _emit();
  }

  @override
  Future<void> recordSeconds({
    required DateTime at,
    required int seconds,
    required AnimeRef animeRef,
    required String title,
    required String coverUrl,
    required List<String> genres,
  }) async {}

  @override
  Future<bool> markEpisodeWatched(String episodeKey, {DateTime? day}) async =>
      false;

  @override
  Future<void> backfillFromProgress(
    List<Map<String, Object?>> progressEntries,
  ) async {}

  @override
  int currentStreakNow() => 0;

  void dispose() => _changes.close();
}

DailyWatchStats _day(DateTime date, {required int seconds, int episodes = 0}) =>
    DailyWatchStats(
      date: date,
      watchedSeconds: seconds,
      episodes: episodes,
      hourSeconds: List<int>.filled(24, 0),
    );

Map<String, Object?> _doc(DailyWatchStats day) => <String, Object?>{
  ...day.toJson(),
  'schemaVersion': 1,
  'updatedAt': Timestamp.fromDate(DateTime.utc(2026, 6, 1, 12)),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final DateTime date = DateTime(2026, 6, 1);

  test('a new device imports the cloud day once, never doubled', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
    await firestore
        .collection('users/u1/stats')
        .doc('2026-06-01')
        .set(_doc(_day(date, seconds: 300, episodes: 2)));

    final _MemoryStats stats = _MemoryStats();
    final SyncService service = SyncService(
      firestore: firestore,
      library: _EmptyLibrary(),
      progress: _EmptyProgress(),
      preferences: await SharedPreferences.getInstance(),
      stats: stats,
    );
    await service.attach('u1', enabled: true);
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(stats.current.single.watchedSeconds, 300);
    expect(stats.current.single.episodes, 2);
    final DocumentSnapshot<Map<String, dynamic>> remote = await firestore
        .collection('users/u1/stats')
        .doc('2026-06-01')
        .get();
    expect(remote.data()!['watchedSeconds'], 300);
    expect(remote.data()!['episodes'], 2);

    await service.detach();
    stats.dispose();
  });

  test('a local change adds only its delta to the cloud day', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
    await firestore
        .collection('users/u1/stats')
        .doc('2026-06-01')
        .set(_doc(_day(date, seconds: 300, episodes: 2)));

    final _MemoryStats stats = _MemoryStats(<DailyWatchStats>[
      _day(date, seconds: 100, episodes: 0),
    ]);
    final SyncService service = SyncService(
      firestore: firestore,
      library: _EmptyLibrary(),
      progress: _EmptyProgress(),
      preferences: await SharedPreferences.getInstance(),
      stats: stats,
    );
    await service.attach('u1', enabled: true);
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(stats.current.single.watchedSeconds, 400);
    final DocumentSnapshot<Map<String, dynamic>> remote = await firestore
        .collection('users/u1/stats')
        .doc('2026-06-01')
        .get();
    expect(remote.data()!['watchedSeconds'], 400);

    // A second sync with no change keeps the same total.
    await service.syncNow(uid: 'u1');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(stats.current.single.watchedSeconds, 400);
    final DocumentSnapshot<Map<String, dynamic>> again = await firestore
        .collection('users/u1/stats')
        .doc('2026-06-01')
        .get();
    expect(again.data()!['watchedSeconds'], 400);

    await service.detach();
    stats.dispose();
  });
}
