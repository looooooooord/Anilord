import 'package:anilord/core/theme/app_colors.dart';
import 'package:material_color_utilities/material_color_utilities.dart';
import 'package:material_ui/material_ui.dart';

/// A single accent theme. The id is a stable English key; the label keys are
/// localized in the l10n files.
class AccentTheme {
  const AccentTheme({
    required this.id,
    required this.seed,
    required this.tier,
    this.toneAdjustments = const <Brightness, int>{},
  });

  /// Stable English key used for persistence and sync.
  final String id;

  /// Seed color for this accent.
  final Color seed;

  /// Subscription tier gate. "free" for now; a future system can gate some.
  final String tier;

  /// Optional per-mode tone shift applied to the seed before palette
  /// generation. Positive lifts, negative deepens.
  final Map<Brightness, int> toneAdjustments;
}

/// The accent catalog. Adding a theme means adding one entry here.
class AccentCatalog {
  static const List<AccentTheme> themes = <AccentTheme>[
    AccentTheme(id: 'red', seed: Color(0xFFF50417), tier: 'free'),
    AccentTheme(id: 'sky', seed: Color(0xFF29A8E8), tier: 'free'),
    AccentTheme(id: 'grass', seed: Color(0xFF43B66B), tier: 'free'),
    AccentTheme(id: 'mika', seed: Color(0xFF8B8FE8), tier: 'free'),
    AccentTheme(id: 'sakura', seed: Color(0xFFF27BA6), tier: 'free'),
    AccentTheme(id: 'neon', seed: Color(0xFF19F0D0), tier: 'free'),
    AccentTheme(id: 'moon', seed: Color(0xFF9FB4C8), tier: 'free'),
    AccentTheme(id: 'gold', seed: Color(0xFFF2B01E), tier: 'free'),
    AccentTheme(id: 'violet', seed: Color(0xFF8E5CF0), tier: 'free'),
    AccentTheme(id: 'sunset', seed: Color(0xFFFF7A45), tier: 'free'),
  ];

  static AccentTheme byId(String? id) {
    if (id == null) return themes.first;
    for (final AccentTheme t in themes) {
      if (t.id == id) return t;
    }
    return themes.first; // fallback to red
  }
}

/// The accent roles derived for one mode. Read through ThemeExtension.
@immutable
class AppAccentColors extends ThemeExtension<AppAccentColors> {
  const AppAccentColors({
    required this.accent,
    required this.onAccent,
    required this.accentContainer,
    required this.onAccentContainer,
    required this.accentPressed,
    required this.accentOutline,
    required this.chartColors,
  });

  final Color accent;
  final Color onAccent;
  final Color accentContainer;
  final Color onAccentContainer;
  final Color accentPressed;
  final Color accentOutline;
  final List<Color> chartColors;

  static AppAccentColors of(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return theme.extension<AppAccentColors>() ??
        AppAccentColors.fromSeed(
          AccentCatalog.themes.first.seed,
          theme.brightness,
        );
  }

  /// Derive accent roles from a seed using tonal palettes.
  factory AppAccentColors.fromSeed(Color seed, Brightness brightness) {
    final Hct hct = Hct.fromInt(seed.toARGB32());
    final bool isDark = brightness == Brightness.dark;
    final int tone = brightness == Brightness.light ? 40 : 80;
    final int onTone = brightness == Brightness.light ? 100 : 20;
    final int containerTone = brightness == Brightness.light ? 90 : 30;
    final int pressedTone = brightness == Brightness.light ? 30 : 70;
    final int outlineTone = brightness == Brightness.light ? 50 : 60;

    final TonalPalette palette = TonalPalette.fromHct(hct);

    Color fromTone(int t) => Color(palette.get(t));

    Color accent = fromTone(tone);
    Color onAccent = fromTone(onTone);
    // Preserve the exact brand red look for the default accent.
    if (seed.toARGB32() == AppColors.brandRed.toARGB32()) {
      accent = isDark ? AppColors.redOnDark : AppColors.redOnLight;
      onAccent = AppColors.surfaceOnLight;
    }
    final Color container = fromTone(containerTone);
    final Color onContainer = fromTone(brightness == Brightness.light ? 10 : 90);
    final Color pressed = fromTone(pressedTone);
    final Color outline = fromTone(outlineTone);

    final List<Color> charts = <Color>[
      fromTone(40),
      fromTone(60),
      fromTone(80),
      fromTone(30),
      fromTone(50),
    ];

    return AppAccentColors(
      accent: accent,
      onAccent: onAccent,
      accentContainer: container,
      onAccentContainer: onContainer,
      accentPressed: pressed,
      accentOutline: outline,
      chartColors: charts,
    );
  }

  @override
  AppAccentColors copyWith({
    Color? accent,
    Color? onAccent,
    Color? accentContainer,
    Color? onAccentContainer,
    Color? accentPressed,
    Color? accentOutline,
    List<Color>? chartColors,
  }) =>
      AppAccentColors(
        accent: accent ?? this.accent,
        onAccent: onAccent ?? this.onAccent,
        accentContainer: accentContainer ?? this.accentContainer,
        onAccentContainer: onAccentContainer ?? this.onAccentContainer,
        accentPressed: accentPressed ?? this.accentPressed,
        accentOutline: accentOutline ?? this.accentOutline,
        chartColors: chartColors ?? this.chartColors,
      );

  @override
  AppAccentColors lerp(ThemeExtension<AppAccentColors>? other, double t) {
    if (other is! AppAccentColors) return this;
    return AppAccentColors(
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      onAccent: Color.lerp(onAccent, other.onAccent, t) ?? onAccent,
      accentContainer:
          Color.lerp(accentContainer, other.accentContainer, t) ?? accentContainer,
      onAccentContainer:
          Color.lerp(onAccentContainer, other.onAccentContainer, t) ??
              onAccentContainer,
      accentPressed:
          Color.lerp(accentPressed, other.accentPressed, t) ?? accentPressed,
      accentOutline:
          Color.lerp(accentOutline, other.accentOutline, t) ?? accentOutline,
      chartColors: other.chartColors,
    );
  }
}
