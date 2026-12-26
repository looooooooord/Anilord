import 'package:anilord/core/theme/accent_theme.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/theme/app_typography.dart';
import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:material_ui/material_ui.dart';

/// Material 3 themes for the three Anilord appearances: light, dark and black.
///
/// Surfaces are pure neutral in all three: the brand red never tints a
/// background, a card, a sheet, a dialog or the navigation bar.
abstract final class AppTheme {
  static final ThemeData light = lightFor(AccentCatalog.themes.first);
  static final ThemeData dark = darkFor(AccentCatalog.themes.first);
  static final ThemeData black = blackFor(AccentCatalog.themes.first);

  static ThemeData lightFor(AccentTheme accent) =>
      _finish(_lightBase(), accent: accent);
  static ThemeData darkFor(AccentTheme accent) =>
      _finish(_darkBase(charcoal: true), accent: accent);
  static ThemeData blackFor(AccentTheme accent) =>
      _finish(_darkBase(charcoal: false), accent: accent);

  /// Neutral canvases: white cards on an off-white page, charcoal or true
  /// black on the two dark appearances.
  static const Color lightSurface = AppColors.surfaceOnLight;
  static const Color lightScaffold = AppEntryColors.light;
  static const Color blackSurface = AppColors.pureBlack;

  static const Color hairlineAlpha = Color(0x14000000);

  static const FlexSubThemesData _subThemes = FlexSubThemesData(
    interactionEffects: true,
    blendOnColors: false,
    blendOnLevel: 0,
    defaultRadius: AppRadii.medium,
    inputDecoratorBorderType: FlexInputBorderType.outline,
    tabBarIndicatorSize: TabBarIndicatorSize.tab,
    tabBarIndicatorWeight: 2,
  );

  static ThemeData _lightBase() => FlexThemeData.light(
    scheme: FlexScheme.custom,
    colors: AppColors.lightScheme,
    surface: lightSurface,
    scaffoldBackground: lightScaffold,
    surfaceMode: FlexSurfaceMode.level,
    blendLevel: 0,
    appBarStyle: FlexAppBarStyle.scaffoldBackground,
    transparentStatusBar: true,
    useMaterial3: true,
    visualDensity: VisualDensity.standard,
    fontFamily: AppTypography.fontFamily,
    subThemesData: _subThemes,
  );

  /// [charcoal] keeps a deep charcoal canvas; the black appearance uses the
  /// same palette on a true black canvas for AMOLED screens.
  static ThemeData _darkBase({required bool charcoal}) => FlexThemeData.dark(
    scheme: FlexScheme.custom,
    colors: AppColors.darkScheme,
    surface: charcoal ? AppColors.charcoalSurface : Colors.black,
    scaffoldBackground: charcoal ? AppColors.charcoalScaffold : Colors.black,
    surfaceMode: FlexSurfaceMode.level,
    blendLevel: 0,
    appBarStyle: FlexAppBarStyle.scaffoldBackground,
    transparentStatusBar: true,
    useMaterial3: true,
    visualDensity: VisualDensity.standard,
    fontFamily: AppTypography.fontFamily,
    subThemesData: _subThemes,
    darkIsTrueBlack: !charcoal,
  );

