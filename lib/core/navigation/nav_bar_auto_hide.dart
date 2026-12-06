/// The bar hides after 24 logical pixels of downward travel and returns after
/// 24 upward; it is always present at the very top and the very end of a list.
/// Pure, so the thresholds are unit-tested without a running shell.
class NavBarAutoHide {
  NavBarAutoHide({this.threshold = 24});

  final double threshold;

  static final NavBarAutoHide standard = NavBarAutoHide();

  /// Feeds one vertical scroll delta and returns whether the bar should be
  /// hidden afterwards. `hidden` is the current state, so the accumulator
  /// resets whenever the direction changes.
  bool update({
    required double delta,
    required double pixels,
    required double extentAfter,
    required bool hidden,
  }) {
    if (pixels <= 8 || extentAfter <= 8) return false;
    if (delta == 0) return hidden;
    final bool down = delta > 0;
    // A direction change starts a fresh run, so a slow back-and-forth never
    // trips the threshold.
    final bool opposite = (down && _run < 0) || (!down && _run > 0);
    _run = opposite ? delta : _run + delta;
    if (_run > threshold) return true;
    if (_run < -threshold) return false;
    return hidden;
  }

  double _run = 0;

  void resetRun() => _run = 0;
}
