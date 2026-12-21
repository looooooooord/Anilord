import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/motion.dart';
import 'package:material_ui/material_ui.dart';

/// The visual weight of a button. One primary button per screen area; every
/// other action is secondary, text or destructive.
enum AppButtonVariant { primary, secondary, text, destructive }

/// The app's only button. It fixes the height at 48dp, keeps the same width
/// while loading (the label stays in the layout, hidden under the spinner),
/// and gives every variant the same neutral press feedback.
class AppButton extends StatelessWidget {
  const AppButton({
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.loading = false,
    this.expand = false,
    this.compact = false,
    this.autofocus = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;
  final bool loading;
  final bool expand;

  /// Uses the 40dp height for dense rows such as dialog footers.
  final bool compact;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppSemanticColors semantic = AppSemanticColors.of(context);
    final double height = compact
        ? AppSizes.buttonHeightSmall
        : AppSizes.buttonHeight;
    final bool enabled = onPressed != null && !loading;

    final Widget content = Stack(
      alignment: Alignment.center,
      children: <Widget>[
        Opacity(
          opacity: loading ? 0 : 1,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: AppSizes.iconMedium),
                const SizedBox(width: AppSpacing.xs),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
        if (loading)
          SizedBox(
            width: AppSizes.iconMedium,
            height: AppSizes.iconMedium,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: switch (variant) {
                AppButtonVariant.primary ||
                AppButtonVariant.destructive => scheme.onPrimary,
                _ => scheme.primary,
              },
            ),
          ),
      ],
    );

    final EdgeInsetsGeometry padding = EdgeInsetsDirectional.symmetric(
      horizontal: compact ? AppSpacing.md : AppSpacing.lg,
    );
    const OutlinedBorder shape = RoundedRectangleBorder(
      borderRadius: AppRadii.pillShape,
    );
    final TextStyle? textStyle = theme.textTheme.labelLarge;
    final Duration duration = motionDuration(context, AppDurations.fast);
    final Widget button = switch (variant) {
      AppButtonVariant.primary => FilledButton(
        onPressed: enabled ? onPressed : null,
        autofocus: autofocus,
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll<Size>(Size(0, height)),
          padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(padding),
          shape: const WidgetStatePropertyAll<OutlinedBorder>(shape),
          textStyle: WidgetStatePropertyAll<TextStyle?>(textStyle),
          backgroundColor: WidgetStateProperty.resolveWith<Color?>(
            (Set<WidgetState> states) => states.contains(WidgetState.disabled)
                ? scheme.onSurface.withValues(alpha: 0.12)
                : scheme.primary,
          ),
          foregroundColor: WidgetStateProperty.resolveWith<Color?>(
            (Set<WidgetState> states) => states.contains(WidgetState.disabled)
                ? scheme.onSurface.withValues(alpha: 0.38)
                : scheme.onPrimary,
          ),
          animationDuration: duration,
        ),
        child: content,
      ),
      AppButtonVariant.secondary => OutlinedButton(
        onPressed: enabled ? onPressed : null,
        autofocus: autofocus,
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll<Size>(Size(0, height)),
          padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(padding),
          shape: const WidgetStatePropertyAll<OutlinedBorder>(shape),
          textStyle: WidgetStatePropertyAll<TextStyle?>(textStyle),
          foregroundColor: WidgetStateProperty.resolveWith<Color?>(
            (Set<WidgetState> states) => states.contains(WidgetState.disabled)
                ? scheme.onSurface.withValues(alpha: 0.38)
                : scheme.onSurface,
          ),
          backgroundColor: WidgetStateProperty.resolveWith<Color?>(
            (Set<WidgetState> states) =>
                scheme.surfaceContainerHighest.withValues(
                  alpha: states.contains(WidgetState.disabled) ? 0.4 : 0.8,
                ),
          ),
          side: WidgetStatePropertyAll<BorderSide>(
            BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.55)),
          ),
          animationDuration: duration,
        ),
        child: content,
      ),
      AppButtonVariant.text => TextButton(
        onPressed: enabled ? onPressed : null,
        autofocus: autofocus,
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll<Size>(Size(0, height)),
          padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(padding),
          shape: const WidgetStatePropertyAll<OutlinedBorder>(shape),
          textStyle: WidgetStatePropertyAll<TextStyle?>(textStyle),
          foregroundColor: WidgetStateProperty.resolveWith<Color?>(
            (Set<WidgetState> states) => states.contains(WidgetState.disabled)
                ? scheme.onSurface.withValues(alpha: 0.38)
                : scheme.primary,
          ),
          animationDuration: duration,
        ),
        child: content,
      ),
      AppButtonVariant.destructive => FilledButton(
        onPressed: enabled ? onPressed : null,
        autofocus: autofocus,
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll<Size>(Size(0, height)),
          padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(padding),
          shape: const WidgetStatePropertyAll<OutlinedBorder>(shape),
          textStyle: WidgetStatePropertyAll<TextStyle?>(textStyle),
          backgroundColor: WidgetStateProperty.resolveWith<Color?>(
            (Set<WidgetState> states) => states.contains(WidgetState.disabled)
                ? scheme.onSurface.withValues(alpha: 0.12)
                : semantic.error,
          ),
          foregroundColor: WidgetStateProperty.resolveWith<Color?>(
            (Set<WidgetState> states) => states.contains(WidgetState.disabled)
                ? scheme.onSurface.withValues(alpha: 0.38)
                : scheme.onPrimary,
          ),
          animationDuration: duration,
        ),
        child: content,
      ),
    };

    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// A 48dp icon-only control with a tooltip and the same disabled/loading rules.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
    this.loading = false,
    this.filled = false,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;
  final bool loading;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color foreground =
        color ?? (filled ? scheme.onPrimary : scheme.onSurface);
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: AppSizes.touchTarget,
        height: AppSizes.touchTarget,
        child: IconButton(
          onPressed: loading ? null : onPressed,
          style: IconButton.styleFrom(
            backgroundColor: filled ? scheme.primary : null,
            foregroundColor: foreground,
            disabledForegroundColor: scheme.onSurface.withValues(alpha: 0.38),
          ),
          icon: loading
              ? SizedBox(
                  width: AppSizes.iconMedium,
                  height: AppSizes.iconMedium,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: foreground,
                  ),
                )
              : Icon(icon, size: AppSizes.iconLarge),
        ),
      ),
    );
  }
}

/// The one back/close control for top bars.
class AppBackButton extends StatelessWidget {
  const AppBackButton({this.onPressed, this.close = false, super.key});

  final VoidCallback? onPressed;
  final bool close;

  @override
  Widget build(BuildContext context) {
    return AppIconButton(
      icon: close ? AppIcons.close : AppIcons.back,
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
    );
  }
}
