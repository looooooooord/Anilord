import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:motor/motor.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/floating_nav_bar.dart';

/// The tablet navigation: the same four destinations as the floating bar, on a
/// standing rail at the start of the window — the right side in Arabic.
///
/// It uses the bar's surface, hairline, tint and motor spring, so a tablet
/// reads as the same app, not a second one.
class AdaptiveNavRail extends StatelessWidget {
  const AdaptiveNavRail({
    required this.navigationShell,
    this.onSelected,
    super.key,
  });

  final StatefulNavigationShell navigationShell;
  final ValueChanged<int>? onSelected;

  static const double width = 96;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isDark = theme.brightness == Brightness.dark;
    final AppLocalizations l10n = AppLocalizations.of(context);

    return Container(
      width: width,
      decoration: BoxDecoration(
        color: scheme.surface.withValues(
          alpha: isDark
              ? AppNavBar.surfaceAlphaDark
              : AppNavBar.surfaceAlphaLight,
        ),
        border: BorderDirectional(
          end: BorderSide(
            color: scheme.outlineVariant.withValues(
              alpha: AppNavBar.borderAlpha,
            ),
            width: AppNavBar.borderWidth,
          ),
        ),
      ),
      child: SafeArea(
        right: false,
        left: false,
        child: NavRailContent(
          labels: <String>[
            l10n.latestTab,
            l10n.exploreTab,
            l10n.libraryTab,
            l10n.settingsTab,
          ],
          selectedIndex: navigationShell.currentIndex,
          onSelected:
              onSelected ??
              (int index) => navigationShell.goBranch(
                index,
                initialLocation: index == navigationShell.currentIndex,
              ),
        ),
      ),
    );
  }
}

/// The rail body: one pill springs from slot to slot, and the selected label
/// stays visible under every icon so the rail never needs a tooltip to read.
class NavRailContent extends StatefulWidget {
  const NavRailContent({
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  State<NavRailContent> createState() => _NavRailContentState();
}

class _NavRailContentState extends State<NavRailContent>
    with SingleTickerProviderStateMixin {
  late final SingleMotionController _slide = SingleMotionController(
    motion: const MaterialSpringMotion.expressiveSpatialDefault(),
    vsync: this,
    initialValue: widget.selectedIndex.toDouble(),
  );

  int? _target;

  @override
  void didUpdateWidget(NavRailContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex == widget.selectedIndex) return;
    _springTo(widget.selectedIndex);
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  void _springTo(int index) {
    if (_target == index) return;
    _target = index;
    _slide.animateTo(index.toDouble());
  }

  void _select(int index) {
    if (index == widget.selectedIndex) {
      widget.onSelected(index);
      return;
    }
    HapticFeedback.selectionClick();
    _springTo(index);
    widget.onSelected(index);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isDark = theme.brightness == Brightness.dark;
    final int count = widget.labels.length.clamp(1, navBarDestinations.length);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        const double item = 84;
        final double top = AppSpacing.sm;
        return Stack(
          children: <Widget>[
            AnimatedBuilder(
              animation: _slide,
              builder: (BuildContext context, Widget? child) {
                final double position = _slide.value.clamp(0.0, count - 1.0);
                return PositionedDirectional(
                  start: AppSpacing.sm,
                  end: AppSpacing.sm,
                  top: top + position * item + 4,
                  height: item - 8,
                  child: child!,
                );
              },
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(
                    alpha: isDark
                        ? AppNavBar.highlightAlphaDark
                        : AppNavBar.highlightAlphaLight,
                  ),
                  borderRadius: AppRadii.largeShape,
                ),
              ),
            ),
            Column(
              children: <Widget>[
                SizedBox(height: top),
                for (int index = 0; index < count; index++)
                  SizedBox(
                    height: item,
                    child: _railTab(
                      index: index,
                      label: widget.labels[index],
                      selected: index == widget.selectedIndex,
                      theme: theme,
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _railTab({
    required int index,
    required String label,
    required bool selected,
    required ThemeData theme,
  }) {
    final ColorScheme scheme = theme.colorScheme;
    final ({IconData icon, IconData activeIcon}) destination =
        navBarDestinations[index];
    final Color inactive = scheme.onSurfaceVariant.withValues(
      alpha: AppNavBar.inactiveIconAlpha,
    );

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: InkResponse(
          onTap: () => _select(index),
          radius: 44,
          containedInkWell: false,
          highlightShape: BoxShape.rectangle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                AnimatedSwitcher(
                  duration: AppDurations.fast,
                  switchInCurve: Curves.easeOutBack,
                  switchOutCurve: AppCurves.standard,
                  transitionBuilder:
                      (Widget child, Animation<double> animation) =>
                          FadeTransition(
                            opacity: animation,
                            child: ScaleTransition(
                              scale: Tween<double>(
                                begin: 0.8,
                                end: 1,
                              ).animate(animation),
                              child: child,
                            ),
                          ),
                  child: Icon(
                    selected ? destination.activeIcon : destination.icon,
                    key: ValueKey<bool>(selected),
                    size: AppNavBar.iconSize,
                    color: selected ? scheme.primary : inactive,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: selected ? scheme.primary : inactive,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
