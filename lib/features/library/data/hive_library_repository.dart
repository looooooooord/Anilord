import 'dart:async';

import 'package:hive_ce/hive.dart';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/library_repository.dart';
import 'package:anilord/features/privacy/domain/incognito.dart';
import 'package:anilord/features/library/domain/library_section.dart';

Map<String, Object?> _asMap(Object? value) => value is Map
    ? value.map<String, Object?>(
        (Object? key, Object? value) =>
            MapEntry<String, Object?>(key.toString(), value),
      )
    : const <String, Object?>{};

/// Stores library entries in one Hive box, keyed by the title handle, and
/// keeps a live list so the interface rerenders on every change.
class HiveLibraryRepository implements LibraryRepository {
  HiveLibraryRepository(this._box) {
    _entries = _read();
    _listen();
  }

  final Box<dynamic> _box;

  final StreamController<List<LibraryEntry>> _changes =
      StreamController<List<LibraryEntry>>.broadcast();

  StreamSubscription<BoxEvent>? _watch;
  List<LibraryEntry> _entries = const <LibraryEntry>[];
  bool _closed = false;

  @override
  Stream<List<LibraryEntry>> watchAll() async* {
    yield _entries;
    yield* _changes.stream;
  }

  @override
  LibraryEntry? entry(AnimeRef animeRef) {
    final Object? value = _box.get(animeRef.opaque);
    if (value is! Map) return null;
    return LibraryEntry.fromJson(_asMap(value));
  }

  @override
  Future<void> add(AnimeSummary anime, LibrarySection section) async {
    final LibraryEntry? existing = entry(anime.ref);
    final DateTime now = DateTime.now();
    final LibraryEntry saved = LibraryEntry(
      animeRef: anime.ref,
      snapshot: anime,
      section: section,
      addedAt: existing?.addedAt ?? now,
      updatedAt: now,
    );
    await _box.put(anime.ref.opaque, saved.toJson());
    _emit();
  }

  @override
  Future<void> move(AnimeRef animeRef, LibrarySection section) async {
    final LibraryEntry? existing = entry(animeRef);
    if (existing == null) return;
    await _box.put(
      animeRef.opaque,
      existing.copyWith(section: section, updatedAt: DateTime.now()).toJson(),
    );
    _emit();
  }

  @override
  Future<void> remove(AnimeRef animeRef) async {
    await _box.delete(animeRef.opaque);
    _emit();
  }

  @override
  Future<void> importRemote(LibraryEntry entry) async {
    await _box.put(entry.animeRef.opaque, entry.toJson());
    _emit();
  }

  @override
  Future<void> refreshSnapshot(AnimeSummary anime) async {
    final LibraryEntry? existing = entry(anime.ref);
    if (existing == null || existing.snapshot == anime) return;
    await _box.put(
      anime.ref.opaque,
      existing.copyWith(snapshot: anime).toJson(),
    );
    _emit();
  }

  @override
  Future<void> markWatching(AnimeSummary anime) async {
    // The move to «أُشاهده» is a side effect of watching, so incognito stops
    // it; adding a title by hand still works.
    if (HistoryRecorder.blocked()) return;
    await add(anime, LibrarySection.watching);
  }

  void _listen() {
    _watch?.cancel();
    if (_closed) return;
    _watch = _box.watch().listen(
      (BoxEvent _) => _emit(),
      onDone: _listen,
    );
  }

  void _emit() {
    if (_closed) return;
    _entries = _read();
    if (_changes.hasListener) _changes.add(_entries);
  }

  List<LibraryEntry> _read() {
    final List<LibraryEntry> entries = <LibraryEntry>[
      for (final Object? value in _box.values)
        if (value is Map) LibraryEntry.fromJson(_asMap(value)),
    ];
    entries.sort(
      (LibraryEntry a, LibraryEntry b) => b.updatedAt.compareTo(a.updatedAt),
    );
    return entries;
  }

  void dispose() {
    _closed = true;
    _watch?.cancel();
    _changes.close();
  }
}
