import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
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
  _MemoryEntry(this.value, this.storedAt, this.bytes);

  final Object? value;
  final DateTime storedAt;
  final int bytes;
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
///
/// The disk index is kept in memory in least-recently-used order. Reads only
/// bump the in-memory access time and mark the index dirty; the index is
/// written lazily (debounced) or on app pause, never on every read. Writes
/// are encoded off the main isolate for large indexes and saved atomically
/// through a temp file, and a corrupt index is rebuilt from the payloads.
class ContentCache {
  ContentCache({
    this.directory,
    DateTime Function()? clock,
    this.maxMemoryEntries = 120,
    this.maxDiskBytes = 40 * 1024 * 1024,
    this.schemaVersion = 2,
    this.indexFlushDelay = const Duration(seconds: 5),
  }) : _clock = clock ?? DateTime.now;

  final Directory? directory;
  final DateTime Function() _clock;
  final int maxMemoryEntries;
  final int maxDiskBytes;
  final int schemaVersion;

  /// How long the index waits after the last change before it is written.
  final Duration indexFlushDelay;

  final LinkedHashMap<String, _MemoryEntry> _memory =
      LinkedHashMap<String, _MemoryEntry>();

  /// Disk metadata in least-recently-used order (oldest first).
  final LinkedHashMap<String, _DiskMeta> _index =
      LinkedHashMap<String, _DiskMeta>();

  int _memoryBytes = 0;
  int _diskPayloadBytes = 0;
  bool _indexLoaded = false;
  bool _dirty = false;
  Future<Directory?>? _rootFuture;
  Future<void>? _initialise;
  Timer? _flushTimer;
  Future<void>? _saving;

  // Diagnostics counters.
  int _indexWriteCount = 0;
  int _indexScheduleCount = 0;
  int _indexRebuildCount = 0;

  static String memoryKey(String namespace, String key) =>
      '$namespace\u0000$key';

  String _indexKey(String namespace, String key) => memoryKey(namespace, key);

  int get indexWriteCount => _indexWriteCount;
  int get indexScheduleCount => _indexScheduleCount;
  int get indexRebuildCount => _indexRebuildCount;
  int get memoryEntryCount => _memory.length;
  int get diskEntryCount => _index.length;

  /// Approximate memory footprint tracked for tests and diagnostics.
  int get estimatedMemoryBytes => _memoryBytes;

