import 'dart:ui';

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';

/// The floating pill navigation bar: a blurred, translucent surface hovering
/// above the content, carrying the four tabs of the app behind one sliding
/// pill.
class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({
    required this.navigationShell,
    this.onSelected,
    super.key,
  });

  final StatefulNavigationShell navigationShell;

  /// Overrides the default branch switch, so the shell can turn a tap on the
  /// active tab into a scroll to the top.
  final ValueChanged<int>? onSelected;

  /// Vertical space the bar occupies, including its margins and the device safe
  /// area, so screen content can stay clear of it.
  static double reservedHeight(BuildContext context) =>
      AppNavBar.height +
      AppSpacing.sm * 2 +
      MediaQuery.viewPaddingOf(context).bottom;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: AppSpacing.md,
        end: AppSpacing.md,
        bottom: MediaQuery.viewPaddingOf(context).bottom + AppSpacing.sm,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: AppRadii.pillShape,
          boxShadow: AppShadows.floating(theme.brightness),
        ),
        child: ClipRRect(
          borderRadius: AppRadii.pillShape,
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: AppNavBar.blur,
              sigmaY: AppNavBar.blur,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surface.withValues(
                  alpha: isDark
                      ? AppNavBar.surfaceAlphaDark
                      : AppNavBar.surfaceAlphaLight,
                ),
                borderRadius: AppRadii.pillShape,
                border: isDark
                    ? Border.all(
                        color: scheme.outlineVariant.withValues(
                          alpha: AppNavBar.borderAlpha,
                        ),
                        width: AppNavBar.borderWidth,
                      )
                    : null,
              ),
              child: NavBarContent(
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
          ),
        ),
      ),
    );
  }
}

/// The destinations, in the order the shell branches are declared.
const List<({IconData icon, IconData activeIcon})> _destinations =
    <({IconData icon, IconData activeIcon})>[
      (icon: PhosphorIconsRegular.sparkle, activeIcon: PhosphorIconsFill.sparkle),
      (icon: PhosphorIconsRegular.compass, activeIcon: PhosphorIconsFill.compass),
      (icon: PhosphorIconsRegular.books, activeIcon: PhosphorIconsFill.books),
      (
        icon: PhosphorIconsRegular.gearSix,
        activeIcon: PhosphorIconsFill.gearSix,
      ),
    ];

/// The bar itself: one pill springs from tab to tab, the icon crossfades from
/// the regular weight to the fill weight with a small pop, and the label of
/// the selected tab unfolds inside its own fixed slot — so nothing ever shifts
/// sideways.
class NavBarContent extends StatefulWidget {
  const NavBarContent({
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  State<NavBarContent> createState() => _NavBarContentState();
}

class _NavBarContentState extends State<NavBarContent>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slide = AnimationController.unbounded(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
  );

  int? _target;

  @override
  void didUpdateWidget(NavBarContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex == widget.selectedIndex) return;
    _springTo(widget.selectedIndex);
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  /// A slightly under-damped spring: it arrives quickly and settles with one
  /// small overshoot instead of stopping dead.
  void _springTo(int index) {
    if (_target == index) return;
    _target = index;
    _slide.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 340, damping: 26),
        _slide.value,
        index.toDouble(),
        0,
      ),
    );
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
    final Color inactive = scheme.onSurfaceVariant.withValues(
      alpha: AppNavBar.inactiveIconAlpha,
    );
    final int count = widget.labels.length.clamp(1, _destinations.length);

    return SizedBox(
      height: AppNavBar.height,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          const double inset = AppSpacing.xs;
          final double slot =
              (constraints.maxWidth - inset * 2) / count;
          return Stack(
            children: <Widget>[
              AnimatedBuilder(
                animation: _slide,
                builder: (BuildContext context, Widget? child) {
                  final double position = _slide.value.clamp(0.0, count - 1.0);
                  return PositionedDirectional(
                    start: inset + position * slot + 2,
                    width: slot - 4,
                    top: AppSpacing.xxs + 2,
                    height: AppNavBar.height - AppSpacing.xxs * 2 - 4,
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
                    borderRadius: AppRadii.pillShape,
                  ),
                ),
              ),
              Row(
                children: <Widget>[
                  for (int index = 0; index < count; index++)
                    Expanded(
                      child: _tab(
                        index: index,
                        label: widget.labels[index],
                        selected: index == widget.selectedIndex,
                        activeColor: scheme.primary,
                        inactiveColor: inactive,
                        theme: theme,
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _tab({
    required int index,
    required String label,
    required bool selected,
    required Color activeColor,
    required Color inactiveColor,
    required ThemeData theme,
  }) {
    final ({IconData icon, IconData activeIcon}) destination =
        _destinations[index];
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: InkResponse(
          onTap: () => _select(index),
          radius: AppNavBar.height / 2,
          containedInkWell: false,
          highlightShape: BoxShape.circle,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                _AnimatedNavIcon(
                  active: selected,
                  icon: destination.icon,
                  activeIcon: destination.activeIcon,
                  activeColor: activeColor,
                  inactiveColor: inactiveColor,
                ),
                AnimatedSwitcher(
                  duration: AppDurations.tabSwitch,
                  switchInCurve: AppCurves.standard,
                  switchOutCurve: AppCurves.standard,
                  transitionBuilder: (
                    Widget child,
                    Animation<double> animation,
                  ) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(-0.12, 0),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: selected
                      ? Padding(
                          key: const ValueKey<String>('label'),
                          padding: const EdgeInsetsDirectional.only(
                            start: AppSpacing.xs,
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 64),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.center,
                              child: Text(
                                label,
                                maxLines: 1,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: activeColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        )
                      : const SizedBox.shrink(
                          key: ValueKey<String>('no-label'),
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

/// Swaps the regular icon for the fill weight as a tab becomes active, with a
/// small pop as it lands.
class _AnimatedNavIcon extends StatelessWidget {
  const _AnimatedNavIcon({
    required this.active,
    required this.icon,
    required this.activeIcon,
    required this.activeColor,
    required this.inactiveColor,
  });

  final bool active;
  final IconData icon;
  final IconData activeIcon;
  final Color activeColor;
  final Color inactiveColor;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppDurations.fast,
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: AppCurves.standard,
      transitionBuilder: (Widget child, Animation<double> animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.78, end: 1).animate(animation),
          child: child,
        ),
      ),
      child: Icon(
        active ? activeIcon : icon,
        key: ValueKey<bool>(active),
        size: AppNavBar.iconSize,
        color: active ? activeColor : inactiveColor,
      ),
    );
  }
}
