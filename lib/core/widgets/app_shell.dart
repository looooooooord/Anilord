import 'dart:async';

import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/floating_nav_bar.dart';
import 'package:anilord/core/widgets/permission_sheet.dart';
import 'package:anilord/core/widgets/selection_mode.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The navigation shell: the active tab fills the screen while the floating
/// navigation bar hovers above it.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  @override
  void initState() {
    super.initState();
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
  Widget build(BuildContext context) {
    final StatefulNavigationShell navigationShell = widget.navigationShell;
    final int selection = ref.watch(selectionModeProvider);
    final bool selecting = selection > 0;

    return Scaffold(
      extendBody: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          navigationShell,
          Align(
            alignment: AlignmentDirectional.bottomCenter,
            // A selection owns the bottom of the screen: the bar slides away
            // and stops taking taps until the selection ends.
            child: IgnorePointer(
              ignoring: selecting,
              child: AnimatedSlide(
                offset: selecting ? const Offset(0, 1.4) : Offset.zero,
                duration: AppDurations.normal,
                curve: AppCurves.standard,
                child: AnimatedOpacity(
                  opacity: selecting ? 0 : 1,
                  duration: AppDurations.fast,
                  child: FloatingNavBar(navigationShell: navigationShell),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
