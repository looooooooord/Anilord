import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:material_ui/material_ui.dart';

/// Anilord's brand palette.
///
/// [brandRed] is sampled straight from the logo. The tonal variants keep that
/// same red true — never washed out, pink or orange — on light and dark
/// surfaces respectively.
abstract final class AppColors {
  /// The brand red, extracted from the Anilord logo.
  static const Color brandRed = Color(0xFFF50417);

  /// Brand red for light surfaces, deepened just enough to stay legible on
  /// white (5:1 contrast) while reading as the logo red.
  static const Color redOnLight = Color(0xFFDE0112);

  /// Brand red for dark and AMOLED surfaces, lifted so it stays vivid against
  /// charcoal and black.
  static const Color redOnDark = Color(0xFFFF4A55);

  /// Warm neutral that balances the red without competing with it.
  static const Color neutralOnLight = Color(0xFF6E5A59);
  static const Color neutralOnDark = Color(0xFFD8BDB9);

  /// Deep charcoal, not pure black, for the dark appearance.
  static const Color charcoalSurface = Color(0xFF161213);
  static const Color charcoalScaffold = Color(0xFF121011);

  static final FlexSchemeColor lightScheme = FlexSchemeColor.from(
    primary: redOnLight,
    secondary: neutralOnLight,
    brightness: Brightness.light,
  );

  static final FlexSchemeColor darkScheme = FlexSchemeColor.from(
    primary: redOnDark,
    secondary: neutralOnDark,
    brightness: Brightness.dark,
  );

  /// Green for «available» / success, never the brand red.
  static const Color successOnLight = Color(0xFF167A3E);
  static const Color successOnDark = Color(0xFF6EDD94);

  /// Amber for invalid / warning feedback.
  static const Color warningOnLight = Color(0xFF8A5A00);
  static const Color warningOnDark = Color(0xFFF2B84B);
}

/// Semantic feedback colours that are not part of the Material [ColorScheme].
///
/// `error` stays on `ColorScheme.error`; [success] and [warning] keep enough
/// contrast on white, charcoal and true-black surfaces.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({required this.success, required this.warning});

  static const AppSemanticColors light = AppSemanticColors(
    success: AppColors.successOnLight,
    warning: AppColors.warningOnLight,
  );

  static const AppSemanticColors dark = AppSemanticColors(
    success: AppColors.successOnDark,
    warning: AppColors.warningOnDark,
  );

  final Color success;
  final Color warning;

  /// Reads the active theme's semantic colours, falling back to the brightness
  /// when a bare ThemeData is used in a test.
  static AppSemanticColors of(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return theme.extension<AppSemanticColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  AppSemanticColors copyWith({Color? success, Color? warning}) =>
      AppSemanticColors(
        success: success ?? this.success,
        warning: warning ?? this.warning,
      );

  @override
  AppSemanticColors lerp(ThemeExtension<AppSemanticColors>? other, double t) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      success: Color.lerp(success, other.success, t) ?? success,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
    );
  }
}
