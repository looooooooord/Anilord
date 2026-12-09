import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/motion.dart';

enum SnapshotRevealMode { circle, fade }

/// One snapshot-to-new-state transition for the whole app.
///
/// It captures the frame that is on screen, puts that still frame over the
/// interface, applies the change (theme or language) and then takes the cover
/// away: a circle grows from the tapped control for a theme, or the old locale
/// fades out for a language. The cover goes on before the change, so the new
/// state is never seen for a frame and then hidden again: that flash was the
/// shake at every switch. The capture is capped at pixel ratio 2. Under the
/// system «reduce animations» setting the change simply applies.
abstract final class SnapshotTransition {
  static final GlobalKey boundaryKey = GlobalKey(debugLabel: 'app-snapshot');

  static Offset? _lastPointer;
  static bool _running = false;

  /// Remembers where the last pointer touched, so the reveal grows from the
  /// control that started it.
  static void notePointer(Offset position) => _lastPointer = position;

  static Offset? get lastPointer => _lastPointer;

  static Future<void> run(
    BuildContext context, {
    required Future<void> Function() apply,
    SnapshotRevealMode mode = SnapshotRevealMode.circle,
    Offset? origin,
  }) async {
    if (_running || prefersReducedMotion(context)) {
      await apply();
      return;
    }
    final OverlayState? overlay = Overlay.maybeOf(context, rootOverlay: true);
    final RenderObject? object =
        boundaryKey.currentContext?.findRenderObject();
    final RenderRepaintBoundary? boundary =
        object is RenderRepaintBoundary ? object : null;
    if (overlay == null || boundary == null) {
      await apply();
      return;
    }
    final double ratio =
        MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0);
    final Size size = MediaQuery.sizeOf(context);
    final double top = MediaQuery.viewPaddingOf(context).top;
    final Offset center =
        origin ??
        _lastPointer ??
        Offset(size.width / 2, top + AppSpacing.xxl * 2);
    ui.Image? image;
    try {
      image = await boundary.toImage(pixelRatio: ratio);
    } on Object {
      image = null;
    }
    if (image == null) {
      await apply();
      return;
    }

    final ui.Image captured = image;
    // The exact place the capture belongs: the still frame keeps the size and
    // the position it had on screen, so nothing jumps when it appears.
    final Rect frame = boundary.localToGlobal(Offset.zero) & boundary.size;
    _running = true;
    final ValueNotifier<bool> ready = ValueNotifier<bool>(false);
    bool finished = false;
    late OverlayEntry entry;

    void finish() {
      if (finished) return;
      finished = true;
      if (entry.mounted) entry.remove();
      captured.dispose();
      ready.dispose();
      _running = false;
    }

    entry = OverlayEntry(
      builder: (BuildContext context) => _SnapshotReveal(
        image: captured,
        frame: frame,
        size: size,
        origin: center,
        mode: mode,
        ready: ready,
        onDone: finish,
      ),
    );
    // Cover the screen first. The inserted entry and the state change paint in
    // the same frame, so only the still frame is seen until the reveal starts.
    overlay.insert(entry);
    try {
      await apply();
    } on Object catch (error, stack) {
      finish();
      Error.throwWithStackTrace(error, stack);
    }
    if (finished || !overlay.mounted) {
      finish();
      return;
    }
    // The new state has been built: let the reveal take the cover away.
    ready.value = true;
  }
}

/// Visible for tests: whether a reveal is on screen.
bool get snapshotTransitionRunning => SnapshotTransition._running;

class _SnapshotReveal extends StatefulWidget {
  const _SnapshotReveal({
    required this.image,
    required this.frame,
    required this.size,
    required this.origin,
    required this.mode,
    required this.ready,
    required this.onDone,
  });

  final ui.Image image;
  final Rect frame;
  final Size size;
  final Offset origin;
  final SnapshotRevealMode mode;
  final ValueListenable<bool> ready;
  final VoidCallback onDone;

  @override
  State<_SnapshotReveal> createState() => _SnapshotRevealState();
}

class _SnapshotRevealState extends State<_SnapshotReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: switch (widget.mode) {
      SnapshotRevealMode.circle => const Duration(milliseconds: 500),
      SnapshotRevealMode.fade => const Duration(milliseconds: 300),
    },
  );

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((AnimationStatus status) {
      if (status == AnimationStatus.completed) widget.onDone();
    });
    widget.ready.addListener(_startWhenReady);
    _startWhenReady();
  }

  void _startWhenReady() {
    if (!widget.ready.value || _controller.isAnimating) return;
    widget.ready.removeListener(_startWhenReady);
    _controller.forward();
  }

  @override
  void dispose() {
    widget.ready.removeListener(_startWhenReady);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _RevealPainter(
              image: widget.image,
              frame: widget.frame,
              size: widget.size,
              origin: widget.origin,
              mode: widget.mode,
              progress: CurvedAnimation(
                parent: _controller,
                curve: Curves.easeInOut,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RevealPainter extends CustomPainter {
  _RevealPainter({
    required this.image,
    required this.frame,
    required this.size,
    required this.origin,
    required this.mode,
    required this.progress,
  }) : super(repaint: progress);

  final ui.Image image;
  final Rect frame;
  final Size size;
  final Offset origin;
  final SnapshotRevealMode mode;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final Rect screen = Offset.zero & canvasSize;
    final double t = progress.value.clamp(0.0, 1.0);
    if (mode == SnapshotRevealMode.circle) {
      final double far = <Offset>[
        origin,
        screen.topRight,
        screen.bottomLeft,
        screen.bottomRight,
      ].map((Offset point) => (point - origin).distance).reduce(
        (double a, double b) => a > b ? a : b,
      );
      final Path hole = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(screen)
        ..addOval(Rect.fromCircle(center: origin, radius: t * far));
      canvas.save();
      canvas.clipPath(hole);
      _draw(canvas);
      canvas.restore();
      return;
    }
    // A short, bounded cross-fade of the still frame.
    canvas.saveLayer(screen, Paint()..color = Color.fromRGBO(0, 0, 0, 1 - t));
    _draw(canvas);
    canvas.restore();
  }

  void _draw(Canvas canvas) {
    paintImage(
      canvas: canvas,
      rect: frame,
      image: image,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(covariant _RevealPainter oldDelegate) =>
      oldDelegate.image != image ||
      oldDelegate.frame != frame ||
      oldDelegate.origin != origin ||
      oldDelegate.mode != mode;
}

/// Wraps the app in the boundary the transition captures, and remembers the
/// pointer that started a change.
class SnapshotBoundary extends StatelessWidget {
  const SnapshotBoundary({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (PointerDownEvent event) =>
          SnapshotTransition.notePointer(event.position),
      child: RepaintBoundary(
        key: SnapshotTransition.boundaryKey,
        child: child,
      ),
    );
  }
}
