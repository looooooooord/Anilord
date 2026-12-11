import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_palette.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/theme/app_typography.dart';

/// Material 3 themes for the three Anilord appearances: light, dark and black.
///
/// Surfaces are pure neutral in all three: the brand red never tints a
/// background, a card, a sheet, a dialog or the navigation bar.
abstract final class AppTheme {
  static final ThemeData light = _finish(_lightBase(), AppPalette.light);
  static final ThemeData dark = _finish(_darkBase(charcoal: true), AppPalette.dark);
  static final ThemeData black = _finish(
    _darkBase(charcoal: false),
    AppPalette.black,
  );

  /// Neutral canvases, read from the palette so a screen and its theme can
  /// never disagree.
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightScaffold = Color(0xFFF7F7F8);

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

  static ThemeData _finish(ThemeData base, AppPalette palette) {
    // M3's elevation tint paints every raised surface from the primary
    // colour; a transparent tint keeps cards, menus and sheets neutral, and
    // the palette states every neutral explicitly instead of blending one.
    //
    // The scheme carries the palette roles, so a widget that asks the theme
    // for a colour gets the same value a screen reads from the palette. The
    // text red is `brandText`; the sampled logo red fills buttons.
    final bool isDark = base.brightness == Brightness.dark;
    final ColorScheme scheme = base.colorScheme.copyWith(
      surfaceTint: Colors.transparent,
      surface: palette.surface,
      onSurface: palette.textPrimary,
      onSurfaceVariant: palette.textSecondary,
      outlineVariant: palette.divider,
      outline: palette.divider,
      primary: palette.brandText,
      onPrimary: Colors.white,
      primaryContainer: palette.brandContainer,
      onPrimaryContainer: palette.brandText,
      secondary: palette.textSecondary,
      error: palette.error,
      onError: palette.onError,
      // Inverse roles back the snack bar: a neutral high surface, never a
      // warm charcoal in light mode.
      inverseSurface: palette.textPrimary,
      onInverseSurface: palette.background,
      surfaceContainerLowest: palette.surface,
      surfaceContainerLow: palette.surface,
      surfaceContainer: palette.surfaceHigh,
      surfaceContainerHigh: palette.surfaceHigh,
      surfaceContainerHighest: palette.surfaceHigh,
    );
    final TextTheme textTheme = AppTypography.apply(base.textTheme, scheme);
    final Color hairline = palette.divider;
    // One neutral interaction language: hover, focus, splash and highlight are
    // a low onSurface wash, never brand red. Red stays on primary actions and
    // the active state.
    final Color neutralHover = scheme.onSurface.withValues(alpha: 0.08);
    final Color neutralPressed = scheme.onSurface.withValues(alpha: 0.12);
    final Color neutralFocus = scheme.onSurface.withValues(alpha: 0.14);
    final RoundedRectangleBorder sheetShape = const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadii.extraLarge),
      ),
    );

    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: palette.background,
      canvasColor: palette.background,
      extensions: <ThemeExtension<dynamic>>[palette],
      textTheme: textTheme,
      // One filled-button red in every mode: the sampled logo red.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.brandStrong,
          foregroundColor: Colors.white,
          disabledBackgroundColor: palette.surfaceHigh,
          disabledForegroundColor: palette.textSecondary,
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      // One transition language everywhere, and one that never hides the page
      // under a popup. Flutter's page transitions fade the covered page out
      // over a full-screen `ColorScheme.surface`: a dialog or a sheet is a
      // route too, so that painted the whole app black (dark and AMOLED) or
      // white (light) behind every popup. These wrappers keep the page's
      // entrance and drop its exit, so only the popup barrier dims it.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: _PopupSafePageTransitions(
            PredictiveBackPageTransitionsBuilder(),
          ),
          TargetPlatform.iOS: _PopupSafePageTransitions(
            FadeForwardsPageTransitionsBuilder(),
          ),
          TargetPlatform.macOS: _PopupSafePageTransitions(
            FadeForwardsPageTransitionsBuilder(),
          ),
          TargetPlatform.linux: _PopupSafePageTransitions(
            FadeForwardsPageTransitionsBuilder(),
          ),
          TargetPlatform.windows: _PopupSafePageTransitions(
            FadeForwardsPageTransitionsBuilder(),
          ),
          TargetPlatform.fuchsia: _PopupSafePageTransitions(
            FadeUpwardsPageTransitionsBuilder(),
          ),
        },
      ),
      primaryTextTheme: textTheme.apply(
        bodyColor: scheme.onPrimary,
        displayColor: scheme.onPrimary,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: palette.background,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: AppSpacing.xl,
        toolbarHeight: AppAppBar.height,
        titleTextStyle: textTheme.headlineMedium,
        iconTheme: IconThemeData(size: 24, color: scheme.onSurface),
        actionsIconTheme: IconThemeData(size: 24, color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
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
        surfaceTintColor: Colors.transparent,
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
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: isDark
            ? scheme.surfaceContainerHigh
            : scheme.surfaceContainerLowest,
        modalBarrierColor: isDark
            ? Colors.black.withValues(alpha: 0.60)
            : Colors.black.withValues(alpha: 0.45),
        elevation: 0,
        shape: sheetShape,
        dragHandleColor: scheme.onSurfaceVariant.withValues(alpha: 0.3),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark
            ? scheme.surfaceContainerHigh
            : scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: AppRadii.largeShape),
        textStyle: textTheme.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.textPrimary,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: palette.background,
        ),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: AppRadii.mediumShape),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: palette.brandContainer,
      ),
      tabBarTheme: TabBarThemeData(
        indicatorColor: palette.brand,
        labelColor: palette.brandText,
        unselectedLabelColor: palette.textSecondary,
        dividerColor: Colors.transparent,
      ),
      dividerTheme: DividerThemeData(color: hairline, space: 0.5, thickness: 0.5),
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
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : null,
        ),
        trackColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : null,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? Colors.transparent
              : scheme.outlineVariant,
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        selectedColor: palette.brandContainer,
        checkmarkColor: palette.brandText,
        labelStyle: textTheme.labelMedium?.copyWith(color: palette.textPrimary),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(
          color: palette.brandText,
        ),
        backgroundColor: palette.surfaceHigh,
        side: BorderSide(color: palette.divider),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.pillShape),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: palette.brand,
        linearTrackColor: palette.surfaceHigh,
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

/// A platform page transition that only animates its own page.
///
/// Every Flutter page transition also reacts to `secondaryAnimation`: while
/// any route is pushed above, it fades its page out and paints a full-screen
/// `ColorScheme.surface` behind it. A dialog or a sheet is a route too, so a
/// popup turned the whole screen into that flat colour — black on the dark and
/// AMOLED themes. This wrapper keeps the platform entrance and drops the exit,
/// so the popup barrier is the only thing that dims the page below.
final class _PopupSafePageTransitions extends PageTransitionsBuilder {
  const _PopupSafePageTransitions(this._delegate);

  final PageTransitionsBuilder _delegate;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _delegate.buildTransitions<T>(
      route,
      context,
      animation,
      const AlwaysStoppedAnimation<double>(0),
      child,
    );
  }
}
