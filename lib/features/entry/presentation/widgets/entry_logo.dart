import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Geometry shared by the native splash resource and the Flutter entry stage:
/// a 158 dp mark centred on the screen, then a 64 dp mark at the top of the
/// stage, below the status bar inset, as the compact persistent header.
abstract final class EntryLogoGeometry {
  static const double splashSize = 158;
  static const double headerSize = 64;
  static const double headerTopGap = 12;
  static const double headerBottomGap = 12;

  static Rect splashRect(Size stage) {
    final double x = ((stage.width - splashSize) / 2).roundToDouble();
    final double y = ((stage.height - splashSize) / 2).roundToDouble();
    return Rect.fromLTWH(x, y, splashSize, splashSize);
  }

  static Rect headerRect(Size stage, double topInset) {
    final double x = ((stage.width - headerSize) / 2).roundToDouble();
    final double y = (topInset + headerTopGap).roundToDouble();
    return Rect.fromLTWH(x, y, headerSize, headerSize);
  }

  /// Integer-aligned interpolation between the splash and header positions.
  static Rect lerp(Rect from, Rect to, double t) {
    final Rect raw = Rect.lerp(from, to, t)!;
    return Rect.fromLTWH(
      raw.left.roundToDouble(),
      raw.top.roundToDouble(),
      raw.width.roundToDouble(),
      raw.height.roundToDouble(),
    );
  }

  static double contentTop(Size stage, double topInset) =>
      headerRect(stage, topInset).bottom + headerBottomGap;
}

/// Draws the transparent mark with one paint whose alpha is the fade value.
///
/// There is no Opacity or FadeTransition wrapper and no saveLayer around the
/// logo: outside the mark's own shape every background pixel stays untouched
/// at every alpha, so the plate can never change shade while it fades.
class EntryLogo extends StatelessWidget {
  const EntryLogo({required this.image, required this.alpha, super.key});

  final ui.Image? image;
  final double alpha;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: EntryLogoPainter(image: image, alpha: alpha),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class EntryLogoPainter extends CustomPainter {
  const EntryLogoPainter({required this.image, required this.alpha});

  final ui.Image? image;
  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    final ui.Image? source = image;
    if (source == null) return;
    final double a = alpha.clamp(0.0, 1.0);
    final Paint paint = Paint()
      ..filterQuality = FilterQuality.high
      ..isAntiAlias = true
      ..colorFilter = ColorFilter.mode(
        Color.fromRGBO(255, 255, 255, a),
        BlendMode.modulate,
      );
    canvas.drawImageRect(
      source,
      Rect.fromLTWH(0, 0, source.width.toDouble(), source.height.toDouble()),
      Offset.zero & size,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant EntryLogoPainter oldDelegate) =>
      oldDelegate.image != image || oldDelegate.alpha != alpha;
}
