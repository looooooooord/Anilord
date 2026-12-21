import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';

/// Live semantic state of a form value, beyond a plain error string.
enum AppFieldStatus { none, available, taken }

/// The app's only text field. Labels, hints, errors and semantic states share
/// one frame, one 48dp height and one focus/pressed treatment in RTL and LTR.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.errorText,
    this.statusMessage,
    this.status = AppFieldStatus.none,
    this.prefixIcon,
    this.suffixIcon,
    this.obscureText = false,
    this.enabled = true,
    this.maxLines = 1,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.autofocus = false,
    this.textCapitalization = TextCapitalization.none,
    this.maxLength,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final String? errorText;
  final String? statusMessage;
  final AppFieldStatus status;
  final IconData? prefixIcon;
  final IconData? suffixIcon;
  final bool obscureText;
  final bool enabled;
  final int maxLines;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final bool autofocus;
  final TextCapitalization textCapitalization;
  final int? maxLength;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppSemanticColors semantic = AppSemanticColors.of(context);
    final bool hasStatus = status != AppFieldStatus.none;
    final Color statusColor = switch (status) {
      AppFieldStatus.available => semantic.success,
      AppFieldStatus.taken => semantic.error,
      AppFieldStatus.none => scheme.onSurfaceVariant,
    };
    final IconData? stateIcon = switch (status) {
      AppFieldStatus.available => AppIcons.checkCircleFill,
      AppFieldStatus.taken => AppIcons.xCircleFill,
      AppFieldStatus.none => null,
    };
    final String? message = hasStatus
        ? (statusMessage ?? errorText)
        : (errorText ?? statusMessage);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSizes.touchTarget,
            maxWidth: AppSizes.maxContentWidth,
          ),
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            autofocus: autofocus,
            enabled: enabled,
            obscureText: obscureText,
            maxLines: obscureText ? 1 : maxLines,
            minLines: 1,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            textCapitalization: textCapitalization,
            maxLength: maxLength,
            style: theme.textTheme.bodyLarge,
            decoration: InputDecoration(
              labelText: label,
              hintText: hint,
              counterText: '',
              prefixIcon: prefixIcon == null
                  ? null
                  : Icon(prefixIcon, size: AppSizes.iconMedium),
              suffixIcon: suffixIcon == null
                  ? (stateIcon == null
                        ? null
                        : Icon(
                            stateIcon,
                            size: AppSizes.iconMedium,
                            color: statusColor,
                          ))
                  : Icon(suffixIcon, size: AppSizes.iconMedium),
              errorText: hasStatus ? null : errorText,
              errorMaxLines: 2,
              contentPadding: const EdgeInsetsDirectional.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              border: OutlineInputBorder(
                borderRadius: AppRadii.largeShape,
                borderSide: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: AppRadii.largeShape,
                borderSide: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: AppRadii.largeShape,
                borderSide: BorderSide(color: scheme.primary, width: 1.5),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: AppRadii.largeShape,
                borderSide: BorderSide(color: semantic.error),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: AppRadii.largeShape,
                borderSide: BorderSide(color: semantic.error, width: 1.5),
              ),
            ),
          ),
        ),
        if (message != null && message.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (hasStatus && stateIcon != null) ...<Widget>[
                Icon(stateIcon, size: AppSizes.iconSmall, color: statusColor),
                const SizedBox(width: AppSpacing.xxs),
              ],
              Expanded(
                child: Text(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: hasStatus
                        ? statusColor
                        : (errorText != null
                              ? semantic.error
                              : scheme.onSurfaceVariant),
                    fontWeight: hasStatus ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// One selectable pill used by filters, seasons, parts and content choices.
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.icon,
    this.enabled = true,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final IconData? icon;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool dark = theme.brightness == Brightness.dark;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: selected
            ? scheme.primary.withValues(alpha: dark ? 0.2 : 0.12)
            : scheme.surfaceContainerHighest,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected
                ? scheme.primary
                : scheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? () => onSelected?.call(!selected) : null,
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSizes.touchTarget,
              minWidth: AppSizes.touchTarget,
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: AppSpacing.md,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (icon != null) ...<Widget>[
                    Icon(
                      icon,
                      size: AppSizes.iconSmall,
                      color: selected
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: selected ? scheme.primary : scheme.onSurface,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
