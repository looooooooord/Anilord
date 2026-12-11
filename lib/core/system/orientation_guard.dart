import 'dart:ui' show FlutterView;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/layout/adaptive.dart';

/// Keeps the phone app portrait-locked, and lets a tablet turn either way.
///
/// Only the player may rotate on a phone; every other location, and every
/// resume outside the player, is forced back to portrait with the normal
/// system chrome. This is the safety net behind the player's own `dispose`
/// restore. A window at least [AppBreakpoints.medium] wide is never locked, so
/// a tablet, a foldable and a split-screen phone can all rotate freely.
class OrientationGuard extends ConsumerStatefulWidget {
  const OrientationGuard({
    required this.router,
    required this.child,
    super.key,
  });

  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<OrientationGuard> createState() => _OrientationGuardState();
}

class _OrientationGuardState extends ConsumerState<OrientationGuard>
    with WidgetsBindingObserver {
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: _sync,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.router.routerDelegate.addListener(_sync);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.router.routerDelegate.removeListener(_sync);
    _lifecycle.dispose();
    super.dispose();
  }

  /// A resize — a rotation, a fold, a split-screen drag — can change the width
  /// class, so the lock is decided again.
  @override
  void didChangeMetrics() => _sync();

  void _sync() {
    final String path =
        widget.router.routerDelegate.currentConfiguration.uri.path;
    if (path.startsWith('/watch/')) return;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    if (!mounted) return;
    // The raw view size, not MediaQuery: this runs from a router listener and
    // from a metrics change, and neither may touch an inherited widget.
    final FlutterView view = View.of(context);
    final Size size = view.physicalSize / view.devicePixelRatio;
    final bool tablet = size.shortestSide >= AppBreakpoints.medium;
    SystemChrome.setPreferredOrientations(
      tablet
          ? const <DeviceOrientation>[
              DeviceOrientation.portraitUp,
              DeviceOrientation.portraitDown,
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ]
          : const <DeviceOrientation>[DeviceOrientation.portraitUp],
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The player is the only landscape location.
bool isPlayerLocation(String path) => path.startsWith('/watch/');
