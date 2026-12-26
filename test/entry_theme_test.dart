import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/theme/accent_controller.dart';
import 'package:anilord/core/theme/accent_theme.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FirstApp extends ConsumerWidget {
  const _FirstApp();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppThemeMode mode = ref.watch(themeControllerProvider);
    final AccentTheme accent = ref.watch(accentThemeProvider);
    final bool amoled = ref.watch(amoledModeProvider);
    final Locale locale = ref.watch(localeControllerProvider);
    // The same expressions as AnilordApp's first MaterialApp.
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightFor(accent),
      darkTheme: amoled ? AppTheme.blackFor(accent) : AppTheme.darkFor(accent),
      themeMode: mode.themeMode,
      themeAnimationDuration: Duration.zero,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: Builder(
        builder: (BuildContext context) {
          final ThemeData theme = Theme.of(context);
          return ColoredBox(
            key: const Key('first-canvas'),
            color: theme.scaffoldBackgroundColor,
            child: Center(
              child: Text('${theme.brightness.name}-${locale.languageCode}'),
            ),
          );
        },
      ),
    );
  }
}

void main() {
  testWidgets('the first MaterialApp already uses the saved theme and locale', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      StorageKeys.themeMode: 'dark',
      StorageKeys.locale: 'en',
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const _FirstApp(),
      ),
    );
    // Very first frame: no default light theme and no animation to dark.
    expect(find.text('dark-en'), findsOneWidget);
    final ColoredBox canvas = tester.widget<ColoredBox>(
      find.byKey(const Key('first-canvas')),
    );
    expect(canvas.color, AppTheme.dark.scaffoldBackgroundColor);
    final MaterialApp app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
    expect(app.themeAnimationDuration, Duration.zero);
    final BuildContext context = tester.element(find.byKey(const Key('first-canvas')));
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(Localizations.localeOf(context).languageCode, 'en');

    await tester.pump(const Duration(milliseconds: 16));
    expect(Theme.of(tester.element(find.byKey(const Key('first-canvas')))).brightness, Brightness.dark);
  });

  testWidgets('saved light theme is used on the first frame too', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      StorageKeys.themeMode: 'light',
      StorageKeys.locale: 'ar',
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const _FirstApp(),
      ),
    );
    expect(find.text('light-ar'), findsOneWidget);
    final MaterialApp app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.light);
    expect(app.themeAnimationDuration, Duration.zero);
  });
}
