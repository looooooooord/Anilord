import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_typography.dart';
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
  static TextStyle numeric(TextStyle? base) => (base ?? const TextStyle())
      .copyWith(fontFamily: numericFamily, fontFeatures: tabular);

  // The card shared from the details page is painted without a widget tree,
  // so each of its lines keeps one fixed style on the dark card.

  static const TextStyle shareCardTitle = TextStyle(
    fontFamily: AppTypography.fontFamily,
    fontSize: 52,
    fontWeight: FontWeight.w700,
    height: 1.25,
    color: AppColors.mediaWhite,
  );

  static const TextStyle shareCardStory = TextStyle(
    fontFamily: AppTypography.fontFamily,
    fontSize: 27,
    height: 1.6,
    color: AppColors.neutralOnDark,
  );

  static const TextStyle shareCardInfo = TextStyle(
    fontFamily: AppTypography.fontFamily,
    fontSize: 29,
    fontWeight: FontWeight.w500,
    height: 1.35,
    color: AppColors.neutralOnDark,
  );

  static const TextStyle shareCardAction = TextStyle(
    fontFamily: AppTypography.fontFamily,
    fontSize: 34,
    fontWeight: FontWeight.w700,
    height: 1.35,
    color: AppColors.redOnDark,
  );

  static const TextStyle shareCardLink = TextStyle(
    fontFamily: AppTypography.fontFamily,
    fontSize: 24,
    height: 1.35,
    color: AppColors.neutralOnDark,
  );
}
