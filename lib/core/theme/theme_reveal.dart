import 'dart:ui';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// The appearance change: the new theme opens as a circle from the centre of
/// the screen over the canvas of the old one.
///
/// Nothing is captured. The live tree draws itself with the new tokens and is
/// clipped while the circle grows, so scrolling, typing and the page below the
/// change keep working during the reveal.
class ThemeReveal extends StatefulWidget {
  const ThemeReveal({required this.child, this.origin, super.key});

  final Widget child;

  /// Optional origin for the spread circle. Falls back to the centre when null.
  final Offset? origin;

  @override
  State<ThemeReveal> createState() => _ThemeRevealState();
}

class _ThemeRevealState extends State<ThemeReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppDurations.themeReveal,
    value: 1,
  );

  /// The canvas the current appearance paints, kept so the next change knows
  /// what colour to reveal away from.
  Color? _canvas;
  Brightness? _brightness;

  /// The canvas shown under the opening circle.
  Color? _fromCanvas;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ThemeData theme = Theme.of(context);
    final Color canvas = theme.scaffoldBackgroundColor;
    if (_canvas == null) {
      _canvas = canvas;
      _brightness = theme.brightness;
      return;
    }
    if (canvas == _canvas && theme.brightness == _brightness) return;
    _fromCanvas = _canvas;
    _canvas = canvas;
    _brightness = theme.brightness;
    final bool reduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _controller.value = 1;
      return;
    }
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (BuildContext context, Widget? child) {
        final Color? from = _fromCanvas;
        if (_controller.value >= 1 || from == null || child == null) {
          return child ?? const SizedBox.shrink();
        }
        final Size size = MediaQuery.sizeOf(context);
        final Offset centre = widget.origin ?? size.center(Offset.zero);
        final double reach = _reach(centre, size);
        final double radius =
            reach * Curves.easeOutCubic.transform(_controller.value);
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ColoredBox(color: from),
            ClipPath(
              clipper: _CircleClipper(centre: centre, radius: radius),
              child: child,
            ),
          ],
        );
      },
    );
  }

  /// The distance from the centre to the farthest corner, so the circle always
  /// covers the whole screen when it is full.
  static double _reach(Offset centre, Size size) {
    final double dx = centre.dx > size.width - centre.dx
        ? centre.dx
        : size.width - centre.dx;
    final double dy = centre.dy > size.height - centre.dy
        ? centre.dy
        : size.height - centre.dy;
    return Offset(dx, dy).distance;
  }
}

class _CircleClipper extends CustomClipper<Path> {
  const _CircleClipper({required this.centre, required this.radius});

  final Offset centre;
  final double radius;

  @override
  Path getClip(Size size) => Path()
    ..addOval(Rect.fromCircle(center: centre, radius: radius));

  @override
  bool shouldReclip(_CircleClipper oldClipper) =>
      oldClipper.radius != radius || oldClipper.centre != centre;
}
