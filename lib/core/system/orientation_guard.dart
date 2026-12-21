import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps the whole app portrait-locked.
///
/// Only the player may rotate; every other location, and every resume outside
/// the player, is forced back to portrait with the normal system chrome. This
/// is the safety net behind the player's own `dispose` restore.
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

class _OrientationGuardState extends ConsumerState<OrientationGuard> {
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: _sync,
  );

  @override
  void initState() {
    super.initState();
    widget.router.routerDelegate.addListener(_sync);
  }

  @override
  void dispose() {
    widget.router.routerDelegate.removeListener(_sync);
    _lifecycle.dispose();
    super.dispose();
  }

  void _sync() {
    final String path =
        widget.router.routerDelegate.currentConfiguration.uri.path;
    if (path.startsWith('/watch/')) return;
    SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
      DeviceOrientation.portraitUp,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The player is the only landscape location.
bool isPlayerLocation(String path) => path.startsWith('/watch/');
