import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/anime_list_card.dart';
import 'package:anilord/features/explore/presentation/widgets/explore_search_field.dart';

/// The list row and the search pill at the three reference widths, both text
/// scales, both directions, both brightnesses: nothing may overflow.
void main() {
  final List<(Size, double, bool, Brightness)> cases =
      <(Size, double, bool, Brightness)>[
        (const Size(360, 800), 1, true, Brightness.light),
        (const Size(360, 800), 1.3, true, Brightness.dark),
        (const Size(412, 915), 1, false, Brightness.dark),
        (const Size(412, 915), 1.3, false, Brightness.light),
        (const Size(800, 1280), 1.3, true, Brightness.dark),
        (const Size(800, 1280), 1, false, Brightness.light),
      ];

  for (final (Size size, double scale, bool rtl, Brightness brightness)
      in cases) {
    testWidgets('no overflow at ${size.width} x ${size.height}, $scale, '
        '${rtl ? 'RTL' : 'LTR'}, ${brightness.name}', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final AnimeSummary anime = AnimeSummary(
        ref: const AnimeRef(sourceId: 's', key: 'a'),
        title: rtl
            ? 'مُحَمَّد وعلي: ون بيس 1000 — قصة طويلة جداً لاختبار السطرين'
            : 'Steins;Gate 0: A Very Long Title That Needs Two Lines 1000',
        coverUrl: '',
        genres: const <String>['أكشن', 'مغامرة'],
        rating: 8.7,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: brightness == Brightness.dark
                ? ThemeMode.dark
                : ThemeMode.light,
            locale: Locale(rtl ? 'ar' : 'en'),
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Directionality(
              textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              child: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(scale),
                ),
                child: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: <Widget>[
                        ExploreSearchField(
                          controller: TextEditingController(),
                          focusNode: FocusNode(),
                          hint: 'ابحث عن أنمي',
                          clearTooltip: 'مسح',
                          filtersTooltip: 'تصفية',
                          activeFilters: 0,
                          hints: const <String>['ون بيس'],
                          onChanged: (_) {},
                          onSubmitted: (_) {},
                          onClear: () {},
                          onOpenFilters: () {},
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: AnimeListCard.anime(
                            anime: anime,
                            onTap: () {},
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
}
