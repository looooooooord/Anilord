/// Rotation of the content the app shows without being asked: the hero and
/// the suggestions.
///
/// Everything here is a pure function of a seed, so the same seed always gives
/// the same order — a two-hour window keeps one hero set, and a launch keeps
/// one suggestion order — while a new seed reshuffles the pool.
library;

/// The seed of the window [now] falls in, one window per [bucket].
///
/// Deriving the seed from the clock means the set survives restarts without a
/// stored value, and every device of the same window sees a stable order.
int timeBucketSeed(DateTime now, {Duration bucket = const Duration(hours: 2)}) {
  final int size = bucket.inMilliseconds;
  if (size <= 0) return now.millisecondsSinceEpoch;
  return now.millisecondsSinceEpoch ~/ size;
}

/// A deterministic shuffle: the same seed keeps the same order.
List<T> rotate<T>(List<T> items, {required int seed}) {
  if (items.length < 2) return List<T>.of(items);
  final List<T> result = List<T>.of(items);
  int state = seed == 0 ? 0x9E3779B9 : seed;
  for (int index = result.length - 1; index > 0; index--) {
    // A small linear congruential step keeps the shuffle reproducible on every
    // platform, unlike a Random seeded with the same number.
    state = (state * 1103515245 + 12345) & 0x7FFFFFFF;
    final int swap = state % (index + 1);
    final T value = result[index];
    result[index] = result[swap];
    result[swap] = value;
  }
  return result;
}

/// A rotated pool in which [recent] comes last, so the titles the previous
/// session opened with do not lead again.
List<T> rotateAvoiding<T>(
  List<T> items, {
  required int seed,
  required Set<String> recent,
  required String Function(T item) keyOf,
}) {
  final List<T> fresh = <T>[];
  final List<T> seen = <T>[];
  for (final T item in rotate(items, seed: seed)) {
    if (recent.contains(keyOf(item))) {
      seen.add(item);
    } else {
      fresh.add(item);
    }
  }
  return <T>[...fresh, ...seen];
}
