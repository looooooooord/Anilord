import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/floating_nav_bar.dart';

/// The wide-screen navigation: the same capsule as the phone dock, turned on
/// its side at the start of the window — the right side in Arabic. It floats,
/// so the page keeps its full width.
class AdaptiveNavRail extends StatelessWidget {
  const AdaptiveNavRail({
    required this.navigationShell,
    this.onSelected,
    super.key,
  });

  final StatefulNavigationShell navigationShell;
  final ValueChanged<int>? onSelected;

  /// The column the shell reserves for the rail: the capsule plus its margins.
  static const double width = 80;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SizedBox(
      width: width,
      child: SafeArea(
        top: true,
        bottom: true,
        child: Center(
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              vertical: AppSpacing.md,
            ),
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
        ),
      ),
    );
  }
}

/// The vertical capsule: [MinimalDock] with the tabs stacked.
class NavRailContent extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return MinimalDock(
      labels: labels,
      selectedIndex: selectedIndex,
      onSelected: onSelected,
      axis: Axis.vertical,
    );
  }
}
