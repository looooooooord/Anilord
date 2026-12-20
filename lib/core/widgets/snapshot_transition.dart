import 'dart:ui' as ui;

import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/motion.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

enum SnapshotRevealMode { circle, fade }

/// One snapshot-to-new-state transition for the whole app.
///
/// It captures the frame that is on screen, applies the change (theme or
/// language), then paints the captured frame over the new one: a circle grows
/// from the tapped control for a theme, or the old locale cross-fades away for
/// a language. The capture is capped at pixel ratio 2. Under the system
/// «reduce animations» setting the change simply applies.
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
    final RenderObject? object = boundaryKey.currentContext?.findRenderObject();
    final RenderRepaintBoundary? boundary = object is RenderRepaintBoundary
        ? object
        : null;
    final double ratio = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0);
    final Size size = MediaQuery.sizeOf(context);
    final double top = MediaQuery.viewPaddingOf(context).top;
    final Offset center =
        origin ??
        _lastPointer ??
        Offset(size.width / 2, top + AppSpacing.xxl * 2);
    ui.Image? image;
    if (boundary != null) {
      try {
        image = await boundary.toImage(pixelRatio: ratio);
      } on Object {
        image = null;
      }
    }

    await apply();
    if (image == null || overlay == null) {
      image?.dispose();
      return;
    }
    _running = true;
    final ui.Image captured = image;
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (BuildContext context) => _SnapshotReveal(
        image: captured,
        origin: center,
        mode: mode,
        onDone: () {
          if (entry.mounted) entry.remove();
          captured.dispose();
          _running = false;
        },
      ),
    );
    // The change has already scheduled a frame; insert the reveal right after
    // that frame paints, so the snapshot goes over the new theme and never
    // shows the old state twice.
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (!overlay.mounted) {
        captured.dispose();
        _running = false;
        return;
      }
      overlay.insert(entry);
    });
    WidgetsBinding.instance.scheduleFrame();
  }
}

/// Visible for tests: whether a reveal is on screen.
bool get snapshotTransitionRunning => SnapshotTransition._running;

class _SnapshotReveal extends StatefulWidget {
  const _SnapshotReveal({
    required this.image,
    required this.origin,
    required this.mode,
    required this.onDone,
  });

  final ui.Image image;
  final Offset origin;
  final SnapshotRevealMode mode;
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
  )..forward();

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((AnimationStatus status) {
      if (status == AnimationStatus.completed) widget.onDone();
    });
  }

  @override
  void dispose() {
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
    required this.origin,
    required this.mode,
    required this.progress,
  }) : super(repaint: progress);

  final ui.Image image;
  final Offset origin;
  final SnapshotRevealMode mode;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    final double t = progress.value.clamp(0.0, 1.0);
    if (mode == SnapshotRevealMode.circle) {
      final double far =
          <Offset>[
                origin,
                Offset(size.width, 0),
                Offset(0, size.height),
                Offset(size.width, size.height),
              ]
              .map((Offset point) => (point - origin).distance)
              .reduce((double a, double b) => a > b ? a : b);
      final Path hole = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(rect)
        ..addOval(Rect.fromCircle(center: origin, radius: t * far));
      canvas.save();
      canvas.clipPath(hole);
      _draw(canvas, rect);
      canvas.restore();
      return;
    }
    // A short, bounded cross-fade of the still frame.
    canvas.saveLayer(rect, Paint()..color = Color.fromRGBO(0, 0, 0, 1 - t));
    _draw(canvas, rect);
    canvas.restore();
  }

  void _draw(Canvas canvas, Rect rect) {
    paintImage(
      canvas: canvas,
      rect: rect,
      image: image,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.low,
    );
  }

  @override
  bool shouldRepaint(covariant _RevealPainter oldDelegate) =>
      oldDelegate.image != image ||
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
      child: RepaintBoundary(key: SnapshotTransition.boundaryKey, child: child),
    );
  }
}
