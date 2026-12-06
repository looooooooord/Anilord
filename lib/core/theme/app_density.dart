import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/theme/app_tokens.dart';

/// The vertical rhythm of a list row: only the three measurements the row
/// uses change, so switching density never moves anything else.
@immutable
class DensityTokens {
  const DensityTokens({
    required this.rowVerticalPadding,
    required this.coverWidth,
    required this.episodeRowPadding,
    required this.notificationRowPadding,
  });

  final double rowVerticalPadding;
  final double coverWidth;

  /// Padding around an episode row in Downloads.
  final double episodeRowPadding;

  /// Padding around a notification row.
  final double notificationRowPadding;

  double get coverHeight => coverWidth * 1.5;

  static const DensityTokens comfortable = DensityTokens(
    rowVerticalPadding: AppSpacing.sm,
    coverWidth: 92,
    episodeRowPadding: AppSpacing.xs,
    notificationRowPadding: AppSpacing.sm,
  );

  static const DensityTokens compact = DensityTokens(
    rowVerticalPadding: AppSpacing.xs,
    coverWidth: 80,
    episodeRowPadding: AppSpacing.xxs,
    notificationRowPadding: AppSpacing.xs,
  );

  static DensityTokens of(ListDensity density) => switch (density) {
    ListDensity.comfortable => comfortable,
    ListDensity.compact => compact,
  };
}
