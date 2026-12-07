import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/utils/motion.dart';

/// One ticker drives every visible «ongoing» dot in the app. Dots attach and
/// detach as they become visible, and stop entirely off screen or under
/// reduce-motion.
abstract final class PulseTicker {
  static final ValueNotifier<double> value = ValueNotifier<double>(0);
  static Ticker? _ticker;
  static int _users = 0;
  static Duration _started = Duration.zero;

  static void attach() {
    _users++;
    if (_ticker != null) return;
    _started = Duration.zero;
    _ticker = Ticker(_onTick)..start();
  }

  static void detach() {
    if (_users == 0) return;
    _users--;
    if (_users > 0) return;
    _ticker?.dispose();
    _ticker = null;
    value.value = 0;
  }

  static void _onTick(Duration elapsed) {
    if (_started == Duration.zero) _started = elapsed;
    final double ms = (elapsed - _started).inMilliseconds.toDouble();
    final double phase = (ms % 1600) / 1600;
    value.value = 0.5 - 0.5 * math.cos(phase * 2 * math.pi);
  }

  /// Visible for tests: whether the shared ticker is running.
  static bool get isRunning => _ticker != null;

  @visibleForTesting
  static void reset() {
    _ticker?.dispose();
    _ticker = null;
    _users = 0;
    _started = Duration.zero;
    value.value = 0;
  }
}

/// A small green dot with a soft scale-and-opacity pulse, driven by the one
/// shared ticker above. Static under reduce-motion.
class PulseDot extends StatefulWidget {
  const PulseDot({
    required this.color,
    this.size = 7,
    this.animate = true,
    super.key,
  });

  final Color color;
  final double size;

  /// A list holds many dots; a running ticker behind each one repaints the
  /// whole row every frame. Cards pass `false` and keep a still dot.
  final bool animate;

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> {
  bool _attached = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(PulseDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate != widget.animate) _sync();
  }

  void _sync() {
    final bool shouldRun =
        widget.animate &&
        TickerMode.valuesOf(context).enabled &&
        !prefersReducedMotion(context);
    if (shouldRun == _attached) return;
    _attached = shouldRun;
    if (shouldRun) {
      PulseTicker.attach();
    } else {
      PulseTicker.detach();
    }
  }

  @override
  void dispose() {
    if (_attached) PulseTicker.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: PulseTicker.value,
      builder: (BuildContext context, double pulse, Widget? child) {
        return Opacity(
          opacity: 0.55 + pulse * 0.45,
          child: Transform.scale(
            scale: 0.85 + pulse * 0.3,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: widget.color,
                shape: BoxShape.circle,
              ),
            ),
          ),
        );
      },
    );
  }
}
