import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/motion.dart';

/// The Material 3 large title of a tab, as one pinned sliver: the title starts
/// at 28 and settles at 20 as the page scrolls under it, and the bar becomes
/// a small translucent blur with a hairline once anything is underneath.
///
/// The measurement comes from the delegate's `shrinkOffset`, so scrolling
/// rebuilds only this small header, not the page.
class LargeTitleHeader extends StatelessWidget {
  const LargeTitleHeader({
    required this.title,
    this.actions = const <Widget>[],
    this.blur = true,
    this.expandedHeight = 108,
    super.key,
  });

  final String title;
  final List<Widget> actions;
  final bool blur;
  final double expandedHeight;

  @override
  Widget build(BuildContext context) {
    final double topInset = MediaQuery.viewPaddingOf(context).top;
    return SliverPersistentHeader(
      pinned: true,
      delegate: _LargeTitleDelegate(
        title: title,
        actions: actions,
        blur: blur,
        topInset: topInset,
        expanded: topInset + expandedHeight,
        collapsed: topInset + kToolbarHeight,
        scheme: Theme.of(context).colorScheme,
      ),
    );
  }
}

class _LargeTitleDelegate extends SliverPersistentHeaderDelegate {
  _LargeTitleDelegate({
    required this.title,
    required this.actions,
    required this.blur,
    required this.topInset,
    required this.expanded,
    required this.collapsed,
    required this.scheme,
  });

  final String title;
  final List<Widget> actions;
  final bool blur;
  final double topInset;
  final double expanded;
  final double collapsed;

  /// The palette this bar is painted with. The box child of a persistent
  /// header is only rebuilt when the delegate says so, so the colours have to
  /// be part of that answer or a theme switch never reaches the bar.
  final ColorScheme scheme;

  @override
  double get maxExtent => expanded;

  @override
  double get minExtent => collapsed;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final ThemeData theme = Theme.of(context);
    final bool reduce = prefersReducedMotion(context);
    final double range = (expanded - collapsed).clamp(1, double.infinity);
    final double t = (shrinkOffset / range).clamp(0.0, 1.0);
    // A pinned header is the first sliver, so Flutter reports no overlap from
    // a previous sliver; its own scroll offset is what says content is under.
    final bool under = shrinkOffset > 4;
    final double titleSize = lerpDouble(28, 20, t) ?? 20;

    Widget background = ColoredBox(
      color: under
          ? scheme.surface.withValues(alpha: 0.86)
          : scheme.surface,
    );
    if (under && blur && !reduce) {
      background = ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: background,
        ),
      );
    }

    return Stack(
      children: <Widget>[
        Positioned.fill(child: background),
        if (under)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              height: 0.5,
              color: scheme.onSurface.withValues(alpha: 0.1),
            ),
          ),
        Positioned.fill(
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              top: topInset,
              start: AppSpacing.md,
              end: AppSpacing.xs,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Expanded(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(
                      bottom: AppSpacing.sm,
                    ),
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontSize: titleSize,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ),
                ...actions,
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  bool shouldRebuild(covariant _LargeTitleDelegate oldDelegate) =>
      oldDelegate.title != title ||
      oldDelegate.blur != blur ||
      oldDelegate.topInset != topInset ||
      oldDelegate.expanded != expanded ||
      oldDelegate.collapsed != collapsed ||
      oldDelegate.scheme != scheme ||
      !listEqualsWidgets(oldDelegate.actions, actions);
}

bool listEqualsWidgets(List<Widget> a, List<Widget> b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i].key != b[i].key) return false;
  }
  return true;
}

/// Pins one box under the large title, such as the search row or the section
/// tabs, with the same surface as the bar so content never shows through.
class PinnedBar extends StatelessWidget {
  const PinnedBar({required this.height, required this.child, super.key});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SliverPersistentHeader(
      pinned: true,
      delegate: _PinnedBarDelegate(
        height: height,
        child: child,
        scheme: Theme.of(context).colorScheme,
      ),
    );
  }
}

class _PinnedBarDelegate extends SliverPersistentHeaderDelegate {
  _PinnedBarDelegate({
    required this.height,
    required this.child,
    required this.scheme,
  });

  final double height;
  final Widget child;
  final ColorScheme scheme;

  @override
  double get maxExtent => height;

  @override
  double get minExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return ColoredBox(
      color: scheme.surface,
      child: Column(
        children: <Widget>[
          Expanded(child: child),
          if (overlapsContent)
            Container(
              height: 0.5,
              color: scheme.onSurface.withValues(alpha: 0.1),
            ),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _PinnedBarDelegate oldDelegate) =>
      oldDelegate.height != height ||
      oldDelegate.child != child ||
      oldDelegate.scheme != scheme;
}
