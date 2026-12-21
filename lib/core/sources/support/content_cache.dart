import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path_provider/path_provider.dart';

/// The kind of cached content. Each kind has its own freshness lifetime.
enum ContentCacheKind {
  latest,
  featured,
  details,
  episodes,
  search,
  recommendations,
  catalogue,
}

extension ContentCacheKindX on ContentCacheKind {
  /// How long an entry stays fresh. Stale entries may still be served while
  /// the network refreshes in the background.
  Duration get ttl => switch (this) {
    ContentCacheKind.latest => const Duration(minutes: 3),
    ContentCacheKind.featured => const Duration(minutes: 10),
    ContentCacheKind.details => const Duration(hours: 12),
    ContentCacheKind.episodes => const Duration(hours: 6),
    ContentCacheKind.search => const Duration(minutes: 2),
    ContentCacheKind.recommendations => const Duration(hours: 12),
    ContentCacheKind.catalogue => const Duration(hours: 24),
  };

  /// Stale entries older than this are dropped even while offline.
  Duration get maxStale => switch (this) {
    ContentCacheKind.search => const Duration(minutes: 15),
    ContentCacheKind.latest => const Duration(hours: 24),
    ContentCacheKind.featured => const Duration(hours: 48),
    _ => const Duration(days: 7),
  };
}

/// One cached value with the time it was stored.
class CacheRecord<T> {
  const CacheRecord({required this.value, required this.storedAt});

  final T value;
  final DateTime storedAt;

  bool isFresh(ContentCacheKind kind, DateTime now) {
    final Duration age = now.difference(storedAt);
    return !age.isNegative && age <= kind.ttl;
  }

  bool isUsable(ContentCacheKind kind, DateTime now) {
    final Duration age = now.difference(storedAt);
    return !age.isNegative && age <= kind.maxStale;
  }
}

class _MemoryEntry {
  _MemoryEntry(this.value, this.storedAt);

  final Object? value;
  final DateTime storedAt;
}

class _DiskMeta {
  _DiskMeta({
    required this.namespace,
    required this.key,
    required this.file,
    required this.storedAt,
    required this.accessedAt,
    this.bytes = 0,
  });

  final String namespace;
  final String key;
  String file;
  DateTime storedAt;
  DateTime accessedAt;
  int bytes;

  Map<String, Object?> toJson() => <String, Object?>{
    'namespace': namespace,
    'key': key,
    'file': file,
    'storedAt': storedAt.toIso8601String(),
    'accessedAt': accessedAt.toIso8601String(),
    'bytes': bytes,
  };

  static _DiskMeta? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final Object? namespace = raw['namespace'];
    final Object? key = raw['key'];
    final Object? file = raw['file'];
    final DateTime? storedAt = DateTime.tryParse(
      raw['storedAt']?.toString() ?? '',
    );
    final DateTime? accessedAt = DateTime.tryParse(
      raw['accessedAt']?.toString() ?? '',
    );
    if (namespace is! String ||
        key is! String ||
        file is! String ||
        storedAt == null ||
        accessedAt == null) {
      return null;
    }
    return _DiskMeta(
      namespace: namespace,
      key: key,
      file: file,
      storedAt: storedAt,
      accessedAt: accessedAt,
      bytes: raw['bytes'] is num ? (raw['bytes'] as num).toInt() : 0,
    );
  }
}

/// Two-level content cache: bounded memory LRU in front of a bounded disk LRU.
///
/// Every entry is namespaced by source or feed, typed by [ContentCacheKind],
/// and written with a schema version. A corrupt or incompatible entry is
/// dropped and reads as a miss; it never throws into the UI. All disk work is
/// best effort: a missing plugin (tests) or a read-only directory simply
/// leaves the memory level working.
class ContentCache {
  ContentCache({
    this.directory,
    DateTime Function()? clock,
    this.maxMemoryEntries = 120,
    this.maxDiskBytes = 40 * 1024 * 1024,
    this.schemaVersion = 2,
  }) : _clock = clock ?? DateTime.now;

