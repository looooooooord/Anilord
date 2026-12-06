import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/motion.dart';

/// A small translucent bar that appears once content is scrolling underneath
/// it: a 12-sigma blur over the bar's own area and a 0.5px hairline. Under
/// reduce-motion it is opaque and simply fades in.
class GlassTopBar extends StatelessWidget {
  const GlassTopBar({
    required this.title,
    required this.visible,
    this.blur = true,
    super.key,
  });

  final String title;
  final bool visible;
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double topInset = MediaQuery.viewPaddingOf(context).top;
    final bool reduce = prefersReducedMotion(context);

    Widget surface = ColoredBox(
      color: scheme.surface.withValues(alpha: 0.9),
      child: Align(
        alignment: AlignmentDirectional.bottomStart,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
        ),
      ),
    );
    if (blur && !reduce) {
      surface = ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: surface,
        ),
      );
    }

    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: motionDuration(context, AppDurations.fast),
        child: SizedBox(
          height: topInset + 56,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: scheme.onSurface.withValues(alpha: 0.1),
                  width: 0.5,
                ),
              ),
            ),
            child: Column(
              children: <Widget>[
                SizedBox(height: topInset),
                Expanded(child: surface),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
