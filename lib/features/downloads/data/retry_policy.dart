import 'dart:math' as math;

/// What went wrong, in the categories that change the response.
enum DownloadFailureKind {
  /// No bytes are arriving: the network is gone or too weak.
  network,

  /// The host answered with an error of its own.
  server,

  /// The signed address is no longer valid; it has to be resolved again.
  expired,

  /// The device has no room left.
  storage,

  /// The bytes arrived but do not match what was promised.
  corrupt,

  /// No rendition of this episode can be downloaded.
  unsupported,
}

/// How a transfer waits before trying again.
///
/// Transient failures back off exponentially with jitter so several episodes
/// do not hammer a host in step, capped at two minutes; a network loss does not
/// consume an attempt at all, because it is a condition, not a failure.
class RetryPolicy {
  RetryPolicy({
    this.maxAttempts = 5,
    this.base = const Duration(seconds: 2),
    this.cap = const Duration(minutes: 2),
    double Function()? random,
  }) : _random = random ?? _defaultRandom;

  final int maxAttempts;
  final Duration base;
  final Duration cap;
  final double Function() _random;

  int _attempts = 0;

  int get attempts => _attempts;

  bool get exhausted => _attempts >= maxAttempts;

  void reset() => _attempts = 0;

  /// Records one real failure and returns how long to wait before the next
  /// try. The first failure waits about [base], then the delay doubles, with a
  /// jitter between half and one and a half of that value.
  Duration registerFailure() {
    _attempts++;
    final int exponent = math.min(_attempts - 1, 8);
    final int millis = base.inMilliseconds * (1 << exponent);
    final int capped = math.min(millis, cap.inMilliseconds);
    final double jitter = 0.5 + _random();
    return Duration(milliseconds: math.max(1, (capped * jitter).round()));
  }

  static double _defaultRandom() => math.Random().nextDouble();
}