  final Directory? directory;
  final DateTime Function() _clock;
  final int maxMemoryEntries;
  final int maxDiskBytes;
  final int schemaVersion;

  final LinkedHashMap<String, _MemoryEntry> _memory =
      LinkedHashMap<String, _MemoryEntry>();
  final Map<String, _DiskMeta> _index = <String, _DiskMeta>{};
  int _memoryBytes = 0;
  bool _indexLoaded = false;
  Future<Directory?>? _rootFuture;
  Future<void>? _initialise;
  Timer? _flushTimer;

  static String memoryKey(String namespace, String key) =>
      '$namespace\u0000$key';

  String _indexKey(String namespace, String key) => memoryKey(namespace, key);

  Future<Directory?> _root() {
    return _rootFuture ??= () async {
      try {
        final Directory base =
            directory ??
            Directory(
              '${(await getApplicationSupportDirectory()).path}/content_cache',
            );
        if (!await base.exists()) await base.create(recursive: true);
        return base;
      } on Object {
        return null;
      }
    }();
  }

  Future<void> _ensureIndex() async {
    if (_indexLoaded) return;
    final Future<void>? running = _initialise;
    if (running != null) return running;
    final Future<void> future = _loadIndex();
    _initialise = future;
    try {
      await future;
    } finally {
      _initialise = null;
    }
  }

  Future<void> _loadIndex() async {
    _indexLoaded = true;
    final Directory? root = await _root();
    if (root == null) return;
    final File file = File('${root.path}/index_v$schemaVersion.json');
    final File versionFile = File('${root.path}/schema.txt');
    try {
      final String storedVersion = await versionFile.exists()
          ? (await versionFile.readAsString()).trim()
          : '';
      if (storedVersion != '$schemaVersion') {
        // Incompatible version: clear everything and start clean.
        if (await root.exists()) {
          await for (final FileSystemEntity entity in root.list()) {
            try {
              await entity.delete(recursive: true);
            } on Object {
              // A locked file is skipped; it will be evicted later.
            }
          }
        }
        await versionFile.writeAsString('$schemaVersion');
        _index.clear();
        return;
      }
    } on Object {
      // A missing or unreadable schema marker is treated as a fresh cache.
    }
    try {
      if (!await file.exists()) return;
      final Object? decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return;
      final Object? entries = decoded['entries'];
      if (entries is! List) return;
      for (final Object? raw in entries) {
        final _DiskMeta? meta = _DiskMeta.tryParse(raw);
        if (meta == null) continue;
        final bool exists = await File('${root.path}/${meta.file}').exists();
        if (!exists) continue;
        _index[_indexKey(meta.namespace, meta.key)] = meta;
      }
    } on Object {
      _index.clear();
    }
  }

  /// Synchronous memory-only read, used by callers that already have an
  /// in-memory seed and cannot await.
  T? peekMemory<T extends Object>(String namespace, String key) {
    final _MemoryEntry? hit = _memory.remove(memoryKey(namespace, key));
    if (hit == null) return null;
    _memory[memoryKey(namespace, key)] = hit;
    final Object? value = hit.value;
    return value is T ? value : null;
  }

