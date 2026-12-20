import 'package:material_ui/material_ui.dart';

/// Anilord's type system, built on IBM Plex Sans Arabic.
abstract final class AppTypography {
  static const String fontFamily = 'IBMPlexSansArabic';

  /// Rebuilds [base] with the brand family, balanced weights and generous
  /// line heights for Arabic, keeping the Material color roles.
  static TextTheme apply(TextTheme base, ColorScheme scheme) => TextTheme(
    displayLarge: _style(
      base.displayLarge,
      scheme.onSurface,
      56,
      FontWeight.w700,
      1.15,
    ),
    displayMedium: _style(
      base.displayMedium,
      scheme.onSurface,
      44,
      FontWeight.w700,
      1.15,
    ),
    displaySmall: _style(
      base.displaySmall,
      scheme.onSurface,
      36,
      FontWeight.w600,
      1.2,
    ),
    headlineLarge: _style(
      base.headlineLarge,
      scheme.onSurface,
      32,
      FontWeight.w700,
      1.25,
    ),
    headlineMedium: _style(
      base.headlineMedium,
      scheme.onSurface,
      27,
      FontWeight.w700,
      1.3,
    ),
    headlineSmall: _style(
      base.headlineSmall,
      scheme.onSurface,
      23,
      FontWeight.w600,
      1.35,
    ),
    titleLarge: _style(
      base.titleLarge,
      scheme.onSurface,
      20,
      FontWeight.w600,
      1.4,
    ),
    titleMedium: _style(
      base.titleMedium,
      scheme.onSurface,
      16,
      FontWeight.w600,
      1.45,
    ),
    titleSmall: _style(
      base.titleSmall,
      scheme.onSurfaceVariant,
      14,
      FontWeight.w600,
      1.45,
    ),
    bodyLarge: _style(
      base.bodyLarge,
      scheme.onSurface,
      16,
      FontWeight.w400,
      1.75,
    ),
    bodyMedium: _style(
      base.bodyMedium,
      scheme.onSurfaceVariant,
      14,
      FontWeight.w400,
      1.75,
    ),
    bodySmall: _style(
      base.bodySmall,
      scheme.onSurfaceVariant,
      12,
      FontWeight.w400,
      1.7,
    ),
    labelLarge: _style(
      base.labelLarge,
      scheme.onSurface,
      14,
      FontWeight.w600,
      1.4,
    ),
    labelMedium: _style(
      base.labelMedium,
      scheme.onSurfaceVariant,
      12,
      FontWeight.w600,
      1.4,
    ),
    labelSmall: _style(
      base.labelSmall,
      scheme.onSurfaceVariant,
      11,
      FontWeight.w500,
      1.4,
    ),
  );

  static TextStyle _style(
    TextStyle? base,
    Color color,
    double size,
    FontWeight weight,
    double height,
  ) => (base ?? const TextStyle()).copyWith(
    fontFamily: fontFamily,
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: 0,
    color: color,
  );
}
