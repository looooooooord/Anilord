import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// One shimmer for the whole app.
///
/// Every placeholder is built through this widget, so the sweep, its speed and
/// its colours stay the same on every screen and follow the current theme:
/// light, dark and AMOLED each get their own quiet tones. The sweep is slow and
/// soft on purpose — a fast shimmer reads as a loading spinner, not a shape.
abstract final class AppSkeleton {
  /// How long the band takes to cross a bone.
  static const Duration sweep = Duration(milliseconds: 2400);

  static SkeletonizerConfigData configOf(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool light = scheme.brightness == Brightness.light;
    final Color base = scheme.surfaceContainerHighest;
    final Color highlight = Color.alphaBlend(
      (light ? Colors.white : Colors.white).withValues(
        alpha: light ? 0.55 : 0.10,
      ),
      base,
    );
    return SkeletonizerConfigData(
      effectResolver: (Brightness brightness) => ShimmerEffect(
        baseColor: base,
        highlightColor: highlight,
        duration: sweep,
      ),
      containersColor: base,
      textBorderRadius: const TextBoneBorderRadius.fromHeightFactor(0.6),
      justifyMultiLineText: false,
      // The switch animation is off on purpose: it rebuilds the skeleton on
      // every frame while it plays, and a placeholder that never gets content
      // (a slow or failed source) would keep the whole page rebuilding. The
      // crossfade from skeleton to content is the screen's own AnimatedSwitcher.
      enableSwitchAnimation: false,
    );
  }

  /// The app-root wrapper: every `Skeletonizer` below it inherits this one
  /// configuration, so no screen can drift into its own effect.
  static Widget root(BuildContext context, Widget child) =>
      SkeletonizerConfig(data: configOf(context), child: child);

  /// Applies the shared shimmer to [child].
  static Widget wrap(BuildContext context, {required Widget child}) {
    return SkeletonizerConfig(
      data: configOf(context),
      child: Skeletonizer(ignorePointers: true, child: child),
    );
  }
}