  /// Reads an entry, memory first, then disk. Returns null on a miss.
  Future<CacheRecord<T>?> read<T extends Object>(
    String namespace,
    String key,
    T Function(Map<String, Object?>) decode,
  ) async {
    final String mKey = memoryKey(namespace, key);
    final _MemoryEntry? hit = _memory.remove(mKey);
    if (hit != null) {
      _memory[mKey] = hit; // LRU: newest last.
      final Object? value = hit.value;
      if (value is T) {
        return CacheRecord<T>(value: value, storedAt: hit.storedAt);
      }
    }
    await _ensureIndex();
    final _DiskMeta? meta = _index[mKey];
    if (meta == null) return null;
    final Directory? root = await _root();
    if (root == null) return null;
    final File file = File('${root.path}/${meta.file}');
    try {
      if (!await file.exists()) {
        _index.remove(mKey);
        return null;
      }
      final Object? decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) throw const FormatException('bad cache entry');
      if (decoded['v'] != schemaVersion) {
        throw const FormatException('old cache version');
      }
      final Object? rawValue = decoded['value'];
      final DateTime? storedAt = DateTime.tryParse(
        decoded['storedAt']?.toString() ?? '',
      );
      if (rawValue is! Map || storedAt == null) {
        throw const FormatException('bad cache payload');
      }
      final T value = decode(rawValue.cast<String, Object?>());
      meta.accessedAt = _clock();
      unawaited(_saveIndex());
      _putMemory(mKey, value, storedAt);
      return CacheRecord<T>(value: value, storedAt: storedAt);
    } on Object {
      // A corrupt or old entry is dropped silently.
      _index.remove(mKey);
      try {
        await file.delete();
      } on Object {
        // Nothing else to do with an unreadable file.
      }
      unawaited(_saveIndex());
      return null;
    }
  }

  /// Reads only a fresh entry; stale returns null.
  Future<CacheRecord<T>?> readFresh<T extends Object>(
    String namespace,
    String key,
    T Function(Map<String, Object?>) decode,
    ContentCacheKind kind,
  ) async {
    final CacheRecord<T>? record = await read<T>(namespace, key, decode);
    if (record == null) return null;
    return record.isFresh(kind, _clock()) ? record : null;
  }

  /// Stores a value in memory and on disk.
  Future<void> write(
    String namespace,
    String key,
    Object value,
    Map<String, Object?> Function(Object) encode,
  ) async {
    final String mKey = memoryKey(namespace, key);
    final DateTime now = _clock();
    _putMemory(mKey, value, now);
    final Map<String, Object?> json;
    try {
      json = encode(value);
    } on Object {
      return;
    }
    await _ensureIndex();
    final Directory? root = await _root();
    if (root == null) return;
    final String fileName = _fileName(namespace, key);
    final String text = jsonEncode(<String, Object?>{
      'v': schemaVersion,
      'storedAt': now.toIso8601String(),
      'value': json,
    });
    try {
      final File file = File('${root.path}/$fileName');
      await file.writeAsString(text, flush: false);
      final int bytes = utf8.encode(text).length;
      _index[mKey] = _DiskMeta(
        namespace: namespace,
        key: key,
        file: fileName,
        storedAt: now,
        accessedAt: now,
        bytes: bytes,
      );
      await _evictDisk(root);
      _scheduleFlush();
    } on Object {
      // Disk is optional; the memory entry still serves this session.
    }
  }

  void _putMemory(String key, Object? value, DateTime storedAt) {
    _memory.remove(key);
    _memory[key] = _MemoryEntry(value, storedAt);
    while (_memory.length > maxMemoryEntries && _memory.isNotEmpty) {
      final String oldest = _memory.keys.first;
      _memory.remove(oldest);
    }
  }

  String _fileName(String namespace, String key) {
    // FNV-1a 64-bit: stable file names across runs without a hash package.
    int hash = 0xcbf29ce484222325;
    for (final int unit in utf8.encode('$namespace|$key')) {
      hash ^= unit;
      hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    final String hex = hash.toRadixString(16).padLeft(16, '0');
    final String safeNamespace = namespace.replaceAll(
      RegExp(r'[^A-Za-z0-9_.-]'),
      '_',
    );
    return '${safeNamespace}_$hex.json';
  }

  Future<void> _evictDisk(Directory root) async {
    // The index file counts against the same budget as the payloads; its
    // size grows by roughly one metadata row per entry.
    const int indexHeader = 40;
    const int metaBytes = 170;
    int payload = 0;
    for (final _DiskMeta meta in _index.values) {
      payload += meta.bytes;
    }
    int total = payload + indexHeader + _index.length * metaBytes;
    if (total <= maxDiskBytes) return;
    final List<MapEntry<String, _DiskMeta>> ordered = _index.entries.toList()
      ..sort(
        (MapEntry<String, _DiskMeta> a, MapEntry<String, _DiskMeta> b) =>
            a.value.accessedAt.compareTo(b.value.accessedAt),
      );
    for (final MapEntry<String, _DiskMeta> entry in ordered) {
      if (total <= maxDiskBytes) break;
      total -= entry.value.bytes + metaBytes;
      _index.remove(entry.key);
      try {
        final File file = File('${root.path}/${entry.value.file}');
        if (await file.exists()) await file.delete();
      } on Object {
        // Skip a file we cannot delete.
      }
    }
    await _saveIndex();
  }

  void _scheduleFlush() {
    _flushTimer?.cancel();
    _flushTimer = Timer(const Duration(milliseconds: 400), () {
      _flushTimer = null;
      unawaited(_saveIndex());
    });
  }

  Future<void> _saveIndex() async {
    final Directory? root = await _root();
    if (root == null) return;
    try {
      final File file = File('${root.path}/index_v$schemaVersion.json');
      await file.writeAsString(
        jsonEncode(<String, Object?>{
          'version': schemaVersion,
          'entries': <Map<String, Object?>>[
            for (final _DiskMeta meta in _index.values) meta.toJson(),
          ],
        }),
        flush: false,
      );
    } on Object {
      // The next read will just miss if the index cannot be written.
    }
  }

  /// Drops one namespace (or everything when [namespace] is null).
  Future<void> clear({String? namespace}) async {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (namespace == null) {
      _memory.clear();
    } else {
      _memory.removeWhere(
        (String key, _MemoryEntry entry) => key.startsWith('$namespace\u0000'),
      );
    }
    await _ensureIndex();
    final Directory? root = await _root();
    if (root == null) return;
    if (namespace == null) {
      _index.clear();
      try {
        await for (final FileSystemEntity entity in root.list()) {
          if (entity is! File) continue;
          final String name = entity.uri.pathSegments.last;
          if (name.startsWith('index_') || name == 'schema.txt') continue;
          try {
            await entity.delete();
          } on Object {
            // Keep going; the cache can survive one locked file.
          }
        }
      } on Object {
        // Nothing to clear.
      }
      await _saveIndex();
      return;
    }
    final List<String> keys = <String>[
      for (final MapEntry<String, _DiskMeta> entry in _index.entries)
        if (entry.value.namespace == namespace) entry.key,
    ];
    for (final String key in keys) {
      final _DiskMeta? meta = _index.remove(key);
      if (meta == null) continue;
      try {
        final File file = File('${root.path}/${meta.file}');
        if (await file.exists()) await file.delete();
      } on Object {
        // Skip.
      }
    }
    await _saveIndex();
  }

  /// Clears memory immediately (sync, safe from dispose) and disk in the
  /// background. Returns the bytes cleared on disk when awaited.
  Future<int> clearAllAndMeasure() async {
    _memory.clear();
    final int before = await diskSizeBytes();
    await clear();
    final int after = await diskSizeBytes();
    return before > after ? before - after : 0;
  }

  /// Total disk bytes written by the cache, computed off the main isolate.
  Future<int> diskSizeBytes() async {
    final Directory? root = await _root();
    if (root == null) return 0;
    return _directorySize(root.path);
  }

  /// Flushes the pending index write now; used by tests.
  Future<void> flushForTest() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    await _saveIndex();
  }

  int get memoryEntryCount => _memory.length;
  int get diskEntryCount => _index.length;

  /// Approximate memory footprint tracked for tests and diagnostics.
  int get estimatedMemoryBytes => _memoryBytes;

  void clearMemory() {
    _memory.clear();
    _memoryBytes = 0;
  }

  void dispose() {
    _flushTimer?.cancel();
    _flushTimer = null;
  }
}

Future<int> _directorySize(String path) async {
  try {
    return await Isolate.run<int>(() {
      int total = 0;
      final Directory root = Directory(path);
      if (!root.existsSync()) return 0;
      for (final FileSystemEntity entity in root.listSync(recursive: true)) {
        if (entity is File) {
          try {
            total += entity.lengthSync();
          } on Object {
            // Skip unreadable files.
          }
        }
      }
      return total;
    });
  } on Object {
    return 0;
  }
}

/// Off-main-isolate directory size for the Settings screen.
Future<int> computeDirectoryBytes(String path) => _directorySize(path);
