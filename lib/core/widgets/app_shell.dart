import 'dart:async';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/navigation/dock_presence.dart';
import 'package:anilord/core/navigation/dock_visibility.dart';
import 'package:anilord/core/navigation/focus_policy.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/motion.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/app_button.dart';
import 'package:anilord/core/widgets/dock_inset.dart';
import 'package:anilord/core/widgets/floating_nav_bar.dart';
import 'package:anilord/core/widgets/permission_sheet.dart';
import 'package:anilord/core/widgets/selection_mode.dart';
import 'package:anilord/core/widgets/tab_scroll_controllers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The navigation shell: the active tab fills the screen while the Minimal
/// Dock floats above it as a pure overlay. The dock is driven by one state
/// machine ([DockVisibilityMachine]), so a popup, another tab's list, a
/// horizontal carousel or a page that was popped cannot hide it by accident.
///
/// The shell keeps no reserved strip at the bottom: when the dock hides it is
/// removed from paint and every page's scroll padding collapses to the system
/// safe-area inset, so content scrolls to the screen edge behind the
/// transparent navigation bar.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  List<ScrollController> get _scrollControllers =>
      ref.read(tabScrollControllersProvider);

  late final AnimationController _dockController;
  final DockVisibilityMachine _dock = DockVisibilityMachine();

  bool _selecting = false;
  bool _keyboardOpen = false;
  bool _shellCurrent = true;
  bool _showBackToTop = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _dockController = AnimationController(
      vsync: this,
      duration: AppDurations.normal,
      value: 1,
    );
    _dockController.addListener(_publishDock);
    _dock.addListener(_syncDock);
    _publishDock();
    ref.listenManual<int>(selectionModeProvider, (int? previous, int next) {
      final bool selecting = next > 0;
      if (selecting == _selecting) return;
      _selecting = selecting;
      _dock.selection(selecting);
    });
    // The walk waits for the tabs to settle, so it opens above the app rather
    // than over the splash.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        Future<void>.delayed(
          const Duration(milliseconds: 900),
          () => mounted ? PermissionSheet.showIfNeeded(context) : null,
        ),
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The dock never sits over the keyboard, and its absence leaves no strip.
    final bool keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (keyboard != _keyboardOpen) {
      _keyboardOpen = keyboard;
      _dock.keyboard(keyboard);
    }
    // Coming back to the shell (a title page was popped) starts a fresh page:
    // the dock returns instead of staying hidden from the list underneath.
    final bool current = ModalRoute.of(context)?.isCurrent ?? true;
    if (current != _shellCurrent) {
      _shellCurrent = current;
      _publishDock();
      if (current) _dock.returned();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _dock.resumed();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _dockController.removeListener(_publishDock);
    DockPresence.update(value: 0, shellCurrent: false);
    _dock.removeListener(_syncDock);
    _dock.dispose();
    _dockController.dispose();
    super.dispose();
  }

  ScrollController get _activeController =>
      _scrollControllers[widget.navigationShell.currentIndex];

  /// Shares the dock's current height with the toast overlay, so a message
  /// follows the capsule instead of jumping when it hides or returns.
  void _publishDock() {
    DockPresence.update(
      value: _dockController.value,
      shellCurrent: _shellCurrent,
    );
  }

  void _syncDock() {
    if (!mounted) return;
    final Duration duration = motionDuration(context, AppDurations.normal);
    final double target = _dock.hidden ? 0 : 1;
    if (_dockController.value == target) return;
    if (duration == Duration.zero) {
      _dockController.value = target;
      return;
    }
    unawaited(
      _dockController.animateTo(
        target,
        duration: duration,
        curve: AppCurves.standard,
      ),
    );
  }

  /// Vertical scroll drives the dock: down hides it, up brings it back. Only
  /// the active tab's own list is heard: a horizontal carousel, a nested
  /// scrollable, a popup's list or another tab never reaches this listener.
  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification is ScrollUpdateNotification) {
      final ScrollMetrics metrics = notification.metrics;
      final bool canScroll = metrics.maxScrollExtent > metrics.minScrollExtent;
      _dock.scrolled(
        pixels: metrics.pixels,
        delta: notification.scrollDelta ?? 0,
        canScroll: canScroll,
      );
      final bool showTop = metrics.pixels > AppMotion.backToTopThreshold;
      if (showTop != _showBackToTop) {
        setState(() => _showBackToTop = showTop);
      }
    }
    return false;
  }

  void _scrollToTop() {
    final ScrollController controller = _activeController;
    if (!controller.hasClients) return;
    final Duration duration = motionDuration(context, AppDurations.normal);
    if (duration == Duration.zero) {
      controller.jumpTo(0);
    } else {
      unawaited(
        controller.animateTo(0, duration: duration, curve: AppCurves.standard),
      );
    }
  }

  void _selectTab(int index) {
    final StatefulNavigationShell shell = widget.navigationShell;
    // Changing tab ends any typing session: the keyboard closes and the field
    // of the tab that stays mounted cannot keep the text input attached.
    AppFocusPolicy.dismissKeyboard();
    AppPopups.closeAll();
    // Every tab change restores the dock, whichever tab it was.
    _dock.tabChanged();
    if (index == shell.currentIndex) {
      // A second tap on the active tab pops its inner stack first, then
      // scrolls it back to the top.
      shell.goBranch(index, initialLocation: true);
      _scrollToTop();
      return;
    }
    unawaited(
      ref.read(sharedPreferencesProvider).setInt(StorageKeys.lastTab, index),
    );
    setState(() => _showBackToTop = false);
    shell.goBranch(index);
  }

  @override
  Widget build(BuildContext context) {
    final StatefulNavigationShell navigationShell = widget.navigationShell;
    final int selection = ref.watch(selectionModeProvider);
    final bool selecting = selection > 0;
    final bool reduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final double safeBottom = MediaQuery.viewPaddingOf(context).bottom;

    return DockInsetScope(
      visibility: _dockController,
      safeBottom: safeBottom,
      child: Scaffold(
        extendBody: true,
        body: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: navigationShell,
            ),
            Align(
              alignment: AlignmentDirectional.bottomCenter,
              child: IgnorePointer(
                ignoring: selecting || _dock.hidden,
                child: AnimatedBuilder(
                  animation: _dockController,
                  builder: (BuildContext context, Widget? child) {
                    final double value = _dockController.value;
                    if (value <= 0.001) return const SizedBox.shrink();
                    return FractionalTranslation(
                      translation: Offset(
                        0,
                        (1 - value) * AppMotion.navDockHideOffset,
                      ),
                      child: Opacity(
                        opacity: value.clamp(0.0, 1.0),
                        child: child,
                      ),
                    );
                  },
                  child: RepaintBoundary(
                    child: FloatingNavBar(
                      navigationShell: navigationShell,
                      onSelected: _selectTab,
                    ),
                  ),
                ),
              ),
            ),
            // Back to top: only after deep scrolling, tucked above the dock.
            Align(
              alignment: AlignmentDirectional.bottomEnd,
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  end: AppSpacing.md,
                  bottom:
                      FloatingNavBar.reservedHeight(context) + AppSpacing.xs,
                ),
                child: IgnorePointer(
                  ignoring: selecting || !_showBackToTop,
                  child: AnimatedScale(
                    scale: _showBackToTop && !selecting ? 1 : 0.8,
                    duration: reduceMotion ? Duration.zero : AppDurations.fast,
                    curve: AppCurves.standard,
                    child: AnimatedOpacity(
                      opacity: _showBackToTop && !selecting ? 1 : 0,
                      duration: reduceMotion
                          ? Duration.zero
                          : AppDurations.fast,
                      child: Material(
                        color: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerHigh,
                        elevation: 0,
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: AppIconButton(
                          icon: AppIcons.arrowUp,
                          tooltip: AppLocalizations.of(
                            context,
                          ).backToTopTooltip,
                          onPressed: _scrollToTop,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
