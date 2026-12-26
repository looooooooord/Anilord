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

/// Component metrics. Touch targets never drop below [touchTarget] (48dp).
abstract final class AppSizes {
  /// Screen horizontal padding on phones.
  static const double screenPadding = AppSpacing.md;

  /// Card inner padding.
  static const double cardPadding = AppSpacing.md;

  /// A hairline divider or border.
  static const double hairline = 0.5;

  /// Icons: inline, controls, navigation, and large state marks.
  static const double iconSmall = 16;
  static const double iconMedium = 20;
  static const double iconLarge = 24;
  static const double iconXLarge = 40;

  /// Every tappable control is at least this tall and wide.
  static const double touchTarget = 48;

  /// Button and input heights.
  static const double buttonHeight = 48;
  static const double buttonHeightSmall = 40;

  /// Minimum height of one settings/list row.
  static const double listItemHeight = 56;

  /// The one poster/cover aspect ratio used across the app.
  static const double posterAspectRatio = 2 / 3;

  /// The widest a reading column may grow on a tablet.
  static const double maxContentWidth = 760;

  /// A hero is wider and taller once there is room for it.
  static const double tabletHeroHeight = 520;
  static const double phoneHeroHeight = 430;
}

/// Layout breakpoints and floating-layer limits.
abstract final class AppBreakpoints {
  /// From this width a page switches to its two-pane tablet layout.
  static const double tablet = 720;
  static const double desktop = 1100;

  /// The widest a centred dialog, sheet or toast may grow.
  static const double dialogMaxWidth = 400;
  static const double sheetMaxWidth = 420;

  /// A toast never grows past this, whatever the screen width.
  static const double toastMaxWidth = 400;
  static const double toastMaxWidthFactor = 0.9;
}

/// Sizing rules for every popup: sheets, dialogs and centred surfaces.
/// One place for widths, margins, paddings, row and button heights.
abstract final class AppPopupRules {
  static const double dialogMaxWidth = AppBreakpoints.dialogMaxWidth;
  static const double sheetMaxWidth = AppBreakpoints.sheetMaxWidth;
  static const double screenMargin = AppMotion.sheetMargin;
  static const double dialogPadding = AppSpacing.xl;
  static const double sheetPadding = AppSpacing.lg;
  static const double sheetHeaderPadding = AppSpacing.sm;
  static const double rowMinHeight = AppSizes.listItemHeight;
  static const double touchTarget = AppSizes.touchTarget;
  static const double buttonHeight = AppSizes.buttonHeight;
  static const double buttonSpacing = AppSpacing.xs;
  static const double maxHeightFactor = AppMotion.sheetMaxHeightFactor;
  static const double dialogMaxHeightFactor = 0.85;
  static const double radius = AppRadii.sheet;
  static const double iconSize = AppSizes.iconMedium;
}

/// The one divider system: a hairline in the outline colour at one defined
/// alpha per appearance, so separators weigh the same in light, dark and
/// black.
abstract final class AppDividers {
  static const double thickness = AppSizes.hairline;

  /// The alpha that gives the same visual weight on a white and on a
  /// charcoal or true-black canvas.
  static double alphaFor(Brightness brightness) =>
      brightness == Brightness.dark ? 0.12 : 0.08;

  static Color color(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: alphaFor(scheme.brightness));

  /// The inset after a leading icon in a settings row.
  static const double afterLeadingIcon = 56;
}