  /// Disk payload bytes tracked incrementally (no directory scan).
  int get diskPayloadBytes => _diskPayloadBytes;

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
        _diskPayloadBytes = 0;
        return;
      }
    } on Object {
      // A missing or unreadable schema marker is treated as a fresh cache.
    }
    try {
      if (!await file.exists()) return;
      final String rawText = await file.readAsString();
      final Object? decoded = await _decodeIndex(rawText);
      if (decoded is! Map) {
        await _rebuildIndex(root);
        return;
      }
      final Object? entries = decoded['entries'];
      if (entries is! List) {
        await _rebuildIndex(root);
        return;
      }
      int payload = 0;
      for (final Object? raw in entries) {
        final _DiskMeta? meta = _DiskMeta.tryParse(raw);
        if (meta == null) continue;
        final File payloadFile = File('${root.path}/${meta.file}');
        if (!await payloadFile.exists()) continue;
        final int length = meta.bytes > 0 ? meta.bytes : await payloadFile.length();
        meta.bytes = length;
        payload += length;
        _index[_indexKey(meta.namespace, meta.key)] = meta;
      }
      _diskPayloadBytes = payload;
      _sortIndexByAccess();
    } on Object {
      // A corrupt index is rebuilt from the payload files instead of throwing.
      _index.clear();
      _diskPayloadBytes = 0;
      await _rebuildIndex(root);
    }
  }

  /// Rebuilds the disk index by scanning the payload files. Payloads written
  /// by this version carry their namespace, key and access times; an entry
  /// that cannot be read is dropped.
  Future<void> _rebuildIndex(Directory root) async {
    _indexRebuildCount++;
    _index.clear();
    _diskPayloadBytes = 0;
    try {
      await for (final FileSystemEntity entity in root.list()) {
        if (entity is! File) continue;
        final String name = entity.uri.pathSegments.last;
        if (name.startsWith('index_') ||
            name == 'schema.txt' ||
            name.endsWith('.tmp')) {
          continue;
        }
        try {
          final String text = await entity.readAsString();
          final Object? decoded = jsonDecode(text);
          if (decoded is! Map) continue;
          if (decoded['v'] != schemaVersion) continue;
          final Object? namespace = decoded['namespace'];
          final Object? key = decoded['key'];
          final DateTime? storedAt = DateTime.tryParse(
            decoded['storedAt']?.toString() ?? '',
          );
          final DateTime? accessedAt = DateTime.tryParse(
            decoded['accessedAt']?.toString() ?? '',
          );
          if (namespace is! String || key is! String || storedAt == null) {
            continue;
          }
          final int bytes = await entity.length();
          final _DiskMeta meta = _DiskMeta(
            namespace: namespace,
            key: key,
            file: name,
            storedAt: storedAt,
            accessedAt: accessedAt ?? storedAt,
            bytes: bytes,
          );
          _index[_indexKey(namespace, key)] = meta;
          _diskPayloadBytes += bytes;
        } on Object {
          // Skip a file that is not a readable payload.
        }
      }
      _sortIndexByAccess();
      if (_index.isNotEmpty) {
        _dirty = true;
        _scheduleFlush();
      }
    } on Object {
      // A directory that cannot be listed leaves an empty index.
    }
  }

  void _sortIndexByAccess() {
    final List<MapEntry<String, _DiskMeta>> ordered = _index.entries.toList()
      ..sort(
        (MapEntry<String, _DiskMeta> a, MapEntry<String, _DiskMeta> b) =>
            a.value.accessedAt.compareTo(b.value.accessedAt),
      );
    _index
      ..clear()
      ..addEntries(ordered);
  }

  Future<Object?> _decodeIndex(String text) async {
    if (text.length < 50000) return jsonDecode(text);
    return Isolate.run<Object?>(() => jsonDecode(text));
  }

  Future<String> _encodeIndex(Map<String, Object?> payload) async {
    final int count = (payload['entries'] as List?)?.length ?? 0;
    if (count < 25) return jsonEncode(payload);
    return Isolate.run<String>(() => jsonEncode(payload));
  }

  /// Synchronous memory-only read, used by callers that already have an
  /// in-memory seed and cannot await.
  T? peekMemory<T extends Object>(String namespace, String key) {
    final String mKey = memoryKey(namespace, key);
    final _MemoryEntry? hit = _memory.remove(mKey);
    if (hit == null) return null;
    _memory[mKey] = hit;
    final Object? value = hit.value;
    return value is T ? value : null;
  }

  /// Reads an entry, memory first, then disk. Returns null on a miss.
  ///
  /// A disk hit updates the in-memory access time and marks the index dirty;
  /// it never writes the index on the read path.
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
    final _DiskMeta? meta = _index.remove(mKey);
    if (meta == null) return null;
    final Directory? root = await _root();
    if (root == null) return null;
    final File file = File('${root.path}/${meta.file}');
    try {
      if (!await file.exists()) {
        _diskPayloadBytes -= meta.bytes;
        if (_diskPayloadBytes < 0) _diskPayloadBytes = 0;
        _markDirty();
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
      _index[mKey] = meta; // LRU: newest last.
      _markDirty();
      _putMemory(mKey, value, storedAt, meta.bytes);
      return CacheRecord<T>(value: value, storedAt: storedAt);
    } on Object {
      // A corrupt or old entry is dropped silently.
      _diskPayloadBytes -= meta.bytes;
      if (_diskPayloadBytes < 0) _diskPayloadBytes = 0;
      try {
        await file.delete();
      } on Object {
        // Nothing else to do with an unreadable file.
      }
      _markDirty();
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
    final Map<String, Object?> json;
    final String encodedValue;
    try {
      json = encode(value);
      encodedValue = jsonEncode(json);
    } on Object {
      return;
    }
    final int valueBytes = utf8.encode(encodedValue).length;
    _putMemory(mKey, value, now, valueBytes);
    await _ensureIndex();
    final Directory? root = await _root();
    if (root == null) return;
    final String fileName = _fileName(namespace, key);
    final String text = jsonEncode(<String, Object?>{
      'v': schemaVersion,
      'namespace': namespace,
      'key': key,
      'storedAt': now.toIso8601String(),
      'accessedAt': now.toIso8601String(),
      'value': json,
    });
    try {
      final File file = File('${root.path}/$fileName');
      await file.writeAsString(text, flush: false);
      final int bytes = utf8.encode(text).length;
      final _DiskMeta? previous = _index.remove(mKey);
      if (previous != null) _diskPayloadBytes -= previous.bytes;
      _index[mKey] = _DiskMeta(
        namespace: namespace,
        key: key,
        file: fileName,
        storedAt: now,
        accessedAt: now,
        bytes: bytes,
      );
      _diskPayloadBytes += bytes;
      await _evictDisk(root);
      _markDirty();
    } on Object {
      // Disk is optional; the memory entry still serves this session.
    }
  }

  void _putMemory(String key, Object? value, DateTime storedAt, int bytes) {
    final _MemoryEntry? previous = _memory.remove(key);
    if (previous != null) _memoryBytes -= previous.bytes;
    _memory[key] = _MemoryEntry(value, storedAt, bytes);
    _memoryBytes += bytes;
    while (_memory.length > maxMemoryEntries && _memory.isNotEmpty) {
      final String oldest = _memory.keys.first;
      final _MemoryEntry? removed = _memory.remove(oldest);
      if (removed != null) _memoryBytes -= removed.bytes;
    }
    if (_memoryBytes < 0) _memoryBytes = 0;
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

  /// Evicts least-recently-used disk entries using the index's LRU order
  /// instead of sorting the whole index on every write.
  Future<void> _evictDisk(Directory root) async {
    // The index file counts against the same budget as the payloads; its
    // size grows by roughly one metadata row per entry.
    const int indexHeader = 40;
    const int metaBytes = 170;
    int total =
        _diskPayloadBytes + indexHeader + _index.length * metaBytes;
    if (total <= maxDiskBytes) return;
    while (total > maxDiskBytes && _index.isNotEmpty) {
      final String oldestKey = _index.keys.first;
      final _DiskMeta? entry = _index.remove(oldestKey);
      if (entry == null) break;
      _diskPayloadBytes -= entry.bytes;
      if (_diskPayloadBytes < 0) _diskPayloadBytes = 0;
      total -= entry.bytes + metaBytes;
      try {
        final File file = File('${root.path}/${entry.file}');
        if (await file.exists()) await file.delete();
      } on Object {
        // Skip a file we cannot delete.
      }
    }
  }

  void _markDirty() {
    _dirty = true;
    _scheduleFlush();
  }

  void _scheduleFlush() {
    _indexScheduleCount++;
    _flushTimer?.cancel();
    _flushTimer = Timer(indexFlushDelay, () {
      _flushTimer = null;
      unawaited(_saveIndex());
    });
  }

  /// Writes the index now if it changed; used on app pause and by tests.
  Future<void> flush() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (!_dirty) return;
    await _saveIndex();
  }

  /// Flushes the pending index write now; used by tests.
  Future<void> flushForTest() async {
    _dirty = true;
    await flush();
  }

  Future<void> _saveIndex() async {
    final Future<void>? running = _saving;
    if (running != null) {
      await running;
      if (_dirty) return _saveIndex();
      return;
    }
    if (!_dirty) return;
    final Future<void> work = _saveIndexNow();
    _saving = work;
    try {
      await work;
    } finally {
      if (identical(_saving, work)) _saving = null;
    }
  }

  Future<void> _saveIndexNow() async {
    final Directory? root = await _root();
    if (root == null) return;
    _dirty = false;
    try {
      final File file = File('${root.path}/index_v$schemaVersion.json');
      final File temp = File('${file.path}.tmp');
      final Map<String, Object?> payload = <String, Object?>{
        'version': schemaVersion,
        'entries': <Map<String, Object?>>[
          for (final _DiskMeta meta in _index.values) meta.toJson(),
        ],
      };
      final String text = await _encodeIndex(payload);
      await temp.writeAsString(text, flush: true);
      try {
        if (await file.exists()) await file.delete();
        await temp.rename(file.path);
      } on Object {
        // Some platforms rename over an existing file; retry as a copy.
        await file.writeAsString(text, flush: true);
        try {
          await temp.delete();
        } on Object {
          // Nothing else to clean.
        }
      }
      _indexWriteCount++;
      DiagnosticsLog.instance.event(
        'cache',
        'indexWrite=$_indexWriteCount entries=${_index.length} '
            'bytes=${utf8.encode(text).length}',
      );
    } on Object {
      // Keep dirty so a later flush retries. The next read will just miss if
      // the index cannot be written.
      _dirty = true;
    }
  }

  /// Drops one namespace (or everything when [namespace] is null).
  Future<void> clear({String? namespace}) async {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (namespace == null) {
      _memory.clear();
      _memoryBytes = 0;
    } else {
      final List<String> keys = <String>[
        for (final String key in _memory.keys)
          if (key.startsWith('$namespace\u0000')) key,
      ];
      for (final String key in keys) {
        final _MemoryEntry? removed = _memory.remove(key);
        if (removed != null) _memoryBytes -= removed.bytes;
      }
      if (_memoryBytes < 0) _memoryBytes = 0;
    }
    await _ensureIndex();
    final Directory? root = await _root();
    if (root == null) return;
    if (namespace == null) {
      _index.clear();
      _diskPayloadBytes = 0;
      try {
        await for (final FileSystemEntity entity in root.list()) {
          if (entity is! File) continue;
          final String name = entity.uri.pathSegments.last;
          if (name.startsWith('index_') ||
              name == 'schema.txt' ||
              name.endsWith('.tmp')) {
            continue;
          }
          try {
            await entity.delete();
          } on Object {
            // Keep going; the cache can survive one locked file.
          }
        }
      } on Object {
        // Nothing to clear.
      }
      _dirty = true;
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
      _diskPayloadBytes -= meta.bytes;
      if (_diskPayloadBytes < 0) _diskPayloadBytes = 0;
      try {
        final File file = File('${root.path}/${meta.file}');
        if (await file.exists()) await file.delete();
      } on Object {
        // Skip.
      }
    }
    _dirty = true;
    await _saveIndex();
  }

  /// Drops memory and disk entries whose namespace is `source:<token>` or
  /// whose key contains [token]. Used by the one-time cleanup after a source
  /// is removed, without touching the user's library, progress or downloads.
  Future<void> purgeContaining(String token) async {
    if (token.isEmpty) return;
    final String sourceNamespace = 'source:$token';
    final List<String> memoryKeys = <String>[
      for (final String key in _memory.keys)
        if (key.startsWith('$sourceNamespace\u0000') || key.contains(token))
          key,
    ];
    for (final String key in memoryKeys) {
      final _MemoryEntry? removed = _memory.remove(key);
      if (removed != null) _memoryBytes -= removed.bytes;
    }
    if (_memoryBytes < 0) _memoryBytes = 0;
    await _ensureIndex();
    final Directory? root = await _root();
    if (root == null) return;
    final List<String> indexKeys = <String>[
      for (final MapEntry<String, _DiskMeta> entry in _index.entries)
        if (entry.value.namespace == sourceNamespace ||
            entry.value.namespace.contains(token) ||
            entry.value.key.contains(token))
          entry.key,
    ];
    for (final String key in indexKeys) {
      final _DiskMeta? meta = _index.remove(key);
      if (meta == null) continue;
      _diskPayloadBytes -= meta.bytes;
      if (_diskPayloadBytes < 0) _diskPayloadBytes = 0;
      try {
        final File file = File('${root.path}/${meta.file}');
        if (await file.exists()) await file.delete();
      } on Object {
        // Skip a locked file; the entry is gone from the index.
      }
    }
    if (indexKeys.isNotEmpty) {
      _dirty = true;
      await _saveIndex();
    }
  }

  /// Clears memory immediately (sync, safe from dispose) and disk in the
  /// background. Returns the bytes cleared on disk when awaited.
  Future<int> clearAllAndMeasure() async {
    _memory.clear();
    _memoryBytes = 0;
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

  void clearMemory() {
    _memory.clear();
    _memoryBytes = 0;
  }

  void dispose() {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_dirty) unawaited(_saveIndex());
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
