import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A rounded filled field shared by every auth screen: brand-red focus ring,
/// optional prefix icon, and an eye toggle for passwords.
class AuthTextField extends StatelessWidget {
  const AuthTextField({
    required this.controller,
    required this.label,
    this.hint,
    this.icon,
    this.focusNode,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.obscureText = false,
    this.onToggleVisibility,
    this.visibilityLabel,
    this.validator,
    this.enabled = true,
    this.onFieldSubmitted,
    this.onChanged,
    this.inputFormatters,
    this.prefixText,
    this.nextFocus,
    this.autofocus = false,
    this.errorText,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final IconData? icon;
  final FocusNode? focusNode;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final bool obscureText;
  final VoidCallback? onToggleVisibility;
  final String? visibilityLabel;
  final String? Function(String? value)? validator;
  final bool enabled;
  final ValueChanged<String>? onFieldSubmitted;
  final ValueChanged<String>? onChanged;

  /// Input formatters applied to the field.
  final List<TextInputFormatter>? inputFormatters;

  /// Fixed text shown inside the field before the value, e.g. «@».
  final String? prefixText;

  /// Focus node to move to on «next»; submitting happens on «done».
  final FocusNode? nextFocus;

  /// Whether the field takes focus as soon as it opens.
  final bool autofocus;

  /// A red line under the field, used when the backend rejects the value
  /// (for example an email that already has an account).
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isDark = theme.brightness == Brightness.dark;

    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: AppRadii.largeShape,
      borderSide: BorderSide(color: color, width: width),
    );

    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      enabled: enabled,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      obscureText: obscureText,
      validator: validator,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      onFieldSubmitted: (String value) {
        onFieldSubmitted?.call(value);
        if (textInputAction == TextInputAction.next) nextFocus?.requestFocus();
      },
      style: theme.textTheme.bodyLarge,
      cursorColor: scheme.primary,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        errorText: errorText,
        prefixText: prefixText,
        prefixStyle: theme.textTheme.bodyLarge?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
        labelStyle: theme.textTheme.bodyLarge?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        floatingLabelStyle: theme.textTheme.bodySmall?.copyWith(
          color: scheme.primary,
          fontWeight: FontWeight.w600,
        ),
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(
          alpha: isDark ? 0.5 : 0.55,
        ),
        prefixIcon: icon == null
            ? null
            : Icon(icon, size: 20, color: scheme.onSurfaceVariant),
        suffixIcon: onToggleVisibility == null
            ? null
            : IconButton(
                onPressed: onToggleVisibility,
                tooltip: visibilityLabel,
                color: scheme.onSurfaceVariant,
                icon: Icon(
                  obscureText ? AppIcons.eye : AppIcons.eyeSlash,
                  size: 20,
                ),
              ),
        border: border(AppColors.transparent, 0),
        enabledBorder: border(
          scheme.outlineVariant.withValues(alpha: isDark ? 0.4 : 0.6),
          1,
        ),
        focusedBorder: border(scheme.primary, 1.6),
        errorBorder: border(scheme.error, 1),
        focusedErrorBorder: border(scheme.error, 1.6),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        errorMaxLines: 2,
        errorStyle: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
      ),
    );
  }
}
