import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/theme/app_palette.dart';
import 'package:anilord/core/widgets/large_title_header.dart';
import 'package:anilord/features/explore/presentation/widgets/empty_search_result.dart';

Widget _app(Widget child, {ThemeData? theme}) => MaterialApp(
  theme: theme,
  locale: const Locale('ar'),
  localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  testWidgets('the large title collapses into the compact bar on scroll', (
    WidgetTester tester,
  ) async {
    final ScrollController controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        CustomScrollView(
          controller: controller,
          slivers: <Widget>[
            const LargeTitleHeader(title: 'مكتبتي'),
            SliverToBoxAdapter(
              child: Container(height: 2000, color: Colors.transparent),
            ),
          ],
        ),
      ),
    );
    Text title() => tester.widget<Text>(find.text('مكتبتي'));
    expect(title().style?.fontSize, 28);
    expect(find.byType(BackdropFilter), findsNothing);

    controller.jumpTo(200);
    await tester.pump();
    expect(title().style?.fontSize, 20);
    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('the large title takes the new palette on a theme switch', (
    WidgetTester tester,
  ) async {
    final ThemeData light = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.red),
    );
    final ThemeData dark = ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.red,
        brightness: Brightness.dark,
      ),
    );
    Widget page(ThemeData theme) => _app(
      CustomScrollView(
        slivers: <Widget>[
          const LargeTitleHeader(title: 'مكتبتي'),
          SliverToBoxAdapter(
            child: SizedBox(height: 1200, child: ColoredBox(color: theme.canvasColor)),
          ),
        ],
      ),
      theme: theme,
    );
    Color barColor() => tester
        .widget<ColoredBox>(
          find
              .descendant(
                of: find.byType(LargeTitleHeader),
                matching: find.byType(ColoredBox),
              )
              .first,
        )
        .color;

    await tester.pumpWidget(page(light));
    expect(barColor(), AppPalette.light.background);

    await tester.pumpWidget(page(dark));
    await tester.pump(const Duration(milliseconds: 400));
    expect(barColor(), AppPalette.dark.background);
  });

  testWidgets('the empty search offers titles that run the search', (
    WidgetTester tester,
  ) async {
    String? ran;
    final PagedResult<AnimeSummary> page = PagedResult<AnimeSummary>(
      items: const <AnimeSummary>[
        AnimeSummary(
          ref: AnimeRef(sourceId: 's', key: 'a'),
          title: 'ون بيس',
          coverUrl: '',
        ),
        AnimeSummary(
          ref: AnimeRef(sourceId: 's', key: 'b'),
          title: 'ناروتو',
          coverUrl: '',
        ),
      ],
      hasNextPage: false,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contentGateProvider.overrideWithValue(ContentGate.open),
          featuredBatchesProvider.overrideWith(
            (Ref ref) => Stream<PagedResult<AnimeSummary>>.value(page),
          ),
        ],
        child: _app(EmptySearchResult(onQuery: (String value) => ran = value)),
      ),
    );
    await tester.pump();

    expect(find.byType(ActionChip), findsNWidgets(2));
    await tester.tap(find.text('ون بيس'));
    expect(ran, 'ون بيس');
  });
}
