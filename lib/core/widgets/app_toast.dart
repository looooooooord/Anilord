import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:toastification/toastification.dart';

import 'package:anilord/core/navigation/nav_bar_state.dart';
import 'package:anilord/core/theme/app_palette.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/toast_ledger.dart';

/// How a toast reads: the neutral surface of the current appearance with only
/// its icon in the semantic colour.
enum AppToastKind { success, info, warning, error }

/// The app's only way to say something in passing.
///
/// One service, on top of `toastification`: a small pill above the navigation
/// bar (or the bottom safe area on a pushed screen), one line, an optional
/// action, three seconds and a swipe. No screen calls the package or a
/// `SnackBar` itself.
///
/// Spam is contained here: the same message never stacks (it replaces itself),
/// at most two are on screen, and a message that carries a [token] — a
/// download's state, say — replaces the previous state of the same token so a
/// running line does not leave its old news behind.
abstract final class AppToast {
  static const Set<String> _tabs = <String>{
    '/latest',
    '/explore',
    '/library',
    '/settings',
  };

  static const int _maxVisible = 1;

  /// The same words are not said twice in a row. A state token is keyed by
  /// itself, so a download's newer news still replaces its older news.
  static final ToastLedger _ledger = ToastLedger();
  static const Duration _life = Duration(seconds: 3, milliseconds: 200);

  /// The toasts this service put up, by key, with the moment they went up.
  /// `toastification` offers no close callback, so an entry is dropped when it
  /// is replaced, when it is old enough to have closed itself, or when it has
  /// to make room for a newer one.
  static final Map<String, ({ToastificationItem item, DateTime at})> _active =
      <String, ({ToastificationItem item, DateTime at})>{};

  static bool _showsNavBar(BuildContext context) {
    try {
      final String path = GoRouter.of(context)
          .routerDelegate
          .currentConfiguration
          .uri
          .path;
      return _tabs.contains(path);
    } on Object {
      return false;
    }
  }

  /// The distance from the bottom of the screen that clears the floating
  /// navigation bar, or the safe area alone when there is no bar.
  static double bottomMarginFor(BuildContext context) {
    final double safe = MediaQuery.viewPaddingOf(context).bottom;
    // The keyboard owns the bottom while it is open: sit above it.
    final double keyboard = MediaQuery.viewInsetsOf(context).bottom;
    if (keyboard > 0) return keyboard + safe + AppSpacing.sm;
    if (_showsNavBar(context) && navBarVisibleNotifier.value) {
      return AppNavBar.height + AppSpacing.sm * 2 + safe + AppSpacing.xs;
    }
    return safe + AppSpacing.md;
  }

  static void show(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    AppToastKind kind = AppToastKind.info,
    String? token,
  }) {
    _show(
      context: context,
      message: message,
      bottom: bottomMarginFor(context),
      actionLabel: actionLabel,
      onAction: onAction,
      kind: kind,
      token: token,
    );
  }

  /// A toast for the paths that outlive their page, such as a background
  /// write that failed after its sheet closed. The overlay supplies the theme;
  /// only the distance from the bottom has to be carried over.
  static void afterDismiss(
    String message, {
    required double bottom,
    String? actionLabel,
    VoidCallback? onAction,
    AppToastKind kind = AppToastKind.error,
    String? token,
  }) {
    _show(
      message: message,
      bottom: bottom,
      actionLabel: actionLabel,
      onAction: onAction,
      kind: kind,
      token: token,
    );
  }

  static void _show({
    BuildContext? context,
    required String message,
    required double bottom,
    String? actionLabel,
    VoidCallback? onAction,
    AppToastKind kind = AppToastKind.info,
    String? token,
  }) {
    final ThemeData? theme = context == null ? null : Theme.of(context);
    final AppPalette palette = context == null
        ? AppPalette.of(
            WidgetsBinding.instance.platformDispatcher.platformBrightness,
          )
        : context.palette;
    final String key =
        '${kind.name}:${token == null ? message : 'token:$token'}';

    _sweep();
    if (!_ledger.admit(key, DateTime.now())) return;
    // The same news replaces itself instead of stacking; a state token
    // replaces whatever its previous state said.
    final ({ToastificationItem item, DateTime at})? previous = _active.remove(
      key,
    );
    if (previous != null) toastification.dismiss(previous.item);
    // A third toast never appears: the oldest makes room.
    while (_active.length >= _maxVisible) {
      final String oldest = _active.keys.first;
      toastification.dismiss(_active.remove(oldest)!.item);
    }

    final Color accent = switch (kind) {
      AppToastKind.success => palette.statusOngoing,
      AppToastKind.info => palette.textSecondary,
      AppToastKind.warning => palette.warning,
      AppToastKind.error => palette.error,
    };
    final IconData icon = switch (kind) {
      AppToastKind.success => PhosphorIconsFill.checkCircle,
      AppToastKind.info => PhosphorIconsFill.info,
      AppToastKind.warning => PhosphorIconsFill.warning,
      AppToastKind.error => PhosphorIconsFill.warningOctagon,
    };

    ToastificationItem? current;
    bool handled = false;

    current = toastification.show(
      context: context,
      type: switch (kind) {
        AppToastKind.success => ToastificationType.success,
        AppToastKind.info => ToastificationType.info,
        AppToastKind.warning => ToastificationType.warning,
        AppToastKind.error => ToastificationType.error,
      },
      style: ToastificationStyle.flat,
      alignment: AlignmentDirectional.bottomCenter,
      autoCloseDuration: const Duration(seconds: 3),
      animationDuration: AppDurations.toast,
      backgroundColor: palette.surface,
      primaryColor: accent,
      foregroundColor: palette.textPrimary,
      borderRadius: BorderRadius.circular(AppRadii.large),
      borderSide: BorderSide(color: palette.divider, width: AppNavBar.borderWidth),
      margin: EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        bottom,
      ),
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.xs,
        AppSpacing.xs,
      ),
      showIcon: true,
      icon: Icon(icon, color: accent, size: 20),
      showProgressBar: false,
      dragToClose: true,
      closeOnClick: false,
      closeButton: const ToastCloseButton(showType: CloseButtonShowType.none),
      description: Text(
        message,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme?.textTheme.bodyMedium?.copyWith(
          color: palette.textPrimary,
          height: 1.2,
        ),
      ),
      title: actionLabel == null
          ? null
          : TextButton(
              onPressed: () {
                if (handled) return;
                handled = true;
                final ToastificationItem? shown = current;
                if (shown != null) toastification.dismiss(shown);
                _active.remove(key);
                onAction?.call();
              },
              style: TextButton.styleFrom(
                foregroundColor: palette.brandText,
                minimumSize: const Size(0, 32),
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: AppSpacing.sm,
                ),
                textStyle: theme?.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Text(actionLabel),
            ),
    );
    _active[key] = (item: current, at: DateTime.now());
  }

  /// Drops the entries that have already closed themselves, so a long session
  /// never leaks them and a stale entry never dismisses nothing.
  static void _sweep() {
    if (_active.isEmpty) return;
    final DateTime now = DateTime.now();
    _active.removeWhere(
      (String _, ({ToastificationItem item, DateTime at}) entry) =>
          now.difference(entry.at) > _life,
    );
  }

  static void success(BuildContext context, String message) =>
      show(context, message, kind: AppToastKind.success);

  static void info(BuildContext context, String message) =>
      show(context, message);

  static void warning(BuildContext context, String message) =>
      show(context, message, kind: AppToastKind.warning);

  static void error(BuildContext context, String message) =>
      show(context, message, kind: AppToastKind.error);
}
