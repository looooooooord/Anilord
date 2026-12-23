import 'dart:async';

import 'package:anilord/core/sources/support/title_normalization.dart';
import 'package:anilord/features/library/domain/library_list.dart';
import 'package:hive_ce/hive.dart';

class HiveLibraryListRepository {
  HiveLibraryListRepository(this._box);

  final Box<dynamic> _box;

  Stream<List<LibraryList>> watchAll() async* {
    yield _readAll();
    await for (final _ in _box.watch()) {
      yield _readAll();
    }
  }

  List<LibraryList> _readAll() {
    final List<LibraryList> result = <LibraryList>[];
    for (final Object? value in _box.values) {
      if (value is Map) {
        try {
          result.add(
            LibraryList.fromJson(value.cast<String, Object?>()),
          );
        } on Object {
          // Skip malformed entries.
        }
      }
    }
    result.sort((LibraryList a, LibraryList b) => b.updatedAt.compareTo(a.updatedAt));
    return result;
  }

  Future<LibraryList> create(String rawName) async {
    final String name = rawName.trim();
    if (name.isEmpty) throw ArgumentError('empty name');
    if (name.length > LibraryListLimits.maxNameLength) {
      throw ArgumentError('name too long');
    }
    final List<LibraryList> existing = _readAll();
    if (existing.length >= LibraryListLimits.maxLists) {
      throw StateError('list limit');
    }
    final String key = foldTitle(name);
    final bool duplicate = existing.any(
      (LibraryList list) => foldTitle(list.name) == key,
    );
    if (duplicate) throw StateError('duplicate name');

    final String id = DateTime.now().microsecondsSinceEpoch.toString();
    final LibraryList list = LibraryList(
      id: id,
      name: name,
      animeRefs: const <String>[],
      updatedAt: DateTime.now().toUtc(),
    );
    await _box.put(id, list.toJson());
    return list;
  }

  Future<void> rename(String id, String rawName) async {
    final String name = rawName.trim();
    if (name.isEmpty) throw ArgumentError('empty name');
    final LibraryList? current = _byId(id);
    if (current == null) return;
    final List<LibraryList> others = _readAll()
        .where((LibraryList list) => list.id != id)
        .toList();
    final String key = foldTitle(name);
    if (others.any((LibraryList list) => foldTitle(list.name) == key)) {
      throw StateError('duplicate name');
    }
    final LibraryList updated = current.copyWith(
      name: name,
      updatedAt: DateTime.now().toUtc(),
    );
    await _box.put(id, updated.toJson());
  }

  Future<void> delete(String id) async {
    await _box.delete(id);
  }

  Future<void> addWork(String listId, String animeRef) async {
    final LibraryList? current = _byId(listId);
    if (current == null) return;
    if (current.animeRefs.contains(animeRef)) return;
    if (current.animeRefs.length >= LibraryListLimits.maxWorksPerList) {
      throw StateError('work limit');
    }
    final List<String> next = <String>[...current.animeRefs, animeRef];
    final LibraryList updated = current.copyWith(
      animeRefs: next,
      updatedAt: DateTime.now().toUtc(),
    );
    await _box.put(listId, updated.toJson());
  }

  Future<void> removeWork(String listId, String animeRef) async {
    final LibraryList? current = _byId(listId);
    if (current == null) return;
    final List<String> next = <String>[
      for (final String ref in current.animeRefs)
        if (ref != animeRef) ref,
    ];
    final LibraryList updated = current.copyWith(
      animeRefs: next,
      updatedAt: DateTime.now().toUtc(),
    );
    await _box.put(listId, updated.toJson());
  }

  LibraryList? _byId(String id) {
    final Object? value = _box.get(id);
    if (value is Map) {
      try {
        return LibraryList.fromJson(value.cast<String, Object?>());
      } on Object {
        return null;
      }
    }
    return null;
  }

  void dispose() {}
}
DART
echo done