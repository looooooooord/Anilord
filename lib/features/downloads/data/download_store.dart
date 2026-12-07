import 'dart:async';
import 'dart:io';

import 'package:hive_ce/hive.dart';

import 'package:anilord/features/downloads/domain/download_item.dart';

Map<String, Object?> _asMap(Object? value) => value is Map
    ? value.map<String, Object?>(
        (Object? key, Object? value) =>
            MapEntry<String, Object?>(key.toString(), value),
      )
    : const <String, Object?>{};

/// Persists every download in one Hive box and keeps a live list for the
/// interface. Files live beside the box under a neutral root folder.
class DownloadStore {
  DownloadStore(this._box, this.root, {this.scope = ''}) {
    _items = _read();
    _watch = _box.watch().listen((BoxEvent event) => _reloadFromBox());
  }

  final Box<dynamic> _box;

  /// The signed-in account. A task belongs to exactly one account, and the
  /// list this store publishes never contains another account's work: the
  /// rows stay on disk for when that account comes back.
  final String scope;

  /// `<app files>/downloads`, holding one neutral folder per episode.
  final Directory root;

  final StreamController<List<DownloadItem>> _changes =
      StreamController<List<DownloadItem>>.broadcast();

  StreamSubscription<BoxEvent>? _watch;
  List<DownloadItem> _items = const <DownloadItem>[];
  bool _closed = false;

  List<DownloadItem> get items => _items;

  Stream<List<DownloadItem>> watch() async* {
    yield _items;
    yield* _changes.stream;
  }

  List<DownloadItem> _read() {
    final List<DownloadItem> result = <DownloadItem>[];
    for (final Object? value in _box.values) {
      if (value is! Map) continue;
      try {
        final DownloadItem item = DownloadItem.fromJson(_asMap(value));
        // A row written before the scope existed belongs to whoever is here
        // now; it is adopted the first time it is read.
        if (item.accountScope.isEmpty) {
          result.add(item.copyWith(accountScope: scope));
          continue;
        }
        if (item.accountScope != scope) continue;
        result.add(item);
      } on Object {
        // A damaged entry is skipped rather than breaking the page.
      }
    }
    // The page reads newest first; the scheduler orders the queue itself.
    result.sort(
      (DownloadItem a, DownloadItem b) =>
          (b.createdAt ?? DateTime(2000)).compareTo(
            a.createdAt ?? DateTime(2000),
          ),
    );
    return result;
  }

  void _reloadFromBox() {
    if (_closed) return;
    _items = _read();
    _emit();
  }

  /// Publishes a list the service already owns.
  void commit(List<DownloadItem> items) {
    _items = List<DownloadItem>.unmodifiable(items);
    _emit();
  }

  Future<void> put(DownloadItem item) async {
    await _box.put(item.id, item.toJson());
    _items = _read();
    _emit();
  }

  Future<void> remove(String id) async {
    await _box.delete(id);
    _items = _read();
    _emit();
  }

  Directory folderFor(String id) => Directory('${root.path}/$id');

  Future<void> deleteFiles(String id) async {
    final Directory folder = folderFor(id);
    try {
      if (await folder.exists()) await folder.delete(recursive: true);
    } on Object {
      // A locked or already removed file needs no further action.
    }
  }

  /// The bytes the downloaded episodes occupy on disk.
  Future<int> measureBytes() async {
    int total = 0;
    try {
      if (!await root.exists()) return 0;
      await for (final FileSystemEntity entity in root.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is! File) continue;
        try {
          total += await entity.length();
        } on Object {
          // Skip a file that vanished between listing and measuring.
        }
      }
    } on Object {
      return total;
    }
    return total;
  }

  void _emit() {
    if (_closed) return;
    _changes.add(_items);
  }

  void dispose() {
    _closed = true;
    _watch?.cancel();
    _changes.close();
  }
}
