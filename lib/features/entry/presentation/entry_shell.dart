import 'dart:async';
import 'dart:ui' as ui;

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/startup/entry_startup.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/app_log.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/entry/data/entry_logo_loader.dart';
import 'package:anilord/features/entry/domain/entry_route.dart';
import 'package:anilord/features/entry/presentation/widgets/entry_logo.dart';
import 'package:anilord/features/notifications/domain/notification_target.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The single persistent stage for the entry experience: the splash state,
/// the first-run setup and every authentication screen. The background, glow
/// and logo are built once; route changes only swap the content beneath the
/// logo. The logo glides from the centre to the compact header position with
/// one controller owned by this stable widget.
class EntryShell extends ConsumerStatefulWidget {
  const EntryShell({required this.location, required this.child, super.key});

  final String location;
  final Widget child;

  @override
  ConsumerState<EntryShell> createState() => _EntryShellState();
}

class _EntryShellState extends ConsumerState<EntryShell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glide = AnimationController(
    vsync: this,
    duration: AppDurations.standard,
    value: widget.location == AppRoutes.entry ? 0 : 1,
  );

  EntryStartupMachine? _machine;
  bool _leaving = false;
  int _exitAttempts = 0;
  Timer? _exitWatchdog;

  @override
  void initState() {
    super.initState();
    if (widget.location == AppRoutes.entry) {
      _machine = EntryStartupMachine(onGlide: _startGlide, onExit: _leaveEntry)
        ..start();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final EntryStartupMachine? machine = _machine;
        if (!mounted || machine == null) return;
        machine.firstFrameRendered();
      });
    }
  }

  @override
  void didUpdateWidget(covariant EntryShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.location != AppRoutes.entry) {
      _exitWatchdog?.cancel();
      _exitWatchdog = null;
      if (oldWidget.location == AppRoutes.entry &&
          !_glide.isAnimating &&
          _glide.value < 1) {
        _glide.value = 1;
      }
    }
  }

  void _startGlide() {
    if (!mounted) return;
    final bool reduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _glide.value = 1;
      return;
    }
    unawaited(_runGlide());
  }

  Future<void> _runGlide() async {
    try {
      await _glide.forward().orCancel;
    } on TickerCanceled {
      // The shell was disposed.
    }
  }

  void _leaveEntry() {
    if (_leaving || !mounted) return;
    _leaving = true;
    _exitAttempts = 0;
    _go(_safeDecision());
  }

  /// Navigates to [target] and watches the route for a short moment. If the
  /// router is still on the entry stage after that, it retries with the local
  /// fallback destination, so a bad read can never pin the splash on screen.
  void _go(String target) {
    if (!mounted) return;
    try {
      context.go(target);
    } on Object catch (error, stack) {
      logError('entry', error, stack);
      _scheduleExitCheck();
      return;
    }
    _scheduleExitCheck();
  }

  void _scheduleExitCheck() {
    _exitWatchdog?.cancel();
    if (!mounted) return;
    _exitWatchdog = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      final String path = GoRouter.of(context)
          .routerDelegate
          .currentConfiguration
          .uri
          .path;
      if (path != AppRoutes.entry) return;
      if (_exitAttempts >= 3) return;
      _exitAttempts++;
      _go(_exitAttempts >= 2 ? _fallbackRoute() : _safeDecision());
    });
  }

  /// The route decision must never throw and must never return the entry
  /// stage itself. Any failure falls back to a defined local destination.
  String _safeDecision() {
    try {
      final String target = _decideRoute();
      if (target == AppRoutes.entry || target.isEmpty) return _fallbackRoute();
      return target;
    } on Object catch (error, stack) {
      logError('entry', error, stack);
      return _fallbackRoute();
    }
  }

  String _fallbackRoute() {
    try {
      final SharedPreferences preferences = ref.read(sharedPreferencesProvider);
      return (preferences.getBool(StorageKeys.setupDone) ?? false)
          ? AppRoutes.signIn
          : AppRoutes.setup;
    } on Object {
      return AppRoutes.signIn;
    }
  }

  /// Reads only local state: saved preferences, the notification intent and
  /// the known session if it is already resolved. It never waits for network,
  /// Firestore, App Check, remote config or update checks.
  String _decideRoute() {
    final NotificationTarget? target = notificationIntent.value;
    if (target != null) notificationIntent.value = null;
    final SharedPreferences preferences = ref.read(sharedPreferencesProvider);
    final AsyncValue<AppUser?> auth = ref.read(authControllerProvider);
    return decideEntryRoute(
      notificationPath: target?.path,
      setupDone: preferences.getBool(StorageKeys.setupDone) ?? false,
      lastTab: preferences.getInt(StorageKeys.lastTab) ?? 0,
      sessionResolved: auth.hasValue,
      user: auth.asData?.value,
      cachedCompleteProfile: _hasCachedCompleteProfile(preferences),
    );
  }

  static bool _hasCachedCompleteProfile(SharedPreferences preferences) {
    for (final String key in preferences.getKeys()) {
      if (!key.startsWith(StorageKeys.profileCompletePrefix)) continue;
      if (preferences.getBool(key) == true) return true;
    }
    return false;
  }

  @override
  void dispose() {
    _exitWatchdog?.cancel();
    _exitWatchdog = null;
    _machine?.dispose();
    _glide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ui.Image? logo = ref.watch(entryLogoImageProvider);
    final EdgeInsets padding = MediaQuery.paddingOf(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: AppEntryColors.forBrightness(theme.brightness),
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final Size stage = Size(constraints.maxWidth, constraints.maxHeight);
          final Rect splash = EntryLogoGeometry.splashRect(stage);
          final Rect header = EntryLogoGeometry.headerRect(stage, padding.top);
          final double contentTop = EntryLogoGeometry.contentTop(
            stage,
            padding.top,
          );
          return Stack(
            children: <Widget>[
              _EntryGlow(primary: theme.colorScheme.primary),
              Positioned.fill(
                top: contentTop,
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: widget.child,
                ),
              ),
              AnimatedBuilder(
                animation: _glide,
                builder: (BuildContext context, Widget? child) {
                  final double t = Curves.easeOutCubic.transform(_glide.value);
                  final Rect rect = EntryLogoGeometry.lerp(splash, header, t);
                  return Positioned.fromRect(
                    rect: rect,
                    child: EntryLogo(key: entryLogoKey, image: logo, alpha: 1),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

final GlobalKey entryLogoKey = GlobalKey(debugLabel: 'entry-logo');

/// A single, very soft brand glow in the top corner. It is part of the
/// persistent stage and never animates.
class _EntryGlow extends StatelessWidget {
  const _EntryGlow({required this.primary});

  final Color primary;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return PositionedDirectional(
      top: -AppSpacing.xxl * 7,
      start: -AppSpacing.xxl * 6,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 90, sigmaY: 90),
            child: Container(
              width: AppSpacing.xxl * 15,
              height: AppSpacing.xxl * 15,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[
                    primary.withValues(alpha: isDark ? 0.16 : 0.1),
                    primary.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
