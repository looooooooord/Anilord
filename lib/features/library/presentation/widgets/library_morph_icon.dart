import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/utils/motion.dart';

/// The library mark of a title: an outline bookmark that becomes the filled
/// icon of its section when the work is added, with one quick pop and a soft
/// ring. Removing it simply fades back. Under reduce-motion it crossfades.
class LibraryMorphIcon extends StatefulWidget {
  const LibraryMorphIcon({
    required this.active,
    required this.activeIcon,
    this.size = 22,
    this.inactiveColor,
    super.key,
  });

  final bool active;
  final IconData activeIcon;
  final double size;
  final Color? inactiveColor;

  @override
  State<LibraryMorphIcon> createState() => _LibraryMorphIconState();
}

class _LibraryMorphIconState extends State<LibraryMorphIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  @override
  void didUpdateWidget(covariant LibraryMorphIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active &&
        widget.active &&
        !prefersReducedMotion(context)) {
      _pop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool reduce = prefersReducedMotion(context);

    final Widget icon = AnimatedSwitcher(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (Widget child, Animation<double> animation) =>
          FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.7, end: 1).animate(animation),
              child: child,
            ),
          ),
      child: Icon(
        widget.active ? widget.activeIcon : PhosphorIconsRegular.bookmarkSimple,
        key: ValueKey<bool>(widget.active),
        size: widget.size,
        color: widget.active
            ? scheme.primary
            : (widget.inactiveColor ?? scheme.onSurface),
      ),
    );

    if (reduce) return icon;

    return AnimatedBuilder(
      animation: _pop,
      builder: (BuildContext context, Widget? child) {
        final double t = _pop.value;
        final double scale = 1 + math.sin(t * math.pi) * 0.15;
        final double ring = t > 0 && t < 1 ? (1 - t) : 0;
        return SizedBox(
          width: widget.size + 2,
          height: widget.size + 2,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: <Widget>[
              if (ring > 0)
                Transform.scale(
                  scale: 1 + (1 - ring) * 0.9,
                  child: Container(
                    width: widget.size + 4,
                    height: widget.size + 4,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: scheme.primary.withValues(alpha: ring * 0.45),
                        width: 1,
                      ),
                    ),
                  ),
                ),
              Transform.scale(scale: scale, child: child),
            ],
          ),
        );
      },
      child: icon,
    );
  }
}
