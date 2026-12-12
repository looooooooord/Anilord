import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/layout/adaptive.dart';
import 'package:anilord/core/navigation/nav_bar_auto_hide.dart';
import 'package:anilord/core/navigation/nav_bar_state.dart';
import 'package:anilord/core/navigation/tab_scroll_hub.dart';
import 'package:anilord/core/system/connectivity_provider.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/motion.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/back_to_top_button.dart';
import 'package:anilord/core/widgets/adaptive_nav_rail.dart';
import 'package:anilord/core/widgets/floating_nav_bar.dart';
import 'package:anilord/core/widgets/permission_sheet.dart';
import 'package:anilord/core/widgets/selection_mode.dart';

/// The navigation shell: the active tab fills the screen while the floating
/// navigation bar hovers above it.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  bool _hidden = false;
  final NavBarAutoHide _autoHide = NavBarAutoHide.standard;
  int _lastIndex = 0;

  @override
  void initState() {
    super.initState();
    _lastIndex = widget.navigationShell.currentIndex;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _restoreLastTab();
      // The walk waits for the tabs to settle, so it opens above the app rather
      // than over the splash.
      unawaited(
        Future<void>.delayed(
          const Duration(milliseconds: 900),
          () => mounted ? PermissionSheet.showIfNeeded(context) : null,
        ),
      );
    });
  }

  /// Remembers the last tab at the device level. A notification or any other
  /// deep link lands on its own branch and is never overridden.
  void _restoreLastTab() {
    final ScrollTopHub hub = ref.read(scrollTopHubProvider);
    hub.select(AppTab.values[widget.navigationShell.currentIndex]);
    final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
    final String path = GoRouter.of(context)
        .routerDelegate
        .currentConfiguration
        .uri
        .path;
    final int? saved = lastTabToRestore(
      saved: prefs.getInt(StorageKeys.lastTab),
      restored: prefs.getBool(StorageKeys.lastTabRestored) ?? false,
      path: path,
    );
    if (saved != null && saved > 0 && saved < AppTab.values.length) {
      widget.navigationShell.goBranch(saved, initialLocation: true);
      hub.select(AppTab.values[saved]);
      _lastIndex = saved;
    }
    unawaited(prefs.setBool(StorageKeys.lastTabRestored, true));
  }

  void _saveTab(int index) {
    final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
    unawaited(prefs.setInt(StorageKeys.lastTab, index));
  }

  Future<void> _selectTab(int index) async {
    final ScrollTopHub hub = ref.read(scrollTopHubProvider);
    final AppTab tab = AppTab.values[index.clamp(0, AppTab.values.length - 1)];
    if (index == widget.navigationShell.currentIndex) {
      hub.select(tab);
      await hub.request();
      return;
    }
    hub.select(tab);
    _saveTab(index);
    if (mounted) setState(() => _hidden = false);
    widget.navigationShell.goBranch(index);
  }

  /// Hides the bar while the page is travelling down, brings it back on the
  /// way up; it is always there at the very top and the very end.
  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification is ScrollStartNotification) {
      _autoHide.resetRun();
      return false;
    }
    if (notification is ScrollUpdateNotification) {
      final bool hidden = _autoHide.update(
        delta: notification.scrollDelta ?? 0,
        pixels: notification.metrics.pixels,
        extentAfter: notification.metrics.extentAfter,
        hidden: _hidden,
      );
      _setHidden(hidden);
    }
    return false;
  }

  void _setHidden(bool value) {
    if (_hidden == value || !mounted) return;
    setState(() => _hidden = value);
  }

  @override
  Widget build(BuildContext context) {
    final StatefulNavigationShell navigationShell = widget.navigationShell;
    final int selection = ref.watch(selectionModeProvider);
    final bool selecting = selection > 0;
    // A tablet gets a standing rail; a phone keeps its floating bar, unchanged.
    final bool rail = AppBreakpoints.usesSideRailOf(context);
    final bool showBar = !rail && !_hidden;
    final int current = navigationShell.currentIndex;

    if (current != _lastIndex) {
      _lastIndex = current;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(scrollTopHubProvider).select(AppTab.values[current]);
        _saveTab(current);
      });
    }

    navBarVisibleNotifier.value = showBar && !selecting;

    return Scaffold(
      extendBody: !rail,
      body: rail
          ? Row(
              children: <Widget>[
                AdaptiveNavRail(
                  navigationShell: navigationShell,
                  onSelected: _selectTab,
                ),
                Expanded(child: _body(navigationShell, selecting: selecting)),
              ],
            )
          : _body(navigationShell, selecting: selecting),
    );
  }

  Widget _body(
    StatefulNavigationShell navigationShell, {
    required bool selecting,
  }) {
    final bool keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final bool rail = AppBreakpoints.usesSideRailOf(context);
    final bool showBar = !rail && !_hidden && !keyboard;
    final bool animate = !prefersReducedMotion(context);
    final bool offline = ref.watch(offlineProvider);
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: navigationShell,
        ),
        // A selection owns the bottom of the screen: the bar slides away and
        // stops taking taps until the selection ends. It is pinned to the
        // bottom edge in every state — loading, empty, error and content — so
        // no page can ever lift it into the middle.
        PositionedDirectional(
          start: 0,
          end: 0,
          bottom: 0,
          child: IgnorePointer(
            ignoring: selecting || !showBar,
            // One short slide and fade, on the dock alone: the page is never
            // rebuilt when the dock leaves or comes back.
            child: AnimatedSlide(
              offset: selecting || !showBar
                  ? const Offset(0, 1.4)
                  : Offset.zero,
              duration: animate ? AppDurations.dock : Duration.zero,
              curve: AppCurves.standard,
              child: AnimatedOpacity(
                opacity: selecting || !showBar ? 0 : 1,
                duration: animate ? AppDurations.dock : Duration.zero,
                curve: AppCurves.standard,
                child: FloatingNavBar(
                  navigationShell: navigationShell,
                  onSelected: _selectTab,
                ),
              ),
            ),
          ),
        ),
        PositionedDirectional(
          end: AppSpacing.md,
          bottom: showBar && !selecting
              ? FloatingNavBar.reservedHeight(context) + AppSpacing.xs
              : FloatingNavBar.bottomInset(context) + AppSpacing.md,
          child: ExcludeSemantics(
            excluding: selecting,
            child: AnimatedOpacity(
              opacity: selecting ? 0 : 1,
              duration: animate ? AppDurations.fast : Duration.zero,
              child: BackToTopButton(hub: ref.watch(scrollTopHubProvider)),
            ),
          ),
        ),
        if (offline)
          PositionedDirectional(
            start: AppSpacing.lg,
            end: AppSpacing.lg,
            bottom:
                (showBar
                    ? FloatingNavBar.reservedHeight(context)
                    : FloatingNavBar.bottomInset(context)) +
                AppSpacing.sm,
            child: IgnorePointer(
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.inverseSurface,
                    borderRadius: AppRadii.pillShape,
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: scheme.shadow.withValues(alpha: 0.18),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      AppSpacing.sm,
                      AppSpacing.xs,
                      AppSpacing.md,
                      AppSpacing.xs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          PhosphorIconsRegular.wifiSlash,
                          size: 14,
                          color: scheme.onInverseSurface,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Flexible(
                          child: Text(
                            l10n.offlineCachedNotice,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: scheme.onInverseSurface,
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
