import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_palette.dart';

/// Anilord's brand palette.
///
/// [brandRed] is sampled straight from the logo. Light and dark build their
/// [FlexSchemeColor] from the palette's own text red, so a red *label* is
/// always legible, while filled buttons keep the sampled logo red.
abstract final class AppColors {
  /// The brand red, extracted from the Anilord logo.
  static const Color brandRed = Color(0xFFF50417);

  /// The same red, deepened for a white label on a filled button.
  static const Color brandFill = Color(0xFFDE0112);

  /// Red for text and icons: deepened on light, lifted on dark.
  static const Color redOnLight = Color(0xFFC2000F);
  static const Color redOnDark = Color(0xFFFF6B73);

  /// Charcoal and true black canvases of the two dark appearances.
  static const Color charcoalSurface = Color(0xFF0F0F11);
  static const Color charcoalScaffold = Color(0xFF0F0F11);

  static final FlexSchemeColor lightScheme = FlexSchemeColor.from(
    primary: redOnLight,
    secondary: AppPalette.light.textSecondary,
    brightness: Brightness.light,
  );

  static final FlexSchemeColor darkScheme = FlexSchemeColor.from(
    primary: redOnDark,
    secondary: AppPalette.dark.textSecondary,
    brightness: Brightness.dark,
  );
}
