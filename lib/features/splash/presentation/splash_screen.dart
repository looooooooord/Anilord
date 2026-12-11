import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/theme/app_palette.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/notifications/domain/notification_target.dart';

/// Continues the native splash: the same mark, at the same size, in the same
/// centred position on the same background. One calm fade, nothing else, then
/// a crossfade into the entrance screen.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  /// The mark's rendered width. The Android 12 splash drawable places the same
  /// mark at this exact size inside its 288dp window, so the two never jump.
  static const double markSize = 158;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  static const Duration _minimumDisplay = Duration(milliseconds: 1500);
  static const Duration _fade = Duration(milliseconds: 900);

  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    // The native splash is still on screen; the first Flutter frame paints the
    // mark at full opacity, so there is nothing to animate in. Wait one frame
    // before the route crossfade so the image is already decoded.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;

    final Future<void> ready = Future.wait<void>(<Future<void>>[
      ref
          .read(authControllerProvider.future)
          .then<void>((_) {}, onError: (Object _) {}),
      openLibraryStorage(),
    ]);
    await Future.wait<void>(<Future<void>>[
      Future<void>.delayed(_minimumDisplay),
      // The mark never becomes a wall: a session or a storage step that stalls
      // is left to finish behind the app, and the app opens anyway.
      ready.timeout(
        const Duration(seconds: 6),
        onTimeout: () => const <void>[],
      ),
    ]);
    if (!mounted) return;

    final NotificationTarget? target = notificationIntent.value;
    final AppUser? user = ref.read(authControllerProvider).asData?.value;
    final SharedPreferences preferences = ref.read(sharedPreferencesProvider);
    final bool markedDone =
        preferences.getBool(StorageKeys.setupDone) ?? false;
    // A phone that already holds a session was set up on an earlier version,
    // before the first-run screen existed: it is marked as done here instead of
    // being walked through the setup it has already lived with. A true fresh
    // install has no session, so it still sees the setup exactly once.
    final bool returning = !markedDone && user != null;
    if (returning) {
      unawaited(preferences.setBool(StorageKeys.setupDone, true));
    }
    final bool configured = markedDone || returning;
    final String next = target != null
        ? target.path
        : (!configured
              ? AppRoutes.setup
              : (user == null ? AppRoutes.signIn : AppRoutes.latest));
    notificationIntent.value = null;

    if (next == AppRoutes.setup) {
      // The first run hands the mark over to the setup header: the two screens
      // share one hero, so the logo travels instead of fading away and back.
      context.go(next);
      return;
    }

    setState(() => _leaving = true);
    await Future<void>.delayed(AppDurations.normal);
    if (!mounted) return;
    context.go(next);
  }

  @override
  Widget build(BuildContext context) {
    // The canvas is the one the app itself is drawn on, so the hand-off from
    // the native window never changes colour — whatever the appearance is.
    return Scaffold(
      backgroundColor: context.palette.background,
      body: AnimatedOpacity(
        // The native splash already shows the mark, so the first Flutter frame
        // paints it at full opacity: no blink while the image decodes.
        opacity: _leaving ? 0 : 1,
        duration: _fade,
        curve: Curves.easeInOut,
        child: Center(
          child: Hero(
            tag: 'app-mark',
            child: Image.asset(
              'assets/branding/splash_mark.png',
              width: SplashScreen.markSize,
              height: SplashScreen.markSize,
              filterQuality: FilterQuality.high,
            ),
          ),
        ),
      ),
    );
  }
}
