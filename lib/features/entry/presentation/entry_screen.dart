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

/// The first state of the persistent entry stage. Fades the logo in, holds, then
/// hands off to setup, sign-in or the app shell. It never waits for the network.
class EntryScreen extends ConsumerStatefulWidget {
  const EntryScreen({super.key});

  static const double markSize = 158;

  @override
  ConsumerState<EntryScreen> createState() => _EntryScreenState();
}

class _EntryScreenState extends ConsumerState<EntryScreen> {
  static const Duration _minimum = Duration(milliseconds: 700);
  static const Duration _maximum = Duration(milliseconds: 2800);
  static const Duration _fade = AppDurations.standard;

  bool _leaving = false;
  Timer? _watchdog;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;

    final Future<void> minWait = Future<void>.delayed(_minimum);
    final Future<void> maxWait = Future<void>.delayed(_maximum);
    // Proceed as soon as the minimum has passed; the maximum is a hard cap.
    await Future.any<void>(<Future<void>>[minWait, maxWait]);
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

    setState(() => _leaving = true);
    await Future<void>.delayed(_fade);
    if (!mounted) return;
    context.go(next);
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AuthStage(
      child: Center(
        child: AnimatedOpacity(
          opacity: _leaving ? 0 : 1,
          duration: _fade,
          curve: Curves.easeInOut,
          child: Image.asset(
            'assets/branding/logo_mark.png',
            width: EntryScreen.markSize,
            height: EntryScreen.markSize,
            cacheWidth: (EntryScreen.markSize * 3).round(),
            filterQuality: FilterQuality.high,
          ),
        ),
      ),
    );
  }
}
