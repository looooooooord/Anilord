import 'package:material_ui/material_ui.dart';

/// Spacing scale. Every gap, inset and padding in the app comes from here.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Corner radii, from small surfaces up to fully rounded pills.
abstract final class AppRadii {
  static const double small = 8;
  static const double medium = 12;
  static const double large = 16;
  static const double extraLarge = 24;
  static const double sheet = 28;
  static const double pill = 999;

  static const BorderRadius sheetShape = BorderRadius.all(
    Radius.circular(sheet),
  );

  static const BorderRadius smallShape = BorderRadius.all(
    Radius.circular(small),
  );
  static const BorderRadius mediumShape = BorderRadius.all(
    Radius.circular(medium),
  );
  static const BorderRadius largeShape = BorderRadius.all(
    Radius.circular(large),
  );
  static const BorderRadius extraLargeShape = BorderRadius.all(
    Radius.circular(extraLarge),
  );
  static const BorderRadius pillShape = BorderRadius.all(Radius.circular(pill));
}

/// Motion durations. Default curve for every animation is [AppCurves.standard].
abstract final class AppDurations {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 400);

  /// One full page moves in this time: a step, a page turn, a route push.
  static const Duration page = Duration(milliseconds: 320);

  /// A floating sheet slides up a touch slower than it leaves.
  static const Duration sheetOpen = Duration(milliseconds: 320);
  static const Duration sheetClose = Duration(milliseconds: 220);
  static const Duration dialog = Duration(milliseconds: 220);
  static const Duration toast = Duration(milliseconds: 220);
  static const Duration tabSwitch = Duration(milliseconds: 200);

  /// The dock's own show/hide and active-icon motion.
  static const Duration dock = Duration(milliseconds: 220);
}

abstract final class AppCurves {
  static const Curve standard = Curves.easeOutCubic;
  static const Curve sheet = Curves.easeOutCubic;
}

/// Motion of the shared floating layers: tab switches, sheets and toasts.
abstract final class AppMotion {
  /// Horizontal travel of the tab crossfade, in logical pixels.
  static const double tabShift = 8;

  /// Dim behind every popup: soft enough that the page stays readable.
  ///
  /// Light mode dims to 45%; dark and AMOLED go to 60%, because a near-black
  /// page would otherwise read as the popup covering it completely.
  static const double sheetBarrierAlphaLight = 0.45;
  static const double sheetBarrierAlphaDark = 0.60;

  /// Distance a floating sheet keeps from the screen edges.
  static const double sheetMargin = 16;

  /// Elevation that lifts a sheet off the page on light surfaces.
  static const double sheetElevation = 18;

  /// Opacity of that shadow (light) and of the hairline around dark sheets.
  static const double sheetShadowAlpha = 0.26;
  static const double sheetBorderAlpha = 0.34;

  /// The tallest a floating sheet may grow, as a share of the screen.
  static const double sheetMaxHeightFactor = 0.85;

  /// Scale a dialog settles from.
  static const double dialogScaleFrom = 0.94;
}

/// Metrics of the system notification for a running download.
abstract final class AppNotificationTokens {
  static const int progressIdBase = 4100;
  static const int summaryId = 4199;
  static const int finishedIdBase = 4300;
}

/// The two icon sizes the app uses, and nothing else.
abstract final class AppIconSizes {
  /// Inline icons that sit in a line of text or in a small control.
  static const double small = 20;

  /// Icons in a bar, a tab or a list row.
  static const double regular = 24;
}

/// Metrics of the large title app bar used by every tab.
abstract final class AppAppBar {
  static const double height = 76;
}

/// Metrics and translucency of the floating navigation bar.
abstract final class AppNavBar {
  static const double height = 64;
  static const double iconSize = AppIconSizes.regular;
  static const double labelSize = 12;
  static const double borderWidth = 0.8;
  static const double inactiveIconAlpha = 0.72;

  /// The bar paints a solid surface: there is no blur behind it, so the tint
  /// stays almost opaque to keep a poster from showing through the labels.
  static const double surfaceAlphaLight = 0.95;
  static const double surfaceAlphaDark = 0.93;
  static const double borderAlpha = 0.32;
  static const double highlightAlphaLight = 0.1;
  static const double highlightAlphaDark = 0.18;
}

/// Soft elevation presets: visible but gentle in light mode, almost gone on
/// dark and AMOLED surfaces.
abstract final class AppShadows {
  static List<BoxShadow> floating(Brightness brightness) =>
      switch (brightness) {
        Brightness.light => const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: AppSpacing.xl,
            offset: Offset(0, AppSpacing.xs),
          ),
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: AppSpacing.xxs,
            offset: Offset(0, 1),
          ),
        ],
        // A dark bar still lifts a little: one wide, very soft black shadow,
        // never a glow.
        Brightness.dark => const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: AppSpacing.xl,
            offset: Offset(0, AppSpacing.xs),
          ),
        ],
      };

  static List<BoxShadow> raised(Brightness brightness) => switch (brightness) {
    Brightness.light => const [
      BoxShadow(
        color: Color(0x0F000000),
        blurRadius: AppSpacing.md,
        offset: Offset(0, AppSpacing.xxs),
      ),
    ],
    Brightness.dark => const [],
  };
}
