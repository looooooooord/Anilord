import 'dart:async';
import 'dart:math' as math;

import 'package:anilord/core/navigation/dock_presence.dart';
import 'package:anilord/core/navigation/focus_policy.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// How a toast reads: a neutral elevated capsule with only its icon in colour.
enum AppToastKind { info, success, warning, error }

/// Where the one message appears.
///
/// [dockAware] follows the floating dock, the keyboard and the safe area.
/// [top] is used in the immersive player, where the bottom of the screen holds
/// the seek bar and the controls.
enum AppToastPlacement { dockAware, top }

/// The one bottom message of the app.
///
/// Every result of a user action, and every rare event that needs attention,
/// goes through this facade: one style, one placement rule, one copy style.
/// Persistent states (offline, syncing, download progress, loading) never use
/// it; they have their own places on screen.
///
/// Call sites pass the localized message from `AppLocalizations`, never a raw
/// string, an exception text, a URL or a source name.
abstract final class AppToast {
  /// The same message is not repeated inside this window.
  static const Duration dedupeWindow = Duration(seconds: 5);

  /// At most [maxPerWindow] messages inside [rateWindow]; beyond it only an
  /// error may still replace what is on screen.
  static const Duration rateWindow = Duration(seconds: 10);
  static const int maxPerWindow = 3;

  /// The capsule of the visible message, for tests and for the design guard.
  static const Key cardKey = Key('app-toast-card');

  /// The four tab paths that show the floating dock.
  static const Set<String> _tabs = <String>{
    '/latest',
    '/explore',
    '/library',
    '/settings',
  };

  /// Visible for tests: drives the de-duplication and rate windows.
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  static final ValueNotifier<_ToastRequest?> _active =
      ValueNotifier<_ToastRequest?>(null);
  static OverlayEntry? _entry;
  static OverlayState? _overlay;
  static _ToastRequest? _current;
  static final List<DateTime> _recent = <DateTime>[];
  static String? _lastMessage;
  static DateTime? _lastShownAt;
  static VoidCallback? _routeCleanup;
  static int _sequence = 0;

