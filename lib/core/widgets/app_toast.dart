import 'package:go_router/go_router.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toastification/toastification.dart';

import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_tokens.dart';

/// How a toast reads: a neutral surface with only its icon in colour.
enum AppToastKind { success, info, warning, error }

/// One floating message style for the whole app, on top of `toastification`:
/// a small neutral pill above the navigation bar (or the bottom safe area on
/// pushed screens), one line, an optional action, three seconds and a swipe.
abstract final class AppToast {
  static const Set<String> _tabs = <String>{
    '/latest',
    '/explore',
    '/library',
    '/settings',
  };

  static ToastificationItem? _current;
  static String? _lastMessage;
  static DateTime? _lastShownAt;

  /// The same message is not repeated inside this window.
  static const Duration _suppressWindow = Duration(milliseconds: 2500);

  /// Visible for tests: clears the single-toast state between test cases.
  @visibleForTesting
  static void resetForTests() {
    _current = null;
    _lastMessage = null;
    _lastShownAt = null;
  }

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
    if (_showsNavBar(context)) {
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
  }) {
    _show(
      context: context,
      message: message,
      bottom: bottomMarginFor(context),
      actionLabel: actionLabel,
      onAction: onAction,
      kind: kind,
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
  }) {
    _show(
      message: message,
      bottom: bottom,
      actionLabel: actionLabel,
      onAction: onAction,
      kind: kind,
    );
  }

  static void _show({
    BuildContext? context,
    required String message,
    required double bottom,
    String? actionLabel,
    VoidCallback? onAction,
    AppToastKind kind = AppToastKind.info,
  }) {
    final DateTime now = DateTime.now();
    if (message == _lastMessage &&
        _lastShownAt != null &&
        now.difference(_lastShownAt!) < _suppressWindow) {
      return;
    }
    _lastMessage = message;
    _lastShownAt = now;

    final ThemeData? theme = context == null ? null : Theme.of(context);
    final ColorScheme? scheme = theme?.colorScheme;
    final bool dark = theme?.brightness == Brightness.dark;
    final AppSemanticColors? semantic = theme?.extension<AppSemanticColors>();
    final Color? accent = switch (kind) {
      AppToastKind.success =>
        semantic?.success ??
            (dark ? AppColors.successOnDark : AppColors.successOnLight),
      AppToastKind.info =>
        semantic?.info ?? (dark ? AppColors.infoOnDark : AppColors.infoOnLight),
      AppToastKind.warning =>
        semantic?.warning ??
            (dark ? AppColors.warningOnDark : AppColors.warningOnLight),
      AppToastKind.error => scheme?.error ?? semantic?.error,
    };
    final IconData icon = switch (kind) {
      AppToastKind.success => AppIcons.checkCircleFill,
      AppToastKind.info => AppIcons.info,
      AppToastKind.warning => AppIcons.warning,
      AppToastKind.error => AppIcons.warningOctagonFill,
    };

    // One toast at a time: a new message replaces the visible one instead of
    // stacking above it or over the navigation dock.
    final ToastificationItem? previous = _current;
    if (previous != null) toastification.dismiss(previous);
    bool handled = false;

    _current = toastification.show(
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
      backgroundColor: scheme?.surface,
      primaryColor: accent,
      foregroundColor: scheme?.onSurface,
      borderRadius: BorderRadius.circular(AppRadii.large),
      borderSide: scheme == null
          ? null
          : BorderSide(
              color: scheme.outlineVariant.withValues(alpha: dark ? 0.5 : 0.7),
              width: AppNavBar.borderWidth,
            ),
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
          color: scheme?.onSurface,
          height: 1.2,
        ),
      ),
      title: actionLabel == null
          ? null
          : TextButton(
              onPressed: () {
                if (handled) return;
                handled = true;
                final ToastificationItem? shown = _current;
                if (shown != null) toastification.dismiss(shown);
                onAction?.call();
              },
              style: TextButton.styleFrom(
                foregroundColor: scheme?.primary,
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
