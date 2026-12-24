import 'package:anilord/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

/// The app's gradients, built from tokens only.
///
/// Every page gradient ends on the exact colour of the surface underneath it,
/// with the same hue and only the alpha changing. A gradient that ends on a
/// slightly different white than the page below leaves the visible band that
/// appeared under the Latest hero.
abstract final class AppGradients {
  /// The hero's bottom scrim: transparent artwork, then the page colour.
  ///
  /// [page] is the surrounding page background (the scaffold colour), not the
  /// card surface. The last stop is fully opaque and identical to [page], so
  /// the hero edge and the page meet with no seam.
  static LinearGradient heroScrim(Color page) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[
      page.withValues(alpha: 0),
      page.withValues(alpha: 0.72),
      page,
    ],
    stops: const <double>[0.42, 0.88, 1],
  );

  /// A top fade that keeps status icons legible over artwork.
  static const LinearGradient heroTopFade = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[AppColors.heroTopScrim, AppColors.transparent],
    stops: <double>[0, 0.32],
  );

  /// Text over a cover: a fixed media scrim, never a theme colour, because it
  /// sits on the picture and must stay dark in every appearance.
  static const LinearGradient coverTextScrim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[AppColors.transparent, AppColors.coverBottomScrim],
    stops: <double>[0.35, 1],
  );

  /// A page top fade for app bars that float over content.
  static LinearGradient pageTopFade(Color page) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[page, page.withValues(alpha: 0)],
  );
}
