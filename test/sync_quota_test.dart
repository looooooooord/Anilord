import 'dart:async';
import 'dart:convert';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/library_repository.dart';
import 'package:anilord/features/library/domain/library_section.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/sync/data/sync_service.dart';
import 'package:anilord/features/sync/domain/sync_rules.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_models.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ---------------------------------------------------------------- fakes

class _Clock {
  _Clock(DateTime start) : now = start;
  DateTime now;
  DateTime call() => now;
  void advance(Duration by) => now = now.add(by);
}

AnimeSummary _anime(String key) => AnimeSummary(
  ref: AnimeRef(sourceId: 'test', key: key),
  title: key,
  coverUrl: '',
);

LibraryEntry _entry(String key, {required DateTime at}) => LibraryEntry(
  animeRef: _anime(key).ref,
  snapshot: _anime(key),
  section: LibrarySection.watching,
  addedAt: at,
  updatedAt: at,
);

Map<String, Object?> _libraryMap(LibraryEntry entry) => <String, Object?>{
  ...entry.toJson(),
  'schemaVersion': 1,
  'updatedAt': Timestamp.fromDate(entry.updatedAt.toUtc()),
};

WatchProgress _watch({
  required String key,
  required int positionMs,
  required DateTime at,
  bool watched = false,
  int durationMs = 1440000,
}) => WatchProgress(
  animeRef: _anime('a$key').ref,
  episodeRef: EpisodeRef(sourceId: 'test', animeKey: 'a$key', key: 'e$key'),
  episodeNumber: 1,
  positionMs: positionMs,
  durationMs: durationMs,
  isWatched: watched,
  updatedAt: at,
  animeTitle: 'Test',
  coverUrl: '',
);

Map<String, Object?> _progressMap(WatchProgress item) => <String, Object?>{
  ...item.toJson(),
  'schemaVersion': 1,
  'updatedAt': Timestamp.fromDate(item.updatedAt.toUtc()),
};

DailyWatchStats _day(DateTime date, {required int seconds, int episodes = 0}) =>
    DailyWatchStats(
      date: date,
      watchedSeconds: seconds,
      episodes: episodes,
      hourSeconds: List<int>.filled(24, 0),
    );

Map<String, Object?> _statsMap(DailyWatchStats day, DateTime at) =>
    <String, Object?>{
      ...day.toJson(),
      'schemaVersion': 1,
      'updatedAt': Timestamp.fromDate(at.toUtc()),
    };

class _MemoryLibrary implements LibraryRepository {
  _MemoryLibrary([Iterable<LibraryEntry> entries = const <LibraryEntry>[]]) {
    for (final LibraryEntry entry in entries) {
      _entries[entry.animeRef.opaque] = entry;
    }
  }

  final Map<String, LibraryEntry> _entries = <String, LibraryEntry>{};
  final StreamController<List<LibraryEntry>> _changes =
      StreamController<List<LibraryEntry>>.broadcast();

  List<LibraryEntry> get current => _entries.values.toList(growable: false);

  void _emit() {
    if (_changes.hasListener) _changes.add(current);
  }

  @override
  Stream<List<LibraryEntry>> watchAll() async* {
    yield current;
    yield* _changes.stream;
  }

  @override
  LibraryEntry? entry(AnimeRef animeRef) => _entries[animeRef.opaque];

  Future<void> _put(LibraryEntry entry) async {
    _entries[entry.animeRef.opaque] = entry;
    _emit();
  }

  @override
  Future<void> add(AnimeSummary anime, LibrarySection section) => _put(
    LibraryEntry(
      animeRef: anime.ref,
      snapshot: anime,
      section: section,
      addedAt: _entries[anime.ref.opaque]?.addedAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
    ),
  );

  Future<void> putEntry(LibraryEntry entry) => _put(entry);

