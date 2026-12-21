import 'dart:convert';
import 'dart:io';

import 'package:anilord/core/sources/support/content_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late DateTime now;

  ContentCache build({
    int maxMemory = 10,
    int maxDisk = 1024 * 1024,
    int schema = 2,
  }) {
    final ContentCache cache = ContentCache(
      directory: dir,
      clock: () => now,
      maxMemoryEntries: maxMemory,
      maxDiskBytes: maxDisk,
      schemaVersion: schema,
    );
    addTearDown(cache.dispose);
    return cache;
  }

  Map<String, Object?> identity(Object value) => value as Map<String, Object?>;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('anilord_cache_test');
    now = DateTime(2026, 1, 1);
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('writes to memory and disk, reads back after memory drop', () async {
    final ContentCache cache = build();
    await cache.write('source:a', 'details', <String, Object?>{
      't': 1,
    }, identity);
    expect(cache.memoryEntryCount, 1);
    await cache.flushForTest();
    cache.clearMemory();
    final CacheRecord<Map<String, Object?>>? record = await cache
        .read<Map<String, Object?>>('source:a', 'details', identity);
    expect(record, isNotNull);
    expect(record!.value['t'], 1);
    expect(cache.diskEntryCount, 1);
  });

  test('TTL marks entries stale but usable for SWR', () async {
    final ContentCache cache = build();
    await cache.write('ns', 'key', <String, Object?>{'v': 'x'}, identity);
    final CacheRecord<Map<String, Object?>>? fresh = await cache
        .readFresh<Map<String, Object?>>(
          'ns',
          'key',
          identity,
          ContentCacheKind.search,
        );
    expect(fresh, isNotNull);
    now = now.add(const Duration(minutes: 3));
    expect(
      await cache.readFresh<Map<String, Object?>>(
        'ns',
        'key',
        identity,
        ContentCacheKind.search,
      ),
      isNull,
    );
    final CacheRecord<Map<String, Object?>>? stale = await cache
        .read<Map<String, Object?>>('ns', 'key', identity);
    expect(stale, isNotNull);
    expect(stale!.isFresh(ContentCacheKind.search, now), isFalse);
    expect(stale.isUsable(ContentCacheKind.search, now), isTrue);
    now = now.add(const Duration(minutes: 30));
    expect(stale.isUsable(ContentCacheKind.search, now), isFalse);
  });

  test('memory LRU evicts the least recently used entry', () async {
    final ContentCache cache = build(maxMemory: 2);
    await cache.write('ns', 'a', <String, Object?>{'v': 'a'}, identity);
    await cache.write('ns', 'b', <String, Object?>{'v': 'b'}, identity);
    await cache.read<Map<String, Object?>>('ns', 'a', identity);
    await cache.write('ns', 'c', <String, Object?>{'v': 'c'}, identity);
    expect(cache.memoryEntryCount, 2);
    expect(cache.peekMemory<Map<String, Object?>>('ns', 'a'), isNotNull);
    expect(cache.peekMemory<Map<String, Object?>>('ns', 'b'), isNull);
    expect(cache.peekMemory<Map<String, Object?>>('ns', 'c'), isNotNull);
  });

  test('disk size limit evicts old entries', () async {
    final ContentCache cache = build(maxDisk: 500);
    for (var i = 0; i < 8; i++) {
      now = now.add(const Duration(seconds: 1));
      await cache.write('ns', 'k$i', <String, Object?>{
        'v': 'x' * 40,
      }, identity);
    }
    await cache.flushForTest();
    expect(await cache.diskSizeBytes(), lessThanOrEqualTo(500));
    expect(cache.diskEntryCount, greaterThan(0));
  });

  test('corrupt disk entry is dropped without throwing', () async {
    final ContentCache cache = build();
    await cache.write('ns', 'key', <String, Object?>{'v': 'x'}, identity);
    await cache.flushForTest();
    cache.clearMemory();
    final Directory root = dir;
    final List<FileSystemEntity> files = root
        .listSync()
        .whereType<File>()
        .where(
          (File f) => f.path.endsWith('.json') && !f.path.contains('index'),
        )
        .toList();
    expect(files, isNotEmpty);
    (files.first as File).writeAsStringSync('{not valid json');
    expect(
      await cache.read<Map<String, Object?>>('ns', 'key', identity),
      isNull,
    );
  });

  test('schema version bump clears incompatible cache', () async {
    final ContentCache v2 = build(schema: 2);
    await v2.write('ns', 'key', <String, Object?>{'v': 'x'}, identity);
    await v2.flushForTest();
    await v2.clear();
    await v2.write('ns', 'key', <String, Object?>{'v': 'x'}, identity);
    await v2.flushForTest();
    // A pre-existing entry of another schema must not be read.
    final Directory root = dir;
    if (!root.existsSync()) root.createSync(recursive: true);
    File('${root.path}/schema.txt').writeAsStringSync('1');
    final ContentCache v3 = build(schema: 3);
    expect(await v3.read<Map<String, Object?>>('ns', 'key', identity), isNull);
  });

  test('clear removes entries and reports measured bytes', () async {
    final ContentCache cache = build();
    await cache.write('source:a', 'details', <String, Object?>{
      'v': 'x' * 100,
    }, identity);
    await cache.flushForTest();
    final int before = await cache.diskSizeBytes();
    expect(before, greaterThan(0));
    final int freed = await cache.clearAllAndMeasure();
    expect(freed, greaterThan(0));
    expect(await cache.diskSizeBytes(), lessThan(before));
    expect(cache.memoryEntryCount, 0);
  });

  test('JSON is valid UTF-8 and decode sees the stored map', () async {
    final ContentCache cache = build();
    await cache.write('ns', 'arabic', <String, Object?>{
      'title': 'أنمي',
    }, identity);
    await cache.flushForTest();
    cache.clearMemory();
    final CacheRecord<Map<String, Object?>>? record = await cache
        .read<Map<String, Object?>>('ns', 'arabic', identity);
    expect(record!.value['title'], 'أنمي');
    expect(jsonEncode(record.value), contains('أنمي'));
  });
}
