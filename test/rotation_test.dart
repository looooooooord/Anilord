import 'package:anilord/core/utils/rotation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final List<String> pool = <String>[
    for (int index = 0; index < 24; index++) 'title-$index',
  ];

  test('the same seed always gives the same order', () {
    expect(rotate(pool, seed: 42), rotate(pool, seed: 42));
    expect(rotate(pool, seed: 42), isNot(rotate(pool, seed: 43)));
  });

  test('a rotation keeps every item exactly once', () {
    final List<String> rotated = rotate(pool, seed: 7);
    expect(rotated.length, pool.length);
    expect(rotated.toSet(), pool.toSet());
  });

  test('the two-hour buckets hold steady and then move on', () {
    final DateTime start = DateTime(2026, 12, 5, 9, 15);
    final DateTime later = start.add(const Duration(minutes: 30));
    final DateTime nextWindow = start.add(const Duration(hours: 2));
    expect(timeBucketSeed(start), timeBucketSeed(later));
    expect(timeBucketSeed(start), isNot(timeBucketSeed(nextWindow)));

    final List<String> first = rotate(
      pool,
      seed: timeBucketSeed(start),
    ).take(8).toList();
    final List<String> again = rotate(
      pool,
      seed: timeBucketSeed(later),
    ).take(8).toList();
    final List<String> moved = rotate(
      pool,
      seed: timeBucketSeed(nextWindow),
    ).take(8).toList();
    expect(first, again);
    expect(first, isNot(moved));
  });

  test('the previous session first titles move behind the rest', () {
    final List<String> recent = pool.take(5).toList();
    final List<String> ordered = rotateAvoiding(
      pool,
      seed: 11,
      recent: recent.toSet(),
      keyOf: (String item) => item,
    );
    expect(ordered.length, pool.length);
    expect(ordered.toSet(), pool.toSet());
    expect(ordered.skip(pool.length - recent.length).toSet(), recent.toSet());
    expect(
      ordered.take(pool.length - recent.length).toSet(),
      isNot(contains('title-0')),
    );
  });
}