/// Motion durations. Default curve for every animation is [AppCurves.standard].
abstract final class AppDurations {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 250);
  static const Duration standard = Duration(milliseconds: 220);
  static const Duration slow = Duration(milliseconds: 400);

  /// A light/dark switch: every token, icon and divider cross-fades together.
  static const Duration theme = Duration(milliseconds: 320);

  /// The circular reveal that carries the new appearance over the old canvas.
  static const Duration themeReveal = Duration(milliseconds: 420);

  /// A language switch: quickly out, then back in.
  static const Duration localeOut = Duration(milliseconds: 150);
  static const Duration localeIn = Duration(milliseconds: 250);

  /// A crossfade between two states of one screen (skeleton, content, empty).
  static const Duration state = Duration(milliseconds: 220);

  /// A floating sheet slides up a touch slower than it leaves.
  static const Duration sheetOpen = Duration(milliseconds: 320);
  static const Duration sheetClose = Duration(milliseconds: 220);
  static const Duration dialog = Duration(milliseconds: 220);
  static const Duration toast = Duration(milliseconds: 200);
  static const Duration toastOut = Duration(milliseconds: 150);
  static const Duration tabSwitch = Duration(milliseconds: 200);
}

/// Metrics of the one bottom message: a compact capsule that echoes the dock.
abstract final class AppToastTokens {
  /// Gap between the capsule and the dock, the keyboard or the safe area.
  static const double gap = AppSpacing.xs;

  /// The capsule grows no wider than this share of the screen.
  static const double maxWidthFactor = AppBreakpoints.toastMaxWidthFactor;
  static const double maxWidth = AppBreakpoints.toastMaxWidth;

  /// Room for a 48 dp action target above and below the text.
  static const double minHeight = AppSizes.touchTarget;
  static const double actionMinHeight = AppSizes.touchTarget;
  static const double iconSize = AppSizes.iconMedium;
  static const double radius = AppRadii.extraLarge;
  static const double borderWidth = AppNavBar.borderWidth;
  static const double maxLines = 2;

  /// The shortest and longest a message stays on screen.
  static const Duration minDuration = Duration(milliseconds: 1800);
  static const Duration maxDuration = Duration(milliseconds: 3500);
  static const Duration minActionDuration = Duration(milliseconds: 4000);
  static const Duration maxActionDuration = Duration(milliseconds: 5000);
}

abstract final class AppCurves {
  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasized = Curves.easeInOutCubicEmphasized;
  static const Curve sheet = Curves.easeOutCubic;
}

/// Motion of the shared floating layers: tab switches, sheets and toasts.
abstract final class AppMotion {
  /// Horizontal travel of the tab crossfade, in logical pixels.
  static const double tabShift = 8;

  /// Dim behind a floating sheet, before the blur.
  static const double sheetBarrierAlpha = 0.38;

  /// Blur radius of the sheet backdrop.
  static const double sheetBarrierBlur = 8;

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

  /// How far the tab bar slides down when it hides on scroll.
  static const double navDockHideOffset = 1.6;

  /// Pixels of downward scroll before the dock hides, and upward scroll
  /// before it returns.
  static const double navDockScrollThreshold = 28;

  /// The list start close enough to the top that the dock always shows.
  static const double navDockTopZone = 24;

  /// Pixels of scroll before the back-to-top control appears.
  static const double backToTopThreshold = 720;
}

/// Metrics of the system notification for a running download.
abstract final class AppNotificationTokens {
  static const int progressIdBase = 4100;
  static const int summaryId = 4199;
  static const int finishedIdBase = 4300;
}

/// Metrics of the large title app bar used by every tab.
abstract final class AppAppBar {
  static const double height = 76;
}

/// Metrics and translucency of the floating navigation bar.
abstract final class AppNavBar {
  static const double height = 64;
  static const double iconSize = 22;
  static const double labelSize = 12;
  static const double blur = 24;
  static const double borderWidth = 0.8;
  static const double inactiveIconAlpha = 0.72;
  static const double surfaceAlphaLight = 0.8;
  static const double surfaceAlphaDark = 0.62;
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
        Brightness.dark => const [],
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


/// The one entry-stage background per appearance. The Android launch and
/// native splash colour resources must match these values exactly; the CI
/// resource guard compares them.
abstract final class AppEntryColors {
  static const Color light = Color(0xFFF6F6F7);
  static const Color dark = Color(0xFF121011);

  static Color forBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;
}
