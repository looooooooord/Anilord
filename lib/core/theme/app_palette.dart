import 'package:material_ui/material_ui.dart';

/// Every colour Anilord paints, in the three appearances it supports.
///
/// One palette carries the neutral canvas, the brand red and the fixed
/// semantics (rating, statuses, warning, error). Screens read it through
/// [AppPaletteX.palette] instead of naming a literal, so light, dark and
/// AMOLED stay in step and a grey never picks up a red tint.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceHigh,
    required this.textPrimary,
    required this.textSecondary,
    required this.divider,
    required this.brand,
    required this.brandStrong,
    required this.brandText,
    required this.brandContainer,
    required this.ratingGold,
    required this.statusOngoing,
    required this.statusUpcoming,
    required this.statusPaused,
    required this.newBadge,
    required this.warning,
    required this.error,
    required this.onError,
    required this.scrim,
    required this.heroFadeStart,
  });

  /// The page itself: screen body, app bars, large titles, tab rows and the
  /// sticky date headers all sit on this colour.
  final Color background;

  /// A raised surface: nav bar, sheets, dialogs, popups, cards, search field.
  final Color surface;

  /// A raised surface one step up: pressed rows, inputs, settings cards.
  final Color surfaceHigh;

  final Color textPrimary;
  final Color textSecondary;
  final Color divider;

  /// The logo red, sampled from the mark. Used for accents and indicators.
  final Color brand;

  /// The logo red deepened just enough for a filled button's white label.
  final Color brandStrong;

  /// Red for text and icons: deepened on light, lifted on dark so it stays
  /// above 4.5:1 on its own surface.
  final Color brandText;

  /// The soft red wash behind a selected tab, chip or filter.
  final Color brandContainer;

  /// The rating star: the same gold in every mode, hero included.
  final Color ratingGold;

  final Color statusOngoing;
  final Color statusUpcoming;
  final Color statusPaused;

  /// «جديد»: distinct from the neutral episode chip, readable on every mode.
  final Color newBadge;

  final Color warning;
  final Color error;
  final Color onError;

  /// Image scrim and the black the hero gradient fades through.
  final Color scrim;
  final Color heroFadeStart;

  static const AppPalette light = AppPalette(
    background: Color(0xFFF7F7F8),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFEFEFF1),
    textPrimary: Color(0xFF161618),
    textSecondary: Color(0xFF5C5C63),
    divider: Color(0xFFE4E4E7),
    brand: Color(0xFFF50417),
    brandStrong: Color(0xFFDE0112),
    brandText: Color(0xFFC2000F),
    brandContainer: Color(0xFFFDECEE),
    ratingGold: Color(0xFFF5B301),
    statusOngoing: Color(0xFF1E8E4E),
    statusUpcoming: Color(0xFF2B5CE0),
    statusPaused: Color(0xFF9A6A00),
    newBadge: Color(0xFFD4000F),
    warning: Color(0xFF9A6A00),
    error: Color(0xFFB3261E),
    onError: Color(0xFFFFFFFF),
    scrim: Color(0xFF000000),
    heroFadeStart: Color(0xFF1A1A1D),
  );

  static const AppPalette dark = AppPalette(
    background: Color(0xFF0F0F11),
    surface: Color(0xFF17171A),
    surfaceHigh: Color(0xFF202024),
    textPrimary: Color(0xFFEDEDEF),
    textSecondary: Color(0xFFA8A8B0),
    divider: Color(0xFF2A2A2F),
    brand: Color(0xFFF50417),
    brandStrong: Color(0xFFDE0112),
    brandText: Color(0xFFFF6B73),
    brandContainer: Color(0xFF2A1418),
    ratingGold: Color(0xFFF5B301),
    statusOngoing: Color(0xFF5BD68B),
    statusUpcoming: Color(0xFF7EA1FF),
    statusPaused: Color(0xFFF5B301),
    newBadge: Color(0xFFFF6B73),
    warning: Color(0xFFE0A03C),
    error: Color(0xFFFF6B6B),
    onError: Color(0xFF2B0A0A),
    scrim: Color(0xFF000000),
    heroFadeStart: Color(0xFF1A1A1D),
  );

  static const AppPalette black = AppPalette(
    background: Color(0xFF000000),
    surface: Color(0xFF0E0E10),
    surfaceHigh: Color(0xFF18181B),
    textPrimary: Color(0xFFEDEDEF),
    textSecondary: Color(0xFFA8A8B0),
    divider: Color(0xFF222226),
    brand: Color(0xFFF50417),
    brandStrong: Color(0xFFDE0112),
    brandText: Color(0xFFFF6B73),
    brandContainer: Color(0xFF241114),
    ratingGold: Color(0xFFF5B301),
    statusOngoing: Color(0xFF5BD68B),
    statusUpcoming: Color(0xFF7EA1FF),
    statusPaused: Color(0xFFF5B301),
    newBadge: Color(0xFFFF6B73),
    warning: Color(0xFFE0A03C),
    error: Color(0xFFFF6B6B),
    onError: Color(0xFF2B0A0A),
    scrim: Color(0xFF000000),
    heroFadeStart: Color(0xFF101012),
  );

  static AppPalette of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  @override
  AppPalette copyWith({
    Color? background,
    Color? surface,
    Color? surfaceHigh,
    Color? textPrimary,
    Color? textSecondary,
    Color? divider,
    Color? brand,
    Color? brandStrong,
    Color? brandText,
    Color? brandContainer,
    Color? ratingGold,
    Color? statusOngoing,
    Color? statusUpcoming,
    Color? statusPaused,
    Color? newBadge,
    Color? warning,
    Color? error,
    Color? onError,
    Color? scrim,
    Color? heroFadeStart,
  }) {
    return AppPalette(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceHigh: surfaceHigh ?? this.surfaceHigh,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      divider: divider ?? this.divider,
      brand: brand ?? this.brand,
      brandStrong: brandStrong ?? this.brandStrong,
      brandText: brandText ?? this.brandText,
      brandContainer: brandContainer ?? this.brandContainer,
      ratingGold: ratingGold ?? this.ratingGold,
      statusOngoing: statusOngoing ?? this.statusOngoing,
      statusUpcoming: statusUpcoming ?? this.statusUpcoming,
      statusPaused: statusPaused ?? this.statusPaused,
      newBadge: newBadge ?? this.newBadge,
      warning: warning ?? this.warning,
      error: error ?? this.error,
      onError: onError ?? this.onError,
      scrim: scrim ?? this.scrim,
      heroFadeStart: heroFadeStart ?? this.heroFadeStart,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t) ?? b;
    return AppPalette(
      background: mix(background, other.background),
      surface: mix(surface, other.surface),
      surfaceHigh: mix(surfaceHigh, other.surfaceHigh),
      textPrimary: mix(textPrimary, other.textPrimary),
      textSecondary: mix(textSecondary, other.textSecondary),
      divider: mix(divider, other.divider),
      brand: mix(brand, other.brand),
      brandStrong: mix(brandStrong, other.brandStrong),
      brandText: mix(brandText, other.brandText),
      brandContainer: mix(brandContainer, other.brandContainer),
      ratingGold: mix(ratingGold, other.ratingGold),
      statusOngoing: mix(statusOngoing, other.statusOngoing),
      statusUpcoming: mix(statusUpcoming, other.statusUpcoming),
      statusPaused: mix(statusPaused, other.statusPaused),
      newBadge: mix(newBadge, other.newBadge),
      warning: mix(warning, other.warning),
      error: mix(error, other.error),
      onError: mix(onError, other.onError),
      scrim: mix(scrim, other.scrim),
      heroFadeStart: mix(heroFadeStart, other.heroFadeStart),
    );
  }
}

extension AppPaletteX on BuildContext {
  /// The active palette. Falls back to the brightness's own palette when a
  /// widget is built outside the app theme (an error card, a test).
  AppPalette get palette {
    final ThemeData theme = Theme.of(this);
    return theme.extension<AppPalette>() ?? AppPalette.of(theme.brightness);
  }
}