  /// The result of an action that worked.
  static void success(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    AppToastPlacement placement = AppToastPlacement.dockAware,
  }) => show(
    context,
    message,
    kind: AppToastKind.success,
    actionLabel: actionLabel,
    onAction: onAction,
    placement: placement,
  );

  /// Neutral information the person needs once.
  static void info(
    BuildContext context,
    String message, {
    AppToastPlacement placement = AppToastPlacement.dockAware,
  }) => show(context, message, placement: placement);

  /// Something was refused, but nothing failed.
  static void warning(
    BuildContext context,
    String message, {
    AppToastPlacement placement = AppToastPlacement.dockAware,
  }) => show(
    context,
    message,
    kind: AppToastKind.warning,
    placement: placement,
  );

  /// An action failed. The detailed cause goes to the diagnostics log only.
  static void error(
    BuildContext context,
    String message, {
    String? retryLabel,
    VoidCallback? onRetry,
    AppToastPlacement placement = AppToastPlacement.dockAware,
  }) => show(
    context,
    message,
    kind: AppToastKind.error,
    actionLabel: retryLabel,
    onAction: onRetry,
    placement: placement,
  );

  /// An action that removed something, with the chance to put it back.
  static void undo(
    BuildContext context,
    String message, {
    required String actionLabel,
    required VoidCallback onAction,
  }) => show(
    context,
    message,
    kind: AppToastKind.success,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  /// The one entry point. A lower-priority message never replaces a visible
  /// higher-priority one, a repeat inside [dedupeWindow] is dropped, and the
  /// rate limit keeps the screen quiet.
  static void show(
    BuildContext context,
    String message, {
    AppToastKind kind = AppToastKind.info,
    String? actionLabel,
    VoidCallback? onAction,
    AppToastPlacement placement = AppToastPlacement.dockAware,
  }) => _show(
    context: context,
    message: message,
    kind: kind,
    actionLabel: actionLabel,
    onAction: onAction,
    placement: placement,
  );

  /// A message for a write that outlived its page, such as a save that failed
  /// after its sheet closed. The overlay supplies the theme and the placement;
  /// no stale context is needed.
  static void afterDismiss(
    String message, {
    AppToastKind kind = AppToastKind.error,
    String? actionLabel,
    VoidCallback? onAction,
  }) => _show(
    context: null,
    message: message,
    kind: kind,
    actionLabel: actionLabel,
    onAction: onAction,
    placement: AppToastPlacement.dockAware,
  );

  /// Removes the visible message at once.
  static void dismiss() {
    _routeCleanup?.call();
    _routeCleanup = null;
    _current = null;
    if (_active.value != null) _active.value = null;
  }

  /// Visible for tests: clears every state between cases.
  @visibleForTesting
  static void resetForTests() {
    _routeCleanup?.call();
    _routeCleanup = null;
    _current = null;
    _recent.clear();
    _lastMessage = null;
    _lastShownAt = null;
    _sequence = 0;
    clock = DateTime.now;
    _active.value = null;
    final OverlayEntry? entry = _entry;
    _entry = null;
    _overlay = null;
    if (entry != null && entry.mounted) entry.remove();
  }

  static void _show({
    required BuildContext? context,
    required String message,
    required AppToastKind kind,
    required String? actionLabel,
    required VoidCallback? onAction,
    required AppToastPlacement placement,
  }) {
    if (!_foreground) return;
    final bool hasAction = actionLabel != null && onAction != null;
    final int priority = _priorityOf(kind, hasAction);
    if (_current != null &&
        priority < _priorityOf(_current!.kind, _current!.hasAction)) {
      return;
    }

    final DateTime now = clock();
    if (_lastMessage == message &&
        _lastShownAt != null &&
        now.difference(_lastShownAt!) < dedupeWindow) {
      return;
    }
    _recent.removeWhere(
      (DateTime at) => now.difference(at) > rateWindow,
    );
    final bool belowCap = _recent.length < maxPerWindow;
    if (!belowCap && priority <= _priorityOf(AppToastKind.success, false)) {
      return;
    }
    _recent.add(now);
    _lastMessage = message;
    _lastShownAt = now;

    final OverlayState? overlay = context == null
        ? _overlay
        : Overlay.maybeOf(context, rootOverlay: true) ?? _overlay;
    if (overlay == null || !overlay.mounted) return;
    _overlay = overlay;

    final _ToastRequest request = _ToastRequest(
      id: ++_sequence,
      message: message,
      kind: kind,
      actionLabel: hasAction ? actionLabel : null,
      onAction: hasAction ? onAction : null,
      placement: placement,
      duration: durationFor(
        kind: kind,
        hasAction: hasAction,
        message: message,
        placement: placement,
      ),
    );
    _current = request;

    // One toast at a time: the same surface swaps its content instead of a new
    // one appearing above the old, so nothing jumps.
    _active.value = request;
    // A rebuilt tree (a language switch, a restart) leaves the old entry
    // behind unmounted; the message needs a fresh one.
    if (_entry != null && !_entry!.mounted) _entry = null;
    if (_entry == null) {
      final OverlayEntry entry = OverlayEntry(
        builder: (BuildContext overlayContext) =>
            _ToastHost(state: _active, onClosed: _handleClosed),
      );
      _entry = entry;
      overlay.insert(entry);
    }

    _routeCleanup?.call();
    _routeCleanup = null;
    if (context != null) _watchRoute(context);
  }

  /// A message about the screen it was shown on leaves with that screen. An
  /// undo survives a tab change, because the tab still shows the same list.
  static void _watchRoute(BuildContext context) {
    try {
      final GoRouter router = GoRouter.of(context);
      final String from = router.routerDelegate.currentConfiguration.uri.path;
      void listener() {
        final String to = router.routerDelegate.currentConfiguration.uri.path;
        if (to == from) return;
        if (_current?.hasAction ?? false) {
          if (_tabs.contains(to)) return;
        }
        dismiss();
      }

      router.routerDelegate.addListener(listener);
      _routeCleanup = () => router.routerDelegate.removeListener(listener);
    } on Object {
      // A tree without a router keeps the message until its timer ends.
    }
  }

  static void _handleClosed() {
    final OverlayEntry? entry = _entry;
    _entry = null;
    if (entry == null || !entry.mounted) return;
    entry.remove();
  }

  static bool get _foreground {
    final AppLifecycleState? state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  static int _priorityOf(AppToastKind kind, bool hasAction) => switch (kind) {
    AppToastKind.error => 3,
    AppToastKind.warning => 2,
    AppToastKind.success || AppToastKind.info => hasAction ? 2 : (kind == AppToastKind.success ? 1 : 0),
  };

  /// The visible time of a message, from its kind, its length and its action.
  @visibleForTesting
  static Duration durationFor({
    required AppToastKind kind,
    required bool hasAction,
    required String message,
    required AppToastPlacement placement,
  }) {
    final Duration base = hasAction
        ? const Duration(milliseconds: 4200)
        : switch (kind) {
            AppToastKind.error => const Duration(milliseconds: 3000),
            AppToastKind.warning => const Duration(milliseconds: 2600),
            AppToastKind.success ||
            AppToastKind.info => const Duration(milliseconds: 2000),
          };
    final int length = message.runes.length;
    final int extra = math.max(0, length - 24).clamp(0, 60) * 15;
    int ms = base.inMilliseconds + extra;
    if (placement == AppToastPlacement.top) ms = (ms * 0.8).round();
    final Duration min = hasAction
        ? AppToastTokens.minActionDuration
        : AppToastTokens.minDuration;
    final Duration max = hasAction
        ? AppToastTokens.maxActionDuration
        : AppToastTokens.maxDuration;
    return Duration(milliseconds: ms.clamp(min.inMilliseconds, max.inMilliseconds));
  }

  /// The distance from the bottom of the screen to the capsule.
  ///
  /// The keyboard wins, then the floating dock (following its animation), then
  /// the safe area alone. A toast in the player sits at the top instead.
  @visibleForTesting
  static double bottomInsetFor({
    required double safeBottom,
    required double keyboard,
    required double dockVisibility,
    required AppToastPlacement placement,
  }) {
    if (placement == AppToastPlacement.top) return 0;
    if (keyboard > 0) return keyboard + AppToastTokens.gap;
    const double dockHeight = AppNavBar.height + AppSpacing.sm;
    return safeBottom +
        AppToastTokens.gap +
        dockHeight * dockVisibility.clamp(0.0, 1.0);
  }
}

class _ToastRequest {
  const _ToastRequest({
    required this.id,
    required this.message,
    required this.kind,
    required this.actionLabel,
    required this.onAction,
    required this.placement,
    required this.duration,
  });

  final int id;
  final String message;
  final AppToastKind kind;
  final String? actionLabel;
  final VoidCallback? onAction;
  final AppToastPlacement placement;
  final Duration duration;

  bool get hasAction => actionLabel != null && onAction != null;

  Color accent(AppSemanticColors semantic) {
    return switch (kind) {
      AppToastKind.success => semantic.success,
      AppToastKind.info => semantic.info,
      AppToastKind.warning => semantic.warning,
      AppToastKind.error => semantic.error,
    };
  }

  IconData get icon => switch (kind) {
    AppToastKind.success => AppIcons.checkCircleFill,
    AppToastKind.info => AppIcons.info,
    AppToastKind.warning => AppIcons.warning,
    AppToastKind.error => AppIcons.warningOctagonFill,
  };
}

/// The overlay that paints the one message and owns its timer.
class _ToastHost extends StatefulWidget {
  const _ToastHost({required this.state, required this.onClosed});

  final ValueNotifier<_ToastRequest?> state;
  final VoidCallback onClosed;

  @override
  State<_ToastHost> createState() => _ToastHostState();
}

class _ToastHostState extends State<_ToastHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  late final Animation<double> _scale;

  Timer? _timer;
  Duration _remaining = Duration.zero;
  DateTime? _runningSince;
  bool _pressed = false;
  bool _actionDone = false;
  _ToastRequest? _request;
  double _dragOffset = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppDurations.toast,
      reverseDuration: AppDurations.toastOut,
    )..addStatusListener(_onStatus);
    final CurvedAnimation curve = CurvedAnimation(
      parent: _controller,
      curve: AppCurves.standard,
      reverseCurve: Curves.easeIn,
    );
    _fade = curve;
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.12),
      end: Offset.zero,
    ).animate(curve);
    _scale = Tween<double>(begin: 0.96, end: 1).animate(curve);
    widget.state.addListener(_onState);
    _onState();
  }

  @override
  void dispose() {
    widget.state.removeListener(_onState);
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onState() {
    final _ToastRequest? next = widget.state.value;
    if (next == null) {
      if (_request != null) {
        _timer?.cancel();
        _timer = null;
        unawaited(_controller.reverse());
      }
      return;
    }
    final bool visible = _request != null && _controller.value > 0;
    _request = next;
    _actionDone = false;
    _dragOffset = 0;
    // A replacement keeps the capsule in place and only swaps its content.
    if (!visible) {
      unawaited(_controller.forward(from: 0));
    } else if (_controller.value < 1) {
      unawaited(_controller.forward());
    }
    _startTimer(next);
    if (mounted) setState(() {});
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.dismissed) return;
    if (widget.state.value != null) return;
    _request = null;
    widget.onClosed();
  }

  void _startTimer(_ToastRequest request) {
    _timer?.cancel();
    _remaining = request.duration;
    if (_pressed) {
      _runningSince = null;
      return;
    }
    _runningSince = DateTime.now();
    _timer = Timer(request.duration, AppToast.dismiss);
  }

  void _pause() {
    if (_pressed) return;
    _pressed = true;
    final Timer? timer = _timer;
    if (timer == null) return;
    timer.cancel();
    _timer = null;
    final DateTime? since = _runningSince;
    if (since != null) {
      _remaining -= DateTime.now().difference(since);
    }
  }

  void _resume() {
    if (!_pressed) return;
    _pressed = false;
    if (_remaining <= Duration.zero) {
      AppToast.dismiss();
      return;
    }
    _runningSince = DateTime.now();
    _timer = Timer(_remaining, AppToast.dismiss);
  }

  void _runAction() {
    final _ToastRequest? request = _request;
    if (request == null || request.onAction == null || _actionDone) return;
    _actionDone = true;
    AppToast.dismiss();
    request.onAction!.call();
  }

  void _onDragEnd(DragEndDetails details) {
    const double threshold = 24;
    if (_dragOffset.abs() > threshold ||
        details.velocity.pixelsPerSecond.dy.abs() > 300) {
      AppToast.dismiss();
    }
    setState(() => _dragOffset = 0);
  }

  @override
  Widget build(BuildContext context) {
    final _ToastRequest? request = _request;
    if (request == null) return const SizedBox.shrink();
    final MediaQueryData media = MediaQuery.of(context);

    return ValueListenableBuilder<double>(
      valueListenable: DockPresence.visibility,
      builder: (BuildContext context, double dock, Widget? child) {
        final double bottom = AppToast.bottomInsetFor(
          safeBottom: media.viewPadding.bottom,
          keyboard: media.viewInsets.bottom,
          dockVisibility: dock,
          placement: request.placement,
        );
        // Above an open popup the capsule moves to the top of the screen: it
        // stays visible, never darkens the popup and never covers its buttons.
        final bool atTop =
            request.placement == AppToastPlacement.top || AppPopups.hasOpen;
        final double top = atTop
            ? media.viewPadding.top + AppToastTokens.gap
            : 0;
        return Stack(
          children: <Widget>[
            PositionedDirectional(
              start: AppSpacing.md,
              end: AppSpacing.md,
              bottom: atTop ? null : bottom,
              top: atTop ? top : null,
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: math.min(
                      media.size.width * AppToastTokens.maxWidthFactor,
                      AppToastTokens.maxWidth,
                    ),
                  ),
                  child: child!,
                ),
              ),
            ),
          ],
        );
      },
      child: SlideTransition(
        position: _slide,
        child: FadeTransition(
          opacity: _fade,
          child: ScaleTransition(
            scale: _scale,
            child: Transform.translate(
              offset: Offset(0, _dragOffset),
              child: Listener(
                onPointerDown: (_) => _pause(),
                onPointerUp: (_) => _resume(),
                onPointerCancel: (_) => _resume(),
                child: GestureDetector(
                  onVerticalDragUpdate: (DragUpdateDetails details) =>
                      setState(() => _dragOffset += details.delta.dy),
                  onVerticalDragEnd: _onDragEnd,
                  onHorizontalDragEnd: _onDragEnd,
                  child: Semantics(
                    liveRegion: true,
                    container: true,
                    child: AnimatedSize(
                      duration: AppDurations.fast,
                      curve: AppCurves.standard,
                      child: AnimatedSwitcher(
                        duration: AppDurations.fast,
                        switchInCurve: AppCurves.standard,
                        switchOutCurve: AppCurves.standard,
                        child: _ToastCard(
                          key: ValueKey<int>(request.id),
                          request: request,
                          onAction: _runAction,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The surface itself: an elevated neutral capsule with a hairline, a small
/// semantic icon, two lines of text at most, and the action at the end.
class _ToastCard extends StatelessWidget {
  const _ToastCard({
    required this.request,
    required this.onAction,
    super.key,
  });

  final _ToastRequest request;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool dark = theme.brightness == Brightness.dark;
    final Color accent = request.accent(AppSemanticColors.of(context));
    final TextTheme text = theme.textTheme;

    return DecoratedBox(
      key: AppToast.cardKey,
      decoration: BoxDecoration(
        color: dark ? scheme.surfaceContainerHigh : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(AppToastTokens.radius),
        border: Border.all(
          color: AppDividers.color(scheme),
          width: AppToastTokens.borderWidth,
        ),
        boxShadow: AppShadows.floating(theme.brightness),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppToastTokens.minHeight,
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            AppSpacing.md,
            AppSpacing.xs,
            request.hasAction ? AppSpacing.xs : AppSpacing.md,
            AppSpacing.xs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                request.icon,
                size: AppToastTokens.iconSize,
                color: accent,
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                    vertical: AppSpacing.xs,
                  ),
                  child: Text(
                    request.message,
                    maxLines: AppToastTokens.maxLines.toInt(),
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium?.copyWith(
                      color: scheme.onSurface,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
              if (request.hasAction) ...<Widget>[
                const SizedBox(width: AppSpacing.xxs),
                TextButton(
                  onPressed: onAction,
                  style: TextButton.styleFrom(
                    foregroundColor: scheme.primary,
                    minimumSize: const Size(
                      AppSizes.touchTarget,
                      AppToastTokens.actionMinHeight,
                    ),
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: AppSpacing.sm,
                    ),
                    textStyle: text.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(
                    request.actionLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