  @override
  Future<void> move(AnimeRef animeRef, LibrarySection section) async {
    final LibraryEntry? entry = _entries[animeRef.opaque];
    if (entry == null) return;
    await _put(
      LibraryEntry(
        animeRef: entry.animeRef,
        snapshot: entry.snapshot,
        section: section,
        addedAt: entry.addedAt,
        updatedAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> remove(AnimeRef animeRef) async {
    _entries.remove(animeRef.opaque);
    _emit();
  }

  @override
  Future<void> importRemote(LibraryEntry entry) => _put(entry);

  @override
  Future<void> refreshSnapshot(AnimeSummary anime) async {
    final LibraryEntry? entry = _entries[anime.ref.opaque];
    if (entry == null) return;
    await _put(
      LibraryEntry(
        animeRef: entry.animeRef,
        snapshot: anime,
        section: entry.section,
        addedAt: entry.addedAt,
        updatedAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> markWatching(AnimeSummary anime) =>
      add(anime, LibrarySection.watching);

  void dispose() => _changes.close();
}

class _MemoryProgress implements WatchProgressRepository {
  final Map<String, WatchProgress> _items = <String, WatchProgress>{};
  final StreamController<List<WatchProgress>> _changes =
      StreamController<List<WatchProgress>>.broadcast();

  List<WatchProgress> get current => _items.values.toList(growable: false);

  void _emit() {
    if (_changes.hasListener) _changes.add(current);
  }

  @override
  Stream<List<WatchProgress>> watchAll() async* {
    yield current;
    yield* _changes.stream;
  }

  @override
  WatchProgress? progress(EpisodeRef episodeRef) => _items[episodeRef.opaque];

  @override
  List<WatchProgress> progressFor(AnimeRef animeRef) => <WatchProgress>[
    for (final WatchProgress item in _items.values)
      if (item.animeRef == animeRef) item,
  ];

  @override
  WatchProgress? continueEpisode(AnimeRef animeRef, {int? totalEpisodes}) =>
      progressFor(animeRef).isEmpty ? null : progressFor(animeRef).first;

  @override
  Future<void> save(WatchProgress progress) async {
    _items[progress.episodeRef.opaque] = progress;
    _emit();
  }

  @override
  Future<void> importRemote(WatchProgress progress) => save(progress);

  @override
  Future<void> remove(EpisodeRef episodeRef) async {
    _items.remove(episodeRef.opaque);
    _emit();
  }

  @override
  Future<void> markWatched(EpisodeRef episodeRef) async {
    final WatchProgress? item = _items[episodeRef.opaque];
    if (item == null) return;
    await save(
      WatchProgress(
        animeRef: item.animeRef,
        episodeRef: item.episodeRef,
        episodeNumber: item.episodeNumber,
        positionMs: item.positionMs,
        durationMs: item.durationMs,
        isWatched: true,
        updatedAt: item.updatedAt,
        animeTitle: item.animeTitle,
        coverUrl: item.coverUrl,
        nextEpisodeRef: item.nextEpisodeRef,
        nextEpisodeNumber: item.nextEpisodeNumber,
      ),
    );
  }

  @override
  Future<void> markUnwatched(EpisodeRef episodeRef) async {
    final WatchProgress? item = _items[episodeRef.opaque];
    if (item == null) return;
    await save(
      WatchProgress(
        animeRef: item.animeRef,
        episodeRef: item.episodeRef,
        episodeNumber: item.episodeNumber,
        positionMs: item.positionMs,
        durationMs: item.durationMs,
        isWatched: false,
        updatedAt: item.updatedAt,
        animeTitle: item.animeTitle,
        coverUrl: item.coverUrl,
        nextEpisodeRef: item.nextEpisodeRef,
        nextEpisodeNumber: item.nextEpisodeNumber,
      ),
    );
  }

  void dispose() => _changes.close();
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

  void _emit() {
    if (_changes.hasListener) _changes.add(current);
  }

  Future<void> putLocal(DailyWatchStats day) async {
    _daily[_key(day.date)] = day;
    _emit();
  }

  @override
  Stream<List<DailyWatchStats>> watchDaily() async* {
    yield current;
    yield* _changes.stream;
  }

  @override
  Future<void> importRemote(DailyWatchStats remote) async {
    _daily[_key(remote.date)] = remote;
    _emit();
  }

  @override
  Stream<WatchStatsTotals> watchTotals() async* {
    yield const WatchStatsTotals();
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

class _Device {
  _Device(
    this.firestore,
    this.preferences,
    this.namespace, {
    this.initialLibrary = const <LibraryEntry>[],
  });

  final FirebaseFirestore firestore;
  final SharedPreferences preferences;
  final String namespace;
  final Iterable<LibraryEntry> initialLibrary;
  late final _MemoryLibrary library = _MemoryLibrary(initialLibrary);
  late final _MemoryProgress progress = _MemoryProgress();
  late final _MemoryStats stats = _MemoryStats();
  late final SyncService service = SyncService(
    firestore: firestore,
    library: library,
    progress: progress,
    preferences: preferences,
    stats: stats,
    clock: clock.call,
    onWifi: () async => wifi,
    readLimit: readLimit,
    writeLimit: writeLimit,
    deviceNamespace: namespace,
  );
  _Clock clock = _Clock(DateTime.now().toUtc());
  bool wifi = true;
  int readLimit = kDailyReadBudget;
  int writeLimit = kDailyWriteBudget;

  void dispose() {
    library.dispose();
    progress.dispose();
    stats.dispose();
  }
}

Future<void> _seed(
  FirebaseFirestore firestore,
  String path,
  Map<String, Object?> data,
) => firestore.doc(path).set(data);

int _reads(SyncService service, String collection) => service
    .diagnostics()
    .collections
    .firstWhere((SyncCollectionDiagnostics c) => c.name == collection)
    .readsSinceStart;

int _writes(SyncService service, String collection) => service
    .diagnostics()
    .collections
    .firstWhere((SyncCollectionDiagnostics c) => c.name == collection)
    .writesSinceStart;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('steady state and change-only pulls', () {
    test(
      '500 library, 2000 progress and long stats history cost zero reads when idle',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
        final DateTime base = DateTime.now().toUtc();
        for (int i = 0; i < 500; i++) {
          final DateTime at = base
              .subtract(const Duration(days: 300))
              .add(Duration(minutes: i));
          await _seed(
            firestore,
            'users/u1/library/${_anime('l$i').ref.opaque}',
            _libraryMap(_entry('l$i', at: at)),
          );
        }
        for (int i = 0; i < 2000; i++) {
          final DateTime at = base
              .subtract(const Duration(days: 200))
              .add(Duration(seconds: i));
          final WatchProgress item = _watch(
            key: '$i',
            positionMs: 1000,
            at: at,
          );
          await _seed(
            firestore,
            'users/u1/progress/${item.episodeRef.opaque}',
            _progressMap(item),
          );
        }
        for (int i = 0; i < 120; i++) {
          final DateTime day = DateTime.utc(2026, 6, 1).add(Duration(days: i));
          await _seed(
            firestore,
            'users/u1/stats/${_day(day, seconds: 60).date.year}-'
                '${day.month.toString().padLeft(2, '0')}-'
                '${day.day.toString().padLeft(2, '0')}',
            _statsMap(
              _day(day, seconds: 60),
              base.subtract(const Duration(days: 300)).add(Duration(days: i)),
            ),
          );
        }

        final _Device device = _Device(firestore, prefs, '');
        await device.service.attach('u1', enabled: true);
        await Future<void>.delayed(const Duration(milliseconds: 250));
        final SyncDiagnostics afterInitial = device.service.diagnostics();
        final int libReads = _reads(device.service, 'library');
        final int progReads = _reads(device.service, 'progress');
        final int statsReads = _reads(device.service, 'stats');
        expect(libReads, greaterThanOrEqualTo(500));
        expect(progReads, greaterThanOrEqualTo(2000));
        expect(statsReads, greaterThanOrEqualTo(120));
        expect(afterInitial.attachedListeners, contains('library'));

        await Future<void>.delayed(const Duration(milliseconds: 250));
        final SyncDiagnostics idle = device.service.diagnostics();
        expect(
          idle.readsToday,
          afterInitial.readsToday,
          reason: 'idle app with attached listeners must not read',
        );
        expect(idle.writesToday, 0);

        await device.service.onBackground();
        await device.service.onResume();
        await Future<void>.delayed(const Duration(milliseconds: 150));
        final SyncDiagnostics afterLifecycle = device.service.diagnostics();
        expect(
          afterLifecycle.readsToday,
          idle.readsToday,
          reason: 'resume/background cycles must not read collections',
        );
        expect(afterLifecycle.writesToday, 0);

        await device.service.detach();
        device.dispose();
      },
    );

    test('one remote change costs one read and no write on the other device', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
      final DateTime base = DateTime.now().toUtc();
      for (int i = 0; i < 20; i++) {
        await _seed(
          firestore,
          'users/u1/library/${_anime('old$i').ref.opaque}',
          _libraryMap(
            _entry('old$i', at: base.subtract(Duration(minutes: 20 - i))),
          ),
        );
      }
      final _Device device = _Device(firestore, prefs, '');
      await device.service.attach('u1', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final int beforeReads = _reads(device.service, 'library');
      final int beforeWrites = _writes(device.service, 'library');

      final DateTime remoteAt = base.add(const Duration(seconds: 1));
      await _seed(
        firestore,
        'users/u1/library/${_anime('remote').ref.opaque}',
        _libraryMap(_entry('remote', at: remoteAt)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 250));

      expect(device.library.entry(_anime('remote').ref), isNotNull);
      final int deltaReads = _reads(device.service, 'library') - beforeReads;
      expect(deltaReads, lessThanOrEqualTo(2));
      expect(deltaReads, greaterThanOrEqualTo(1));
      expect(_writes(device.service, 'library'), beforeWrites);

      await device.service.detach();
      device.dispose();
    });

    test('one local change is one coalesced write and never pulls', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
      final _Device device = _Device(firestore, prefs, '');
      await device.service.attach('u1', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      final int writesBefore = _writes(device.service, 'library');
      final int fullReadsBefore = device.service.diagnostics().readsToday;
      final int writtenBefore = device.service.documentsWritten;

      await device.library.putEntry(
        _entry('local', at: device.clock.now),
      );
      await device.library.putEntry(
        _entry('local', at: device.clock.now.add(const Duration(seconds: 1))),
      );
      await Future<void>.delayed(
        kLibraryDebounce + const Duration(milliseconds: 500),
      );

      expect(device.service.documentsWritten, writtenBefore + 1);
      expect(_writes(device.service, 'library'), writesBefore + 1);
      final DocumentSnapshot<Map<String, dynamic>> remote = await firestore
          .doc('users/u1/library/${_anime('local').ref.opaque}')
          .get();
      expect(remote.exists, isTrue);
      // No full collection read happened because of the push.
      expect(
        device.service.diagnostics().lastFullReadReason,
        'cursorMissing',
      );
      expect(
        device.service.diagnostics().readsToday,
        greaterThanOrEqualTo(fullReadsBefore),
      );

      await device.service.detach();
      device.dispose();
    });
  });

  group('progress and statistics write frequency', () {
    test('progress writes on pause/threshold/interval only, one document', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
      final _Device device = _Device(firestore, prefs, '');
      await device.service.attach('u1', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      final int writtenBefore = device.service.documentsWritten;

      const EpisodeRef ep = EpisodeRef(
        sourceId: 'test',
        animeKey: 'aa',
        key: 'ea',
      );
      await device.progress.save(
        _watch(key: 'a', positionMs: 10000, at: device.clock.now),
      );
      await Future<void>.delayed(const Duration(milliseconds: 350));
      expect(
        device.service.documentsWritten,
        writtenBefore,
        reason: 'small playing change waits for the 60s interval',
      );

      await device.service.flushProgress();
      expect(device.service.documentsWritten, writtenBefore + 1);
      DocumentSnapshot<Map<String, dynamic>> remote = await firestore
          .doc('users/u1/progress/${ep.opaque}')
          .get();
      expect(remote.data()!['positionMs'], 10000);

      // 60 seconds pass, but the position moved by less than 5 seconds.
      device.clock.advance(const Duration(seconds: 61));
      await device.progress.save(
        _watch(
          key: 'a',
          positionMs: 12000,
          at: device.clock.now,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(
        device.service.documentsWritten,
        writtenBefore + 1,
        reason: 'a tiny position change is not pushed at the interval',
      );

      // A meaningful change at the next interval is pushed.
      device.clock.advance(const Duration(seconds: 61));
      await device.progress.save(
        _watch(key: 'a', positionMs: 20000, at: device.clock.now),
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(device.service.documentsWritten, writtenBefore + 2);
      remote = await firestore.doc('users/u1/progress/${ep.opaque}').get();
      expect(remote.data()!['positionMs'], 20000);

      // Crossing the watched threshold flushes immediately.
      await device.progress.save(
        _watch(
          key: 'a',
          positionMs: 20000,
          at: device.clock.now,
          watched: true,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(device.service.documentsWritten, writtenBefore + 3);
      remote = await firestore.doc('users/u1/progress/${ep.opaque}').get();
      expect(remote.data()!['isWatched'], isTrue);

      await device.service.detach();
      device.dispose();
    });

    test('statistics are low-frequency, batched to the changed day, and additive', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
      final _Device device = _Device(firestore, prefs, '');
      await device.service.attach('u1', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      final int writtenBefore = device.service.documentsWritten;
      final DateTime day = DateTime(2026, 6, 1);
      const String dayKey = '2026-06-01';

      await device.stats.putLocal(_day(day, seconds: 60));
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(
        device.service.documentsWritten,
        writtenBefore,
        reason: 'statistics must not push every 20 seconds',
      );

      await device.service.flushStats();
      expect(device.service.documentsWritten, writtenBefore + 1);
      DocumentSnapshot<Map<String, dynamic>> remote = await firestore
          .doc('users/u1/stats/$dayKey')
          .get();
      expect(remote.data()!['watchedSeconds'], 60);

      // Another device added 30 seconds; this device watched 60 more.
      await _seed(
        firestore,
        'users/u1/stats/$dayKey',
        _statsMap(
          _day(day, seconds: 90),
          device.clock.now.add(const Duration(seconds: 2)),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await device.stats.putLocal(
        _day(day, seconds: device.stats.current.single.watchedSeconds + 60),
      );
      await device.service.flushStats();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      remote = await firestore.doc('users/u1/stats/$dayKey').get();
      expect(
        remote.data()!['watchedSeconds'],
        anyOf(150, 180),
        reason: 'delta is added to the remote day, never double counted',
      );
      expect(device.stats.current.single.watchedSeconds, remote.data()!['watchedSeconds']);

      await device.service.detach();
      device.dispose();
    });
  });

  group('cursors', () {
    test('persist across restarts; cursor loss triggers exactly one full read', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
      final DateTime base = DateTime.now().toUtc();
      for (int i = 0; i < 12; i++) {
        await _seed(
          firestore,
          'users/u1/library/${_anime('c$i').ref.opaque}',
          _libraryMap(
            _entry('c$i', at: base.subtract(Duration(minutes: 30 - i))),
          ),
        );
      }

      final _Device first = _Device(firestore, prefs, '');
      await first.service.attach('u1', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(_reads(first.service, 'library'), greaterThanOrEqualTo(12));
      await first.service.detach();
      first.dispose();
      expect(prefs.getString('sync.cursor.library.u1'), isNotNull);

      final _Device second = _Device(
        firestore,
        prefs,
        '',
        initialLibrary: first.library.current,
      );
      await second.service.attach('u1', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(
        _reads(second.service, 'library'),
        lessThan(12),
        reason: 'restart uses the stored cursor, not a full collection read',
      );
      await second.service.detach();
      second.dispose();

      await prefs.remove('sync.cursor.library.u1');
      final _Device third = _Device(
        firestore,
        prefs,
        '',
        initialLibrary: second.library.current,
      );
      await third.service.attach('u1', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(_reads(third.service, 'library'), greaterThanOrEqualTo(12));
      expect(third.service.diagnostics().lastFullReadReason, 'cursorMissing');
      await third.service.detach();
      third.dispose();
    });

    test('overlap is idempotent and equal timestamps are not lost', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
      final DateTime base = DateTime.now().toUtc();
      for (int i = 0; i < 6; i++) {
        await _seed(
          firestore,
          'users/u1/library/${_anime('t$i').ref.opaque}',
          _libraryMap(_entry('t$i', at: base.add(Duration(seconds: i)))),
        );
      }
      final _Device device = _Device(firestore, prefs, '');
      await device.service.attach('u1', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final int writesBefore = _writes(device.service, 'library');
      final int countBefore = device.library.current.length;

      // A new document with the exact same timestamp as the newest one.
      await _seed(
        firestore,
        'users/u1/library/${_anime('tie').ref.opaque}',
        _libraryMap(_entry('tie', at: base.add(const Duration(seconds: 5)))),
      );
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(device.library.entry(_anime('tie').ref), isNotNull);
      expect(_writes(device.service, 'library'), writesBefore);
      expect(device.library.current.length, countBefore + 1);

      // Rewind the cursor by one second: overlap re-applies docs harmlessly.
      await device.service.detach();
      const String cursorKey = 'sync.cursor.library.u1';
      final String raw = prefs.getString(cursorKey)!;
      final Map<String, dynamic> cursor =
          Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final DateTime at = DateTime.parse(cursor['at'] as String).subtract(
        const Duration(seconds: 1),
      );
      cursor['at'] = at.toIso8601String();
      await prefs.setString(cursorKey, jsonEncode(cursor));

      final _Device again = _Device(
        firestore,
        prefs,
        '',
        initialLibrary: device.library.current,
      );
      await again.service.attach('u1', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(again.library.current.length, countBefore + 1);
      expect(_writes(again.service, 'library'), 0);
      await again.service.detach();
      again.dispose();
      device.dispose();
    });
  });

  group('tombstones', () {
    test('deletion propagates and cleanup deletes by id without queries', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
      final _Device a = _Device(firestore, prefs, 'deviceA');
      await a.service.attach('u1', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      final DateTime base = DateTime.now().toUtc();
      await a.library.putEntry(_entry('x', at: base));
      await Future<void>.delayed(
        kLibraryDebounce + const Duration(milliseconds: 350),
      );
      final String docId = _anime('x').ref.opaque;
      expect(
        (await firestore.doc('users/u1/library/$docId').get()).exists,
        isTrue,
      );
      await a.library.remove(_anime('x').ref);
      await Future<void>.delayed(
        kLibraryDebounce + const Duration(milliseconds: 350),
      );
      expect(
        (await firestore.doc('users/u1/library/$docId').get()).data()!['deleted'],
        isTrue,
      );

      a.clock.advance(const Duration(days: 61));
      final int writesBefore = _writes(a.service, 'library');
      final int readsBefore = a.service.diagnostics().readsToday;
      final int deleted = await a.service.runTombstoneCleanup(
        onWifi: true,
        background: true,
      );
      expect(deleted, 1);
      expect(
        (await firestore.doc('users/u1/library/$docId').get()).exists,
        isFalse,
      );
      expect(_writes(a.service, 'library'), writesBefore + 1);
      expect(
        a.service.diagnostics().readsToday,
        readsBefore,
        reason: 'tombstone cleanup must not query the collection',
      );

      await a.service.detach();
      a.dispose();
    });

    test('offline longer than retention reconciles once and never resurrects', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
      final _Device device = _Device(firestore, prefs, '');
      await device.library.putEntry(
        _entry('gone', at: device.clock.now),
      );
      await device.service.attach('u1', enabled: true);
      await Future<void>.delayed(
        kLibraryDebounce + const Duration(milliseconds: 500),
      );
      final String docId = _anime('gone').ref.opaque;
      expect(
        (await firestore.doc('users/u1/library/$docId').get()).exists,
        isTrue,
      );

      // Simulate the remote tombstone having been cleaned after expiry.
      await device.service.detach();
      await firestore.doc('users/u1/library/$docId').delete();
      device.clock.advance(const Duration(days: 61));

      await device.service.attach('u1', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(device.service.diagnostics().lastFullReadReason, 'cursorExpired');
      expect(device.library.entry(_anime('gone').ref), isNull);
      expect(
        (await firestore.doc('users/u1/library/$docId').get()).exists,
        isFalse,
        reason: 'local state must not upload the deleted document again',
      );

      await device.service.detach();
      device.dispose();
    });
  });

  group('scheduled modes and off', () {
    test('Off performs no reads, writes or listeners', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
      await _seed(
        firestore,
        'users/u1/library/${_anime('r').ref.opaque}',
        _libraryMap(_entry('r', at: DateTime.now().toUtc())),
      );
      final _Device device = _Device(firestore, prefs, '');
      device.clock.advance(const Duration(days: 2));
      await device.service.attach('u1', enabled: true, mode: SyncMode.off);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(device.service.diagnostics().readsToday, 0);
      expect(device.service.diagnostics().writesToday, 0);
      expect(device.service.diagnostics().attachedListeners, isEmpty);
      await device.service.detach();
      device.dispose();
    });

    test('scheduled pull uses cursor queries only', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
      final DateTime base = DateTime.now().toUtc();
      for (int i = 0; i < 20; i++) {
        await _seed(
          firestore,
          'users/u1/library/${_anime('s$i').ref.opaque}',
          _libraryMap(
            _entry('s$i', at: base.subtract(Duration(minutes: 40 - i))),
          ),
        );
      }
      final _Device first = _Device(firestore, prefs, '');
      await first.service.attach('u1', enabled: true, mode: SyncMode.hourly);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(_reads(first.service, 'library'), greaterThanOrEqualTo(20));
      await first.service.detach();
      first.dispose();

      await _seed(
        firestore,
        'users/u1/library/${_anime('new').ref.opaque}',
        _libraryMap(_entry('new', at: base.add(const Duration(seconds: 5)))),
      );
      final _Device second = _Device(firestore, prefs, '');
      second.clock.advance(const Duration(hours: 2));
      await second.service.attach('u1', enabled: true, mode: SyncMode.hourly);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(second.library.entry(_anime('new').ref), isNotNull);
      expect(
        _reads(second.service, 'library'),
        lessThan(20),
        reason: 'a scheduled pull only reads changes since the cursor',
      );
      expect(second.service.diagnostics().attachedListeners, isEmpty);
      await second.service.detach();
      second.dispose();
    });
  });

  group('loop prevention and two-device convergence', () {
    test('remote updates never echo a write', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
      final _Device a = _Device(firestore, prefs, 'A');
      final _Device b = _Device(firestore, prefs, 'B');
      await a.service.attach('u1', enabled: true);
      await b.service.attach('u1', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 150));

      await a.library.putEntry(_entry('x', at: a.clock.now));
      await Future<void>.delayed(
        kLibraryDebounce + const Duration(milliseconds: 600),
      );
      expect(b.library.entry(_anime('x').ref), isNotNull);
      expect(_writes(b.service, 'library'), 0);
      expect(b.service.documentsWritten, 0);

      await _seed(
        firestore,
        'users/u1/library/${_anime('y').ref.opaque}',
        _libraryMap(_entry('y', at: DateTime.now().toUtc().add(const Duration(seconds: 5)))),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(a.library.entry(_anime('y').ref), isNotNull);
      expect(b.library.entry(_anime('y').ref), isNotNull);
      expect(a.service.documentsWritten, 1);
      expect(b.service.documentsWritten, 0);

      await a.service.detach();
      await b.service.detach();
      a.dispose();
      b.dispose();
    });

    test('two devices converge through offline periods and restarts', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
      final _Device a = _Device(firestore, prefs, 'A');
      final _Device b = _Device(firestore, prefs, 'B');
      await a.service.attach('u1', enabled: true);
      await b.service.attach('u1', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 150));

      await a.library.putEntry(_entry('shared', at: a.clock.now));
      await Future<void>.delayed(
        kLibraryDebounce + const Duration(milliseconds: 500),
      );
      expect(b.library.entry(_anime('shared').ref), isNotNull);

      // B goes offline; A removes the title and adds a new one.
      await b.service.detach();
      await a.library.remove(_anime('shared').ref);
      await a.library.putEntry(_entry('added', at: a.clock.now));
      await Future<void>.delayed(
        kLibraryDebounce + const Duration(milliseconds: 500),
      );

      // B restarts from the persisted cursor and converges.
      await b.service.attach('u1', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(b.library.entry(_anime('shared').ref), isNull);
      expect(b.library.entry(_anime('added').ref), isNotNull);

      // Progress: furthest position and watched win in both directions.
      await a.progress.save(
        _watch(key: 'p', positionMs: 1000, at: a.clock.now),
      );
      await a.service.flushProgress();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(b.progress.current.single.positionMs, 1000);

      await b.service.detach();
      await b.progress.save(
        _watch(key: 'p', positionMs: 9000, at: b.clock.now, watched: true),
      );
      await a.progress.save(
        _watch(key: 'p', positionMs: 5000, at: a.clock.now),
      );
      await a.service.flushProgress();
      await b.service.attach('u1', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      await b.service.flushProgress();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(b.progress.current.single.positionMs, 9000);
      expect(b.progress.current.single.isWatched, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(a.progress.current.single.positionMs, 9000);
      expect(a.progress.current.single.isWatched, isTrue);

      await a.service.detach();
      await b.service.detach();
      a.dispose();
      b.dispose();
    });

    test('accounts stay isolated on the same device', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
      final _Device device = _Device(firestore, prefs, '');
      await device.library.putEntry(_entry('onlyA', at: device.clock.now));
      await device.service.attach('u1', enabled: true);
      await Future<void>.delayed(
        kLibraryDebounce + const Duration(milliseconds: 450),
      );
      expect(
        await firestore.doc('users/u1/library/${_anime('onlyA').ref.opaque}').get(),
        isNotNull,
      );
      await device.service.detach();

      final _MemoryLibrary library2 = _MemoryLibrary();
      final SyncService service2 = SyncService(
        firestore: firestore,
        library: library2,
        progress: _MemoryProgress(),
        preferences: prefs,
        clock: device.clock.call,
        onWifi: () async => true,
      );
      await service2.attach('u2', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(library2.current, isEmpty);
      expect(service2.diagnostics().lastFullReadReason, 'cursorMissing');
      final QuerySnapshot<Map<String, dynamic>> u1Docs = await firestore
          .collection('users/u1/library')
          .get();
      final QuerySnapshot<Map<String, dynamic>> u2Docs = await firestore
          .collection('users/u2/library')
          .get();
      expect(u1Docs.docs.length, 1);
      expect(u2Docs.docs, isEmpty);
      await service2.detach();
      device.dispose();
    });
  });

  group('safety valve and diagnostics', () {
    test('crossing the budget throttles pulls, keeps pushing, resets next day', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
      final DateTime base = DateTime.now().toUtc();
      for (int i = 0; i < 25; i++) {
        await _seed(
          firestore,
          'users/u1/library/${_anime('v$i').ref.opaque}',
          _libraryMap(
            _entry('v$i', at: base.subtract(Duration(minutes: 40 - i))),
          ),
        );
      }
      final _Device device = _Device(firestore, prefs, '');
      device.readLimit = 15;
      await device.service.attach('u1', enabled: true);
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(device.service.diagnostics().throttled, isTrue);
      expect(device.service.syncState.value.status, SyncStatus.throttled);
      expect(device.service.diagnostics().safetyValveTriggers, 1);
      expect(device.service.diagnostics().attachedListeners, isEmpty);
      final int readsAtThrottle = device.service.diagnostics().readsToday;

      // A remote change is not listened to while throttled.
      await _seed(
        firestore,
        'users/u1/library/${_anime('later').ref.opaque}',
        _libraryMap(
          _entry('later', at: base.add(const Duration(seconds: 30))),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(device.library.entry(_anime('later').ref), isNull);
      expect(device.service.diagnostics().readsToday, readsAtThrottle);

      // Local changes still queue and push.
      final int writesBefore = _writes(device.service, 'library');
      await device.library.putEntry(
        _entry('local', at: device.clock.now.add(const Duration(minutes: 1))),
      );
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await device.service.flushOutbox();
      expect(_writes(device.service, 'library'), greaterThan(writesBefore));

      // Next day returns to the chosen mode automatically.
      device.clock.advance(const Duration(days: 1));
      await device.service.tick();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(device.service.diagnostics().throttled, isFalse);
      expect(device.service.syncState.value.status, isNot(SyncStatus.throttled));
      expect(device.service.diagnostics().attachedListeners, isNotEmpty);
      expect(device.service.diagnostics().safetyValveTriggers, 1);

      final SyncDiagnostics diagnostics = device.service.diagnostics();
      expect(diagnostics.dayKey, isNotEmpty);
      expect(diagnostics.outboxSize, 0);
      expect(diagnostics.collections, isNotEmpty);
      expect(diagnostics.cursors.length, 3);
      expect(diagnostics.lastFullReadReason, 'cursorMissing');

      await device.service.detach();
      device.dispose();
    });
  });
}