  static ThemeData _finish(ThemeData base, {AccentTheme? accent}) {
    // M3's elevation tint paints every raised surface from the primary
    // colour; a transparent tint keeps cards, menus and sheets neutral.
    final bool isDark = base.brightness == Brightness.dark;
    // Dark and black soften their text: 87% for primary, 60% for secondary
    // and 38% for disabled. The roles carry it, so every widget follows,
    // and the contrast stays well above AA on charcoal and true black.
    final AccentTheme accentTheme = accent ?? AccentCatalog.themes.first;
    final AppAccentColors accentColors =
        AppAccentColors.fromSeed(accentTheme.seed, base.brightness);
    final Color error = isDark ? AppColors.errorOnDark : AppColors.errorOnLight;
    final ColorScheme scheme = base.colorScheme.copyWith(
      surfaceTint: AppColors.transparent,
      primary: accentColors.accent,
      onPrimary: accentColors.onAccent,
      error: error,
      onError: isDark ? AppTheme.blackSurface : AppColors.surfaceOnLight,
      onSurface: isDark
          ? base.colorScheme.onSurface.withValues(alpha: 0.87)
          : base.colorScheme.onSurface,
      onSurfaceVariant: isDark
          ? base.colorScheme.onSurfaceVariant.withValues(alpha: 0.6)
          : base.colorScheme.onSurfaceVariant,
    );
    final TextTheme textTheme = AppTypography.apply(base.textTheme, scheme);
    final Color hairline = AppDividers.color(scheme);
    // One neutral interaction language: hover, focus, splash and highlight are
    // a low onSurface wash, never brand red. Red stays on primary actions and
    // the active state.
    final Color neutralHover = scheme.onSurface.withValues(alpha: 0.08);
    final Color neutralPressed = scheme.onSurface.withValues(alpha: 0.12);
    final Color neutralFocus = scheme.onSurface.withValues(alpha: 0.14);
    const RoundedRectangleBorder sheetShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadii.extraLarge),
      ),
    );

    return base.copyWith(
      colorScheme: scheme,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[
        isDark ? AppSemanticColors.dark : AppSemanticColors.light,
        accentColors,
      ],
      // One transition language everywhere. Android uses the predictive-back
      // transition where the system offers it, and falls back to the same soft
      // fade-forwards motion; the routes that set their own page keep theirs.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.fuchsia: FadeUpwardsPageTransitionsBuilder(),
        },
      ),
      primaryTextTheme: textTheme.apply(
        bodyColor: scheme.onPrimary,
        displayColor: scheme.onPrimary,
      ),
      canvasColor: base.scaffoldBackgroundColor,
      appBarTheme: AppBarTheme(
        backgroundColor: base.scaffoldBackgroundColor,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: AppColors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: AppSpacing.xl,
        toolbarHeight: AppAppBar.height,
        titleTextStyle: textTheme.headlineMedium,
        iconTheme: IconThemeData(
          size: AppSizes.iconLarge,
          color: scheme.onSurface,
        ),
        actionsIconTheme: IconThemeData(
          size: AppSizes.iconLarge,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        surfaceTintColor: AppColors.transparent,
        elevation: 0,
        shadowColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.largeShape,
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark
            ? scheme.surfaceContainerHigh
            : scheme.surfaceContainerLowest,
        surfaceTintColor: AppColors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadii.extraLargeShape,
        ),
        titleTextStyle: textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
          height: 1.6,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark
            ? scheme.surfaceContainerHigh
            : scheme.surfaceContainerLowest,
        surfaceTintColor: AppColors.transparent,
        modalBackgroundColor: isDark
            ? scheme.surfaceContainerHigh
            : scheme.surfaceContainerLowest,
        modalBarrierColor: Colors.black.withValues(alpha: 0.45),
        elevation: 0,
        shape: sheetShape,
        dragHandleColor: scheme.onSurfaceVariant.withValues(alpha: 0.3),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark
            ? scheme.surfaceContainerHigh
            : scheme.surfaceContainerLowest,
        surfaceTintColor: AppColors.transparent,
        elevation: 2,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.largeShape),
        textStyle: textTheme.bodyMedium,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: base.scaffoldBackgroundColor,
        surfaceTintColor: AppColors.transparent,
        elevation: 0,
        indicatorColor: scheme.primary.withValues(alpha: 0.14),
      ),
      tabBarTheme: TabBarThemeData(
        indicatorColor: scheme.primary,
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        dividerColor: Colors.transparent,
      ),
      dividerTheme: DividerThemeData(
        color: hairline,
        space: AppDividers.thickness,
        thickness: AppDividers.thickness,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        textColor: scheme.onSurface,
      ),
      shadowColor: isDark
          ? Colors.transparent
          : Colors.black.withValues(alpha: 0.24),
      highlightColor: neutralHover,
      splashColor: neutralPressed,
      hoverColor: neutralHover,
      focusColor: neutralFocus,
      disabledColor: scheme.onSurface.withValues(alpha: 0.38),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          overlayColor: WidgetStateProperty.resolveWith<Color?>(
            (Set<WidgetState> states) => _neutralOverlay(states, scheme),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          overlayColor: WidgetStateProperty.resolveWith<Color?>(
            (Set<WidgetState> states) => _neutralOverlay(states, scheme),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) =>
              states.contains(WidgetState.selected) ? scheme.onPrimary : null,
        ),
        trackColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) =>
              states.contains(WidgetState.selected) ? scheme.primary : null,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? Colors.transparent
              : scheme.outlineVariant,
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        selectedColor: scheme.primary.withValues(alpha: 0.16),
        checkmarkColor: scheme.primary,
        backgroundColor: scheme.surfaceContainerHighest,
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4)),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.pillShape),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHighest,
        circularTrackColor: Colors.transparent,
      ),
    );
  }

  static Color? _neutralOverlay(Set<WidgetState> states, ColorScheme scheme) {
    if (states.contains(WidgetState.pressed)) {
      return scheme.onSurface.withValues(alpha: 0.12);
    }
    if (states.contains(WidgetState.hovered) ||
        states.contains(WidgetState.focused)) {
      return scheme.onSurface.withValues(alpha: 0.08);
    }
    return null;
  }
}
