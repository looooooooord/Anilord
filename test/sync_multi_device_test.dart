import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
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

/// Waits until [condition] is true or fails after [timeout].
Future<void> _waitFor(
  String reason,
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 8),
}) async {
  final DateTime deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out: $reason');
    }
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }
}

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

  @override
  Future<void> add(AnimeSummary anime, LibrarySection section) async {
    final DateTime now = DateTime.now();
    _entries[anime.ref.opaque] = LibraryEntry(
      animeRef: anime.ref,
      snapshot: anime,
      section: section,
      addedAt: now,
      updatedAt: now,
    );
    _emit();
  }

  @override
  Future<void> move(AnimeRef animeRef, LibrarySection section) async {
    final LibraryEntry? existing = _entries[animeRef.opaque];
    if (existing == null) return;
    _entries[animeRef.opaque] =
        existing.copyWith(section: section, updatedAt: DateTime.now());
    _emit();
  }

  @override
  Future<void> remove(AnimeRef animeRef) async {
    _entries.remove(animeRef.opaque);
    _emit();
  }

  @override
  Future<void> importRemote(LibraryEntry entry) async {
    _entries[entry.animeRef.opaque] = entry;
    _emit();
  }

  @override
  Future<void> refreshSnapshot(AnimeSummary anime) async {
    final LibraryEntry? existing = _entries[anime.ref.opaque];
    if (existing == null) return;
    _entries[anime.ref.opaque] =
        existing.copyWith(snapshot: anime, updatedAt: DateTime.now());
    _emit();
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
  WatchProgress? continueEpisode(AnimeRef animeRef, {int? totalEpisodes}) {
    final List<WatchProgress> items = progressFor(animeRef);
    return items.isEmpty ? null : items.first;
  }

  @override
  Future<void> save(WatchProgress progress) async {
    _items[progress.episodeRef.opaque] = progress;
    _emit();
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

  late SharedPreferences preferences;
  late FakeFirebaseFirestore firestore;
  late _MemoryLibrary libraryA;
  late _MemoryLibrary libraryB;
  late _MemoryProgress progressA;
  late _MemoryProgress progressB;
  late SyncService a;
  late SyncService b;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    preferences = await SharedPreferences.getInstance();
    firestore = FakeFirebaseFirestore();
    libraryA = _MemoryLibrary(<LibraryEntry>[
      _entry('a', at: DateTime.utc(2026, 1, 1, 10)),
    ]);
    libraryB = _MemoryLibrary();
    progressA = _MemoryProgress();
    progressB = _MemoryProgress();
    a = SyncService(
      firestore: firestore,
      library: libraryA,
      progress: progressA,
      preferences: preferences,
    );
    b = SyncService(
      firestore: firestore,
      library: libraryB,
      progress: progressB,
      preferences: preferences,
    );
  });

  tearDown(() async {
    await a.detach();
    await b.detach();
    libraryA.dispose();
    libraryB.dispose();
    progressA.dispose();
    progressB.dispose();
  });

  test('a title added on one device appears on the other', () async {
    await a.attach('u1', enabled: true);
    await b.attach('u1', enabled: true);

    await libraryA.add(_anime('b'), LibrarySection.later);

    await _waitFor(
      'the second device shows the new title',
      () => libraryB.entry(_anime('b').ref) != null,
    );
    expect(libraryB.entry(_anime('b').ref)!.section, LibrarySection.later);
  });

  test('a section change made on one device reaches the other', () async {
    await a.attach('u1', enabled: true);
    await b.attach('u1', enabled: true);
    await _waitFor(
      'the first title arrives',
      () => libraryB.entry(_anime('a').ref) != null,
    );

    await libraryA.move(_anime('a').ref, LibrarySection.completed);

    await _waitFor(
      'the second device sees the new section',
      () => libraryB.entry(_anime('a').ref)!.section ==
          LibrarySection.completed,
    );
  });

  test('a device that was away catches up when it attaches again', () async {
    await a.attach('u1', enabled: true);
    await libraryA.add(_anime('c'), LibrarySection.soon);
    // Let the write reach the server while the second device is detached.
    await Future<void>.delayed(const Duration(milliseconds: 600));

    await b.attach('u1', enabled: true);

    await _waitFor(
      'the late device receives the offline change',
      () => libraryB.entry(_anime('c').ref) != null,
    );
  });

  test('an empty device never deletes the account data', () async {
    await a.attach('u1', enabled: true);
    await Future<void>.delayed(const Duration(milliseconds: 300));

    final int before = a.documentsWritten;
    await b.attach('u1', enabled: true);
    expect(
      b.documentsWritten,
      0,
      reason: 'an empty local store has nothing new to push',
    );
    expect(before, greaterThan(0));
    await _waitFor(
      'the empty device imports the account library',
      () => libraryB.entry(_anime('a').ref) != null,
    );
  });

  test('a switch to another account reads and writes nothing of the first',
      () async {
    await a.attach('u1', enabled: true);
    await libraryA.add(_anime('d'), LibrarySection.watching);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await a.detach();

    final _MemoryLibrary libraryC = _MemoryLibrary();
    final _MemoryProgress progressC = _MemoryProgress();
    final SyncService c = SyncService(
      firestore: firestore,
      library: libraryC,
      progress: progressC,
      preferences: preferences,
    );
    addTearDown(() async {
      await c.detach();
      libraryC.dispose();
      progressC.dispose();
    });

    await c.attach('u2', enabled: true);
    await Future<void>.delayed(const Duration(milliseconds: 600));

    expect(libraryC.entry(_anime('a').ref), isNull);
    expect(libraryC.entry(_anime('d').ref), isNull);
    final QuerySnapshot<Map<String, dynamic>> other =
        await firestore.collection('users/u2/library').get();
    expect(other.docs, isEmpty);
  });

  test('a local setting that never uploaded is pushed on the first attach',
      () async {
    await preferences.setString('appearance.themeMode', 'dark');

    final SyncService service = SyncService(
      firestore: firestore,
      library: _MemoryLibrary(),
      progress: _MemoryProgress(),
      preferences: preferences,
    );
    addTearDown(service.detach);
    await service.attach('u3', enabled: true);
    await Future<void>.delayed(const Duration(milliseconds: 300));

    final DocumentSnapshot<Map<String, dynamic>> settings =
        await firestore.doc('users/u3/settings/app').get();
    expect(settings.exists, isTrue);
    final Map<String, dynamic> values =
        (settings.data()!['values'] as Map).cast<String, dynamic>();
    expect(values['appearance.themeMode'], 'dark');
  });

  test('the account settings win over the local defaults on a new device',
      () async {
    await firestore.doc('users/u4/settings/app').set(<String, Object?>{
      'values': <String, Object?>{'appearance.themeMode': 'light'},
      'schemaVersion': 1,
    }, SetOptions(merge: true));
    await preferences.setString('appearance.themeMode', 'dark');

    final SyncService service = SyncService(
      firestore: firestore,
      library: _MemoryLibrary(),
      progress: _MemoryProgress(),
      preferences: preferences,
    );
    addTearDown(service.detach);
    await service.attach('u4', enabled: true);

    expect(preferences.getString('appearance.themeMode'), 'light');
  });

  test('a title removed and added again survives on the other device',
      () async {
    await a.attach('u1', enabled: true);
    await b.attach('u1', enabled: true);
    await _waitFor(
      'the first title arrives',
      () => libraryB.entry(_anime('a').ref) != null,
    );

    await libraryA.remove(_anime('a').ref);
    await _waitFor(
      'the removal reaches the other device',
      () => libraryB.entry(_anime('a').ref) == null,
    );

    // A merge write keeps every field the document already had; without an
    // explicit `deleted: false` the old tombstone would outlive the new entry.
    await libraryA.add(_anime('a'), LibrarySection.later);
    await _waitFor(
      'the re-added title arrives',
      () => libraryB.entry(_anime('a').ref) != null,
    );
    expect(libraryB.entry(_anime('a').ref)!.section, LibrarySection.later);
  });

  test('a write parked while offline uploads and reaches the other device',
      () async {
    // Exactly what the outbox holds after a batch fails on a dead link.
    final Map<String, Object?> payload = <String, Object?>{
      'animeRef': _anime('e').ref.toJson(),
      'snapshot': _anime('e').toJson(),
      'section': 'later',
      'addedAt': DateTime.utc(2026, 1, 2).toIso8601String(),
      'updatedAt': DateTime.utc(2026, 1, 2).toIso8601String(),
      'schemaVersion': 1,
      'deleted': false,
    };
    await preferences.setString(
      'sync_outbox',
      jsonEncode(<Object?>[
        <String, Object?>{
          'collection': 'library',
          'id': _anime('e').ref.opaque,
          'data': payload,
        },
      ]),
    );

    await a.attach('u1', enabled: true);
    await b.attach('u1', enabled: true);

    await _waitFor(
      'the parked write reaches the other device',
      () => libraryB.entry(_anime('e').ref) != null,
    );
    expect(a.pendingWriteCount, 0);
  });
}
