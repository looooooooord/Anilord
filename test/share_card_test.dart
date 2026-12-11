import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/utils/preferences.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/features/details/presentation/widgets/share_sheet.dart';

AnimeSummary _summary({
  required String title,
  AnimeType type = AnimeType.tv,
}) {
  return AnimeSummary(
    ref: const AnimeRef(sourceId: 'test', key: 'work'),
    title: title,
    coverUrl: '',
    genres: const <String>['أكشن', 'مغامرة', 'خيال', 'دراما', 'شونين'],
    rating: 8.6,
    type: type,
    year: 2024,
    totalEpisodes: 24,
  );
}

Widget _app(Widget card) {
  return ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(_prefs)],
    child: MaterialApp(
      theme: AppTheme.dark,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ar'),
      home: Scaffold(
        body: SingleChildScrollView(
          child: UnconstrainedBox(
            alignment: Alignment.topLeft,
            constrainedAxis: Axis.vertical,
            child: card,
          ),
        ),
      ),
    ),
  );
}

late SharedPreferences _prefs;

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _prefs = await SharedPreferences.getInstance();
  });

  for (final String title in <String>[
    'ون بيس',
    'قاتل الشياطين: تدريب الأعمدة — قوس القرية المخفية والتحدي الأخير',
    'That Time I Got Reincarnated as a Slime Season 3 Part 2',
  ]) {
    testWidgets('the share card holds a title of ${title.length} characters', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1300, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _app(ShareCard(summary: _summary(title: title))),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      // The title is drawn whole or ellipsized, never cut by an overflow.
      expect(
        find.byWidgetPredicate(
          (Widget widget) =>
              widget is Text &&
              (widget.data ?? '').contains(title.substring(0, 6)),
        ),
        findsWidgets,
      );
      // The card is exactly 1080 wide and as tall as its content.
      expect(tester.getSize(find.byType(ShareCard)).width, 1080);
      expect(find.text('شاهده الآن على Anilord'), findsOneWidget);
    });
  }

  testWidgets('a movie shows «فيلم» and the story stays at four lines', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1300, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final AnimeDetails details = AnimeDetails(
      summary: _summary(title: 'فيلم الأنمي', type: AnimeType.movie),
      synopsis: List<String>.filled(20, 'قصة طويلة جدًا عن العمل.').join(' '),
      totalEpisodes: 1,
    );
    await tester.pumpWidget(
      _app(
        ShareCard(summary: details.summary, details: details),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    final AppLocalizations l10n = AppLocalizations.of(
      tester.element(find.byType(ShareCard)),
    );
    expect(find.text(l10n.typeMovie), findsOneWidget);
    final Text story = tester.widget<Text>(
      find.textContaining('قصة طويلة جدًا', findRichText: false).first,
    );
    expect(story.maxLines, 4);
    expect(story.overflow, TextOverflow.ellipsis);
  });
}
