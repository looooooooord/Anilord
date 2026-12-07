import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/library_repository.dart';
import 'package:anilord/features/library/domain/library_section.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/sync/data/sync_service.dart';
import 'package:anilord/features/sync/domain/sync_rules.dart';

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

/// A stream that answers the current list on listen, like the Hive store, and
/// then every later change.
class _MemoryLibrary implements LibraryRepository {
  _MemoryLibrary(Iterable<LibraryEntry> entries) {
    for (final LibraryEntry entry in entries) {
      _entries[entry.animeRef.opaque] = entry;
    }
  }

  final Map<String, LibraryEntry> _entries = <String, LibraryEntry>{};
  final StreamController<List<LibraryEntry>> _changes =
      StreamController<List<LibraryEntry>>.broadcast();

  List<LibraryEntry> get current => _entries.values.toList(growable: false);

  void touch() => _changes.add(current);

  @override
  Stream<List<LibraryEntry>> watchAll() async* {
    yield current;
    yield* _changes.stream;
  }

  @override
  LibraryEntry? entry(AnimeRef animeRef) => _entries[animeRef.opaque];

  Future<void> _put(LibraryEntry entry) async {
    _entries[entry.animeRef.opaque] = entry;
    touch();
  }

  @override
  Future<void> add(AnimeSummary anime, LibrarySection section) => _put(
    LibraryEntry(
      animeRef: anime.ref,
      snapshot: anime,
      section: section,
      addedAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ),
  );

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
    touch();
  }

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
  Future<void> importRemote(LibraryEntry entry) => _put(entry);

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

  void touch() => _changes.add(current);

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
    touch();
  }

  @override
  Future<void> importRemote(WatchProgress progress) => save(progress);

  @override
  Future<void> markWatched(EpisodeRef episodeRef) async {
    final WatchProgress? item = _items[episodeRef.opaque];
    if (item == null) return;
    await save(item.copyWith(isWatched: true));
  }

  @override
  Future<void> markUnwatched(EpisodeRef episodeRef) async {
    final WatchProgress? item = _items[episodeRef.opaque];
    if (item == null) return;
    await save(item.copyWith(isWatched: false));
  }

  void dispose() => _changes.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MemoryLibrary library;
  late _MemoryProgress progress;
  late SyncService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final DateTime now = DateTime.utc(2026, 1, 1, 12);
    library = _MemoryLibrary(<LibraryEntry>[
      _entry('a', at: now),
      _entry('b', at: now),
    ]);
    progress = _MemoryProgress();
    service = SyncService(
      firestore: FakeFirebaseFirestore(),
      library: library,
      progress: progress,
      preferences: await SharedPreferences.getInstance(),
    );
  });

  tearDown(() async {
    await service.detach();
    library.dispose();
    progress.dispose();
  });

  test('a launch that finds nothing new writes nothing', () async {
    await service.attach('u1', enabled: true);
    final int firstPass = service.documentsWritten;
    expect(firstPass, 2, reason: 'the first pass uploads the two entries');

    await service.detach();
    await service.attach('u1', enabled: true);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(
      service.documentsWritten,
      firstPass,
      reason: 'the second launch found the same documents on the account',
    );
  });

  test('a local stream that repeats itself writes nothing', () async {
    await service.attach('u1', enabled: true);
    final int baseline = service.documentsWritten;

    library.touch();
    progress.touch();
    await Future<void>.delayed(
      kLibraryDebounce + const Duration(milliseconds: 400),
    );

    expect(service.documentsWritten, baseline);
  });

  test('only the changed document is sent', () async {
    await service.attach('u1', enabled: true);
    final int baseline = service.documentsWritten;

    await library.add(_anime('c'), LibrarySection.watching);
    await Future<void>.delayed(
      kLibraryDebounce + const Duration(milliseconds: 400),
    );

    expect(service.documentsWritten, baseline + 1);
  });

  test('a removal travels as one tombstone', () async {
    await service.attach('u1', enabled: true);
    final int baseline = service.documentsWritten;

    await library.remove(_anime('b').ref);
    await Future<void>.delayed(
      kLibraryDebounce + const Duration(milliseconds: 400),
    );

    expect(service.documentsWritten, baseline + 1);
  });

  test('the inspector reports the listener, pulls and pushes', () async {
    await service.attach('u1', enabled: true);
    final Map<String, SyncCollectionInfo> info = service.inspectorSnapshot();
    expect(service.isAllowed, isTrue);
    expect(info['library']!.listener, 'attached');
    expect(info['library']!.lastPushAt, isNotNull);
    expect(info['settings']!.lastPullAt, isNotNull);
  });

  test('a removal on one device removes the item on the other in seconds',
      () async {
    final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final _MemoryLibrary libraryA = _MemoryLibrary(<LibraryEntry>[
      _entry('a', at: DateTime.utc(2026, 1, 1)),
      _entry('b', at: DateTime.utc(2026, 1, 1)),
    ]);
    final _MemoryLibrary libraryB = _MemoryLibrary(<LibraryEntry>[]);
    final _MemoryProgress progressA = _MemoryProgress();
    final _MemoryProgress progressB = _MemoryProgress();
    final SyncService a = SyncService(
      firestore: firestore,
      library: libraryA,
      progress: progressA,
      preferences: prefs,
    );
    final SyncService b = SyncService(
      firestore: firestore,
      library: libraryB,
      progress: progressB,
      preferences: prefs,
    );
    addTearDown(() async {
      await a.detach();
      await b.detach();
      libraryA.dispose();
      libraryB.dispose();
      progressA.dispose();
      progressB.dispose();
    });

    await a.attach('u2', enabled: true);
    await b.attach('u2', enabled: true);
    expect(libraryB.entry(_anime('b').ref), isNotNull);

    await libraryA.remove(_anime('b').ref);
    // Debounce on A, a server round trip, then the listener on B.
    await Future<void>.delayed(const Duration(seconds: 3));

    expect(
      libraryB.entry(_anime('b').ref),
      isNull,
      reason: 'the tombstone reached the second device and the live store',
    );
    expect(libraryB.entry(_anime('a').ref), isNotNull);
  });
}
