import 'package:anilord/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Shares the floating dock's visibility with the pages inside the shell.
///
/// The dock is a pure overlay: it never reserves layout space. Each scrollable
/// asks this scope for its bottom padding instead. While the dock is visible
/// the padding keeps the last item above the capsule; while it is hidden only
/// the system safe-area inset remains, so content scrolls to the very bottom
/// edge behind the transparent navigation bar.
class DockInsetScope extends InheritedWidget {
  const DockInsetScope({
    required this.visibility,
    required this.safeBottom,
    required super.child,
    super.key,
  });

  /// `1` when the dock is fully visible, `0` when it is fully hidden.
  final Animation<double> visibility;

  /// The device's bottom safe-area inset.
  final double safeBottom;

  static DockInsetScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DockInsetScope>();

  /// Height of the capsule plus its margins and the safe area.
  static double reservedHeight(BuildContext context) =>
      AppNavBar.height +
      AppSpacing.sm * 2 +
      MediaQuery.viewPaddingOf(context).bottom;

  /// Bottom padding for a scrollable, at one point of the dock animation.
  static double paddingFor({
    required double visibility,
    required double safeBottom,
    double extra = 0,
  }) {
    const double dockHeight = AppNavBar.height + AppSpacing.sm * 2;
    final double reserved = dockHeight + safeBottom + extra;
    final double hidden = safeBottom + extra;
    return hidden + (reserved - hidden) * visibility.clamp(0.0, 1.0);
  }

  /// Bottom padding for a scrollable that lives outside the shell (no dock):
  /// only the safe-area inset plus any extra spacing.
  static double outsidePadding(BuildContext context, {double extra = 0}) =>
      MediaQuery.viewPaddingOf(context).bottom + extra;

  @override
  bool updateShouldNotify(DockInsetScope oldWidget) =>
      visibility != oldWidget.visibility || safeBottom != oldWidget.safeBottom;
}

/// Rebuilds a scroll view as the dock moves, so its bottom padding follows the
/// capsule smoothly and collapses to the safe-area inset when it hides.
class DockInsetBuilder extends StatelessWidget {
  const DockInsetBuilder({
    required this.builder,
    this.extra = 0,
    this.outside = false,
    super.key,
  });

  final Widget Function(BuildContext context, double bottom) builder;

  /// Extra space kept below the last item.
  final double extra;

  /// True for pages without the dock: only the safe-area inset is used.
  final bool outside;

  @override
  Widget build(BuildContext context) {
    final DockInsetScope? scope = DockInsetScope.maybeOf(context);
    if (scope == null) {
      return builder(
        context,
        DockInsetScope.outsidePadding(context, extra: extra),
      );
    }
    if (outside) {
      return builder(
        context,
        DockInsetScope.paddingFor(
          visibility: 0,
          safeBottom: scope.safeBottom,
          extra: extra,
        ),
      );
    }
    return AnimatedBuilder(
      animation: scope.visibility,
      builder: (BuildContext context, Widget? child) => builder(
        context,
        DockInsetScope.paddingFor(
          visibility: scope.visibility.value,
          safeBottom: scope.safeBottom,
          extra: extra,
        ),
      ),
    );
  }
}
