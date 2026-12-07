import 'dart:math' as math;

/// One shared limit for every transfer of the downloader.
///
/// The bucket holds at most one second of the configured speed, and every byte
/// written to disk is taken from it — MP4 connections and HLS segment workers
/// alike — so «أقصى سرعة» is a ceiling for the whole app, not per connection.
/// The clock and the wait are injectable, so a test proves the pacing without
/// waiting for real seconds.
class SharedRateLimiter {
  SharedRateLimiter({
    required int bytesPerSecond,
    Duration Function()? clock,
    Future<void> Function(Duration wait)? sleep,
  }) : _bytesPerSecond = bytesPerSecond, // ignore: prefer_initializing_formals
       _clock = clock ?? _now,
       _sleep = sleep ?? _realSleep;

  int _bytesPerSecond;
  final Duration Function() _clock;
  final Future<void> Function(Duration wait) _sleep;

  Duration? _last;
  double _tokens = 0;
  bool _primed = false;

  static final Stopwatch _stopwatch = Stopwatch()..start();

  static Duration _now() => _stopwatch.elapsed;
  static Future<void> _realSleep(Duration wait) => Future<void>.delayed(wait);

  /// `0` means no limit.
  int get bytesPerSecond => _bytesPerSecond;

  set bytesPerSecond(int value) {
    if (value == _bytesPerSecond) return;
    _bytesPerSecond = value;
    _primed = false;
  }

  double get _burst => math.max(64 * 1024, _bytesPerSecond.toDouble());

  /// Waits until [bytes] fit under the limit, then consumes them.
  Future<void> account(int bytes) async {
    if (_bytesPerSecond <= 0) return;
    final Duration now = _clock();
    if (!_primed) {
      _primed = true;
      _last = now;
      _tokens = _burst;
    }
    final Duration elapsed = now - (_last ?? now);
    if (elapsed > Duration.zero) {
      _tokens = math.min(
        _burst,
        _tokens + elapsed.inMicroseconds / 1000000 * _bytesPerSecond,
      );
      _last = now;
    }
    _tokens -= bytes;
    if (_tokens >= 0) return;

    final double missing = -_tokens;
    final Duration wait = Duration(
      microseconds: (missing / _bytesPerSecond * 1000000).round(),
    );
    _tokens = 0;
    _last = now + wait;
    if (wait > Duration.zero) await _sleep(wait);
  }
}
