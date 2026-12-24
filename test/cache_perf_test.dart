import 'dart:convert';
import 'dart:io';

import 'package:anilord/core/sources/support/content_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late DateTime now;

  ContentCache build({
    int maxMemory = 10,
    Duration flushDelay = const Duration(seconds: 5),
  }) {
    final ContentCache cache = ContentCache(
      directory: dir,
      clock: () => now,
      maxMemoryEntries: maxMemory,
      indexFlushDelay: flushDelay,
    );
    addTearDown(cache.dispose);
    return cache;
  }

  Map<String, Object?> identity(Object value) => value as Map<String, Object?>;

  File indexFile() => File('${dir.path}/index_v2.json');

  setUp(() {
    dir = Directory.systemTemp.createTempSync('anilord_cache_perf');
    now = DateTime(2026, 1, 1);
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('reads never write the index; writes are debounced and atomic', () async {
    final ContentCache cache = build(
      flushDelay: const Duration(milliseconds: 40),
    );
    await cache.write('ns', 'a', <String, Object?>{'v': 'a'}, identity);
    await cache.write('ns', 'b', <String, Object?>{'v': 'b'}, identity);
    await cache.flushForTest();
    final int writesAfterInitial = cache.indexWriteCount;
    expect(writesAfterInitial, greaterThanOrEqualTo(1));

    // Many reads bump access order only.
    for (int i = 0; i < 20; i++) {
      await cache.read<Map<String, Object?>>('ns', 'a', identity);
      await cache.read<Map<String, Object?>>('ns', 'b', identity);
    }
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(cache.indexWriteCount, writesAfterInitial);

    // A burst of writes schedules one debounced save.
    final int beforeWrites = cache.indexWriteCount;
    for (int i = 0; i < 6; i++) {
      await cache.write('ns', 'k$i', <String, Object?>{'v': i}, identity);
    }
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(cache.indexWriteCount, beforeWrites + 1);
    expect(cache.indexWriteCount, lessThan(beforeWrites + 6));

    // The saved index is valid JSON and no temp file is left behind.
    expect(jsonDecode(indexFile().readAsStringSync()), isA<Map<String, Object?>>());
    final List<String> leftovers = dir
        .listSync()
        .whereType<File>()
        .map((File f) => f.path)
        .where((String p) => p.contains('.tmp'))
        .toList();
    expect(leftovers, isEmpty);
  });

  test('a corrupt index is rebuilt from payloads without losing entries', () async {
    final ContentCache first = ContentCache(
      directory: dir,
      clock: () => now,
      indexFlushDelay: const Duration(milliseconds: 10),
    );
    await first.write('ns', 'a', <String, Object?>{'v': 'a'}, identity);
    await first.write('ns', 'b', <String, Object?>{'v': 'b'}, identity);
    await first.flushForTest();
    first.dispose();

    indexFile().writeAsStringSync('{not json at all');
    final ContentCache rebuilt = build();
    final CacheRecord<Map<String, Object?>>? record = await rebuilt
        .read<Map<String, Object?>>('ns', 'a', identity);
    expect(record, isNotNull);
    expect(record!.value['v'], 'a');
    expect(rebuilt.indexRebuildCount, greaterThanOrEqualTo(1));
    expect(rebuilt.diskEntryCount, 2);
  });

  test('memory LRU evicts the least recently used entry and accounts bytes', () async {
    final ContentCache cache = build(maxMemory: 2);
    await cache.write('ns', 'a', <String, Object?>{'v': 'x' * 100}, identity);
    await cache.write('ns', 'b', <String, Object?>{'v': 'y' * 100}, identity);
    await cache.read<Map<String, Object?>>('ns', 'a', identity);
    await cache.write('ns', 'c', <String, Object?>{'v': 'z' * 100}, identity);

    expect(cache.memoryEntryCount, 2);
    expect(cache.peekMemory<Map<String, Object?>>('ns', 'a'), isNotNull);
    expect(cache.peekMemory<Map<String, Object?>>('ns', 'b'), isNull);
    expect(cache.peekMemory<Map<String, Object?>>('ns', 'c'), isNotNull);
    expect(cache.estimatedMemoryBytes, greaterThan(0));

    final int afterEviction = cache.estimatedMemoryBytes;
    cache.clearMemory();
    expect(cache.memoryEntryCount, 0);
    expect(cache.estimatedMemoryBytes, 0);
    expect(afterEviction, greaterThan(0));
  });
}
