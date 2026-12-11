import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/motion.dart';

/// Opens the poster at full size: it grows out of its card, the page dims to
/// the artwork's own tint, pinch and double-tap zoom between 1× and 4×, and a
/// downward swipe closes it as the background fades.
Future<void> showPoster(
  BuildContext context, {
  required String url,
  required String tag,
  Color? tint,
}) {
  final bool reduce = prefersReducedMotion(context);
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      // The viewer paints its own veil; the route adds no second, opaque one.
      barrierColor: Colors.transparent,
      transitionDuration: reduce
          ? Duration.zero
          : const Duration(milliseconds: 280),
      reverseTransitionDuration: reduce
          ? Duration.zero
          : const Duration(milliseconds: 220),
      pageBuilder:
          (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
          ) => _PosterViewer(url: url, tag: tag, tint: tint),
      transitionsBuilder:
          (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) => FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: AppCurves.standard,
            ),
            child: child,
          ),
    ),
  );
}

class _PosterViewer extends StatefulWidget {
  const _PosterViewer({required this.url, required this.tag, this.tint});

  final String url;
  final String tag;
  final Color? tint;

  @override
  State<_PosterViewer> createState() => _PosterViewerState();
}

class _PosterViewerState extends State<_PosterViewer> {
  final TransformationController _zoom = TransformationController();

  double _drag = 0;
  bool _closing = false;

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  bool get _zoomed => _zoom.value.getMaxScaleOnAxis() > 1.01;

  void _onDragStart(DragStartDetails details) {
    if (_zoomed) return;
    _drag = 0;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_zoomed || _closing) return;
    _drag += details.delta.dy;
    if (_drag < 0) _drag = 0;
    setState(() {});
  }

  void _onDragEnd(DragEndDetails details) {
    if (_zoomed || _closing) return;
    final bool close =
        _drag > 120 || (details.velocity.pixelsPerSecond.dy > 700 && _drag > 40);
    if (close) {
      _closing = true;
      Navigator.of(context).maybePop();
      return;
    }
    setState(() => _drag = 0);
  }

  void _toggleZoom(TapDownDetails details) {
    if (_zoomed) {
      _zoom.value = Matrix4.identity();
      return;
    }
    const double scale = 2.4;
    final Offset at = details.localPosition;
    _zoom.value = Matrix4.identity()
      ..translateByDouble(-at.dx * (scale - 1), -at.dy * (scale - 1), 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    final double fade = (1 - (_drag / 360)).clamp(0.25, 1.0);
    final Color tint = widget.tint ?? Theme.of(context).colorScheme.surface;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: _onDragStart,
        onVerticalDragUpdate: _onDragUpdate,
        onVerticalDragEnd: _onDragEnd,
        child: ColoredBox(
          color: Colors.black.withValues(alpha: 0.92 * fade),
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        colors: <Color>[
                          tint.withValues(alpha: 0.22 * fade),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Center(
                child: Transform.translate(
                  offset: Offset(0, _drag),
                  child: Hero(
                    tag: widget.tag,
                    child: GestureDetector(
                      onDoubleTapDown: _toggleZoom,
                      onDoubleTap: () {},
                      child: InteractiveViewer(
                        transformationController: _zoom,
                        minScale: 1,
                        maxScale: 4,
                        child: Image(
                          image: ResizeImage(
                            NetworkImage(widget.url),
                            width: 1200,
                            allowUpscaling: false,
                          ),
                          fit: BoxFit.contain,
                          errorBuilder:
                              (
                                BuildContext context,
                                Object error,
                                StackTrace? stack,
                              ) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                top: MediaQuery.viewPaddingOf(context).top + AppSpacing.xs,
                end: AppSpacing.md,
                child: _CloseButton(onPressed: () => Navigator.of(context).pop()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return IconButton(
      onPressed: onPressed,
      tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
      style: IconButton.styleFrom(
        backgroundColor: scheme.surface.withValues(alpha: 0.55),
        foregroundColor: scheme.onSurface,
      ),
      icon: const Icon(PhosphorIconsRegular.x, size: 20),
    );
  }
}
