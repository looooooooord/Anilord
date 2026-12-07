import 'dart:async';

import 'package:flutter/foundation.dart';

/// The temporary speeds of the long-press gesture.
enum BoostSpeed { none, double, triple }

/// The hold-to-speed-up gesture, as an explicit state machine.
///
/// A long press starts at 2×; keeping it held for [holdDelay] or dragging up
/// by [dragThreshold] goes to 3×; dragging back down returns to 2×; releasing
/// ends the boost and the player restores the speed it had. It owns the only
/// timer, so the transitions can be tested with fake time.
class BoostGesture {
  BoostGesture({
    required this.onChanged,
    this.holdDelay = const Duration(seconds: 2),
    this.dragThreshold = 48,
  });

  /// Called with the new speed whenever the state changes.
  final ValueChanged<BoostSpeed> onChanged;
  final Duration holdDelay;
  final double dragThreshold;

  BoostSpeed _speed = BoostSpeed.none;
  Timer? _holdTimer;
  bool _finished = false;

  BoostSpeed get speed => _speed;

  /// The multiplier the player should apply, 1 when no boost is running.
  double get multiplier => switch (_speed) {
    BoostSpeed.none => 1,
    BoostSpeed.double => 2,
    BoostSpeed.triple => 3,
  };

  void start() {
    if (_finished) return;
    _set(BoostSpeed.double);
    _holdTimer?.cancel();
    _holdTimer = Timer(holdDelay, () {
      if (_finished) return;
      _set(BoostSpeed.triple);
    });
  }

  /// The drag distance from where the press began; up is negative.
  void drag(double dyFromOrigin) {
    if (_finished) return;
    if (dyFromOrigin <= -dragThreshold) {
      _set(BoostSpeed.triple);
    } else if (dyFromOrigin >= dragThreshold) {
      _set(BoostSpeed.double);
    }
  }

  void end() {
    _finished = true;
    _holdTimer?.cancel();
    _holdTimer = null;
    _set(BoostSpeed.none);
  }

  void dispose() {
    _finished = true;
    _holdTimer?.cancel();
    _holdTimer = null;
  }

  void _set(BoostSpeed next) {
    if (_speed == next) return;
    _speed = next;
    onChanged(next);
  }
}
