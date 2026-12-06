import 'package:material_ui/material_ui.dart';

/// Numeric text styles.
///
/// The bundled brand family has proportional Arabic-Indic digits, so every
/// changing number uses the tabular cut of the same typeface
/// (`AnilordNumeric`): identical glyphs, one shared advance for ٠–٩ and for
/// 0–9. The `tnum` feature stays requested for platforms that expose it.
abstract final class AppTextStyles {
  static const String numericFamily = 'AnilordNumeric';

  static const List<FontFeature> tabular = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  /// [base] with the tabular numeric family, so counters never jiggle.
  static TextStyle numeric(TextStyle? base) =>
      (base ?? const TextStyle()).copyWith(
        fontFamily: numericFamily,
        fontFeatures: tabular,
      );
}
