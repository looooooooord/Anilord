import 'dart:async';
import 'dart:io';

import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:hive_ce/hive.dart';

Map<String, Object?> _asMap(Object? value) => value is Map
    ? value.map<String, Object?>(
        (Object? key, Object? value) =>
            MapEntry<String, Object?>(key.toString(), value),
      )
    : const <String, Object?>{};

/// Persists every download in one Hive box and keeps a live list for the
/// interface. Files live beside the box under a neutral root folder.
class DownloadStore {
  DownloadStore(this._box, this.root) : _newRoot = root {
    _items = _read();
    _watch = _box.watch().listen((BoxEvent event) => _reloadFromBox());
  }

  final Box<dynamic> _box;

  /// `<app files>/downloads`, holding one neutral folder per episode.
  final Directory root;

  /// Where NEW downloads are written. Existing folders keep their place, so
  /// changing the storage choice never breaks a file already in progress.
  Directory _newRoot;

  void setRootForNew(Directory destination) {
    _newRoot = destination;
  }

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
        result.add(DownloadItem.fromJson(_asMap(value)));
      } on Object {
        // A damaged entry is skipped rather than breaking the page.
      }
    }
    result.sort(
      (DownloadItem a, DownloadItem b) => (b.createdAt ?? DateTime(2000))
          .compareTo(a.createdAt ?? DateTime(2000)),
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

  Directory folderFor(String id) {
    final Directory original = Directory('${root.path}/$id');
    if (original.existsSync()) return original;
    final Directory destination = Directory('${_newRoot.path}/$id');
    if (destination.existsSync()) return destination;
    return destination;
  }

  Future<void> deleteFiles(String id) async {
    final Directory folder = folderFor(id);
    try {
      if (await folder.exists()) await folder.delete(recursive: true);
    } on Object {
      // A locked or already removed file needs no further action.
    }
  }

  /// The bytes the downloaded episodes occupy on disk, across both storage
  /// roots when the destination was changed.
  Future<int> measureBytes() async {
    int total = 0;
    final Set<String> roots = <String>{root.path, _newRoot.path};
    for (final String path in roots) {
      try {
        final Directory directory = Directory(path);
        if (!await directory.exists()) continue;
        await for (final FileSystemEntity entity in directory.list(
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
        // One unreadable root does not hide the other.
      }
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
