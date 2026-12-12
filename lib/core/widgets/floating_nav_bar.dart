import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/layout/adaptive.dart';
import 'package:anilord/core/theme/app_tokens.dart';

/// The app's only navigation control: a small floating capsule with one icon
/// per tab.
///
/// The capsule is centred and only as wide as its four tabs — it never spans
/// the screen. It sits on a lightly translucent surface. A small blur is drawn
/// behind the capsule alone; the rest of the page is never filtered.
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

  /// The bottom system inset the dock trusts.
  ///
  /// A navigation bar is never taller than a thumb. A value past that is a
  /// keyboard height that stayed behind in `viewPadding` after the keyboard
  /// closed, which happens on some Android devices under edge-to-edge.
  /// Trusting it lifted the dock into the middle of the page and reserved a
  /// whole screen of empty space under every list, so a broken value is
  /// dropped instead.
  static double bottomInset(BuildContext context) {
    final double inset = MediaQuery.viewPaddingOf(context).bottom;
    if (!inset.isFinite || inset <= 0 || inset > _maxBottomInset) return 0;
    return inset;
  }

  static const double _maxBottomInset = 100;

  /// Vertical space the dock needs, including its margin and the safe area, so
  /// content and toasts can stay clear of it. A side rail takes no floor space.
  static double reservedHeight(BuildContext context) {
    final MediaQueryData media = MediaQuery.of(context);
    if (AppBreakpoints.usesSideRail(media.size.width)) {
      return AppSpacing.md + bottomInset(context);
    }
    return MinimalDock.height + 12 + bottomInset(context);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return FloatingDockSlot(
      child: MinimalDock(
        labels: _labels(l10n),
        selectedIndex: navigationShell.currentIndex,
        onSelected:
            onSelected ??
            (int index) => navigationShell.goBranch(
              index,
              initialLocation: index == navigationShell.currentIndex,
            ),
      ),
    );
  }
}

/// Places [child] on the floor of its parent: the page margins, the system
/// inset and a 12dp gap.
///
/// The slot is exactly as tall as the dock. A plain `Center` inside the
/// shell's `Align(bottomCenter)` took every available pixel of height and
/// centred the capsule in it, which painted the dock in the middle of the
/// screen; [Align] with `heightFactor: 1` keeps the slot at the dock's own
/// height, so the shell's own alignment puts it at the bottom.
class FloatingDockSlot extends StatelessWidget {
  const FloatingDockSlot({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: AppSpacing.md,
        end: AppSpacing.md,
        bottom: FloatingNavBar.bottomInset(context) + 12,
      ),
      child: Align(
        alignment: AlignmentDirectional.bottomCenter,
        heightFactor: 1,
        child: child,
      ),
    );
  }
}

/// The horizontal capsule, without page margins. Kept as the shell's stable
/// entry point and used by the tests.
class NavBarContent extends StatelessWidget {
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
  Widget build(BuildContext context) => MinimalDock(
    labels: labels,
    selectedIndex: selectedIndex,
    onSelected: onSelected,
  );
}

List<String> _labels(AppLocalizations l10n) => <String>[
  l10n.latestTab,
  l10n.exploreTab,
  l10n.libraryTab,
  l10n.settingsTab,
];

/// The destinations, in the order the shell branches are declared. The bottom
/// dock and the tablet rail share them, so the two can never drift apart.
const List<({IconData icon, IconData activeIcon})> navBarDestinations =
    <({IconData icon, IconData activeIcon})>[
      (icon: PhosphorIconsRegular.house, activeIcon: PhosphorIconsFill.house),
      (
        icon: PhosphorIconsRegular.compass,
        activeIcon: PhosphorIconsFill.compass,
      ),
      (
        icon: PhosphorIconsRegular.bookmarks,
        activeIcon: PhosphorIconsFill.bookmarks,
      ),
      (
        icon: PhosphorIconsRegular.gearSix,
        activeIcon: PhosphorIconsFill.gearSix,
      ),
    ];

/// The dock itself. One component for the phone capsule and the wide-screen
/// rail: [axis] only changes the direction the tabs are laid out in.
///
/// A tab is 24px icon, no label, a 48px target and a shared `Semantics` label.
/// The active tab alone changes: filled weight, brand colour, a 1.12 scale.
class MinimalDock extends StatelessWidget {
  const MinimalDock({
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    this.axis = Axis.horizontal,
    super.key,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Axis axis;

  static const double height = 56;
  static const double itemSize = 64;
  static const double iconSize = 24;
  static const double _inset = 4;
  static const Duration _motion = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool amoled = theme.scaffoldBackgroundColor.computeLuminance() < 0.02;
    final bool horizontal = axis == Axis.horizontal;
    final int count = labels.length.clamp(1, navBarDestinations.length);

    final Widget capsule = ClipRRect(
      borderRadius: AppRadii.pillShape,
      child: BackdropFilter(
        // Behind the capsule only, and weak: the page stays sharp under it.
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: amoled ? 0.94 : 0.82),
            borderRadius: AppRadii.pillShape,
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.28),
              width: 0.8,
            ),
            boxShadow: amoled
                ? const <BoxShadow>[]
                : <BoxShadow>[
                    BoxShadow(
                      color: scheme.shadow.withValues(alpha: 0.10),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
          ),
          child: RepaintBoundary(
            child: SizedBox(
              height: horizontal ? height : null,
              width: horizontal ? count * itemSize + _inset * 2 : itemSize,
              child: Padding(
                padding: const EdgeInsets.all(_inset),
                child: Flex(
                  direction: axis,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (int index = 0; index < count; index++)
                      _DockItem(
                        label: labels[index],
                        icon: navBarDestinations[index].icon,
                        activeIcon: navBarDestinations[index].activeIcon,
                        selected: index == selectedIndex,
                        horizontal: horizontal,
                        motion: _motion,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onSelected(index);
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return capsule;
  }
}

class _DockItem extends StatelessWidget {
  const _DockItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.selected,
    required this.horizontal,
    required this.motion,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool selected;
  final bool horizontal;
  final Duration motion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color active = scheme.primary;
    final Color inactive = scheme.onSurfaceVariant.withValues(alpha: 0.62);
    final Curve curve = Curves.easeOutCubic;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        width: horizontal ? MinimalDock.itemSize : null,
        height: horizontal ? null : MinimalDock.itemSize,
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          waitDuration: const Duration(milliseconds: 600),
          child: InkResponse(
            onTap: onTap,
            radius: 24,
            containedInkWell: false,
            highlightShape: BoxShape.circle,
            child: Center(
              child: AnimatedScale(
                scale: selected ? 1.12 : 1,
                duration: motion,
                curve: curve,
                child: AnimatedSwitcher(
                  duration: motion,
                  switchInCurve: curve,
                  switchOutCurve: curve,
                  transitionBuilder:
                      (Widget child, Animation<double> animation) =>
                          FadeTransition(opacity: animation, child: child),
                  child: Icon(
                    selected ? activeIcon : icon,
                    key: ValueKey<bool>(selected),
                    size: MinimalDock.iconSize,
                    color: selected ? active : inactive,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
