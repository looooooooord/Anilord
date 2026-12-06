import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/widgets/large_title_header.dart';
import 'package:anilord/features/explore/presentation/widgets/empty_search_result.dart';

Widget _app(Widget child) => MaterialApp(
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
