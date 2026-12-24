import 'dart:async';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_stage.dart';
import 'package:anilord/features/notifications/domain/notification_target.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Continues the native splash: the same mark, at the same size, in the same
/// centred position on the same canvas. It uses the shared [AuthStage], so the
/// background and the soft glow are already the ones the first-run and sign-in
/// screens draw — the three read as one surface.
///
/// One calm fade out, then the entrance. There is no hero and no scale jump
/// between two screens: the mark simply fades with the page.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  /// The mark's rendered width. The Android 12 splash drawable places the same
  /// mark at this exact size inside its 288dp window, so the two never jump.
  static const double markSize = 158;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  /// Long enough for the account check, short enough to feel immediate.
  static const Duration _minimumDisplay = Duration(milliseconds: 1100);

  /// The page fades over exactly this long and leaves when it is done, so the
  /// screen is never cut in the middle of its own fade.
  static const Duration _fade = AppDurations.standard;

  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    // The native splash is still on screen; the first Flutter frame paints the
    // mark at full opacity, so there is nothing to animate in. Wait one frame
    // so the image is already decoded before the first paint.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;

    // The first-screen storage was already opened in parallel before runApp;
    // only the account check remains, bounded so a slow answer never holds
    // the splash.
    final Future<void> ready = ref
        .read(authControllerProvider.future)
        .then<void>((_) {}, onError: (Object _) {})
        .timeout(const Duration(seconds: 5), onTimeout: () {});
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

    // Every destination, including the first run, is entered the same way: the
    // splash fades out over the shared stage, then the next page fades in.
    setState(() => _leaving = true);
    await Future<void>.delayed(_fade);
    if (!mounted) return;
    context.go(next);
  }

  @override
  Widget build(BuildContext context) {
    return AuthStage(
      child: Center(
        child: AnimatedOpacity(
          // The native splash already shows the mark, so the first Flutter
          // frame paints it at full opacity: no blink while the image decodes.
          opacity: _leaving ? 0 : 1,
          duration: _fade,
          curve: Curves.easeInOut,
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
    );
  }
}
