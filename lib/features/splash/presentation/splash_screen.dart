import 'dart:async';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/notifications/domain/notification_target.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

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
      // A slow or unanswered account check must never hold the splash: the
      // chosen screen falls back to the stored session.
      ref
          .read(authControllerProvider.future)
          .then<void>((_) {}, onError: (Object _) {})
          .timeout(const Duration(seconds: 5), onTimeout: () {}),
      openLibraryStorage(),
    ]);
    await Future.wait<void>(<Future<void>>[
      Future<void>.delayed(_minimumDisplay),
      ready,
    ]);
    if (!mounted) return;

    final NotificationTarget? target = notificationIntent.value;
    final AppUser? user = ref.read(authControllerProvider).asData?.value;
    final bool configured =
        ref.read(sharedPreferencesProvider).getBool(StorageKeys.setupDone) ??
        false;
    const List<String> tabs = <String>[
      AppRoutes.latest,
      AppRoutes.explore,
      AppRoutes.library,
      AppRoutes.settings,
    ];
    final int lastTab =
        (ref.read(sharedPreferencesProvider).getInt(StorageKeys.lastTab) ?? 0)
            .clamp(0, tabs.length - 1);
    final String next = target != null
        ? target.path
        : (!configured
              ? AppRoutes.setup
              : (user == null ? AppRoutes.signIn : tabs[lastTab]));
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
    final bool nativeDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: nativeDark
          ? AppColors.splashDark
          : AppColors.splashLight,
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
              // Decoded at the drawn size instead of the 1024 px source.
              cacheWidth: (SplashScreen.markSize * 3).round(),
              filterQuality: FilterQuality.high,
            ),
          ),
        ),
      ),
    );
  }
}
