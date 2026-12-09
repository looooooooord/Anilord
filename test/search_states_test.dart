import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/explore/presentation/widgets/empty_search_result.dart';
import 'package:anilord/features/explore/presentation/widgets/explore_search_field.dart';
import 'package:anilord/features/explore/presentation/widgets/filters_sheet.dart';
import 'package:anilord/features/explore/presentation/widgets/search_states.dart';

AnimeSummary _anime(
  String title, {
  int? year,
  AnimeType type = AnimeType.tv,
  String? key,
}) => AnimeSummary(
  ref: AnimeRef(sourceId: 's', key: key ?? title),
  title: title,
  coverUrl: 'https://example.com/c.jpg',
  year: year,
  type: type,
);

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('ar'),
  localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: child,
);

void main() {
  late SharedPreferences preferences;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    preferences = await SharedPreferences.getInstance();
  });

  testWidgets('the focused field shows cancel instead of filters', (
    WidgetTester tester,
  ) async {
    final TextEditingController controller = TextEditingController();
    final FocusNode focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    var cancelled = 0;

    await tester.pumpWidget(
      _app(
        Scaffold(
          body: ExploreSearchField(
            controller: controller,
            focusNode: focus,
            hint: 'ابحث',
            clearTooltip: 'مسح',
            filtersTooltip: 'الفلاتر',
            activeFilters: 2,
            onChanged: (String _) {},
            onSubmitted: (String _) {},
            onClear: () {},
            onOpenFilters: () {},
            cancelLabel: 'إلغاء',
            onCancel: () => cancelled++,
            expanded: true,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('إلغاء'), findsOneWidget);
    expect(find.byIcon(PhosphorIconsStub.filters), findsNothing);
    await tester.tap(find.text('إلغاء'));
    expect(cancelled, 1);
  });

  testWidgets('the progress line takes space only while searching', (
    WidgetTester tester,
  ) async {
    final TextEditingController controller = TextEditingController();
    final FocusNode focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);

    Widget field(bool searching) => _app(
      Scaffold(
        body: ExploreSearchField(
          controller: controller,
          focusNode: focus,
          hint: 'ابحث',
          clearTooltip: 'مسح',
          filtersTooltip: 'الفلاتر',
          activeFilters: 0,
          onChanged: (String _) {},
          onSubmitted: (String _) {},
          onClear: () {},
          onOpenFilters: () {},
          searching: searching,
        ),
      ),
    );

    final Finder line = find.byKey(const ValueKey<String>('searchProgress'));

    await tester.pumpWidget(field(true));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.getSize(line).height, 4);

    await tester.pumpWidget(field(false));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.getSize(line).height, 2);
  });

  testWidgets('the empty result offers the filters as one chip', (
    WidgetTester tester,
  ) async {
    var cleared = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contentGateProvider.overrideWithValue(ContentGate.open),
        ],
        child: _app(
          Scaffold(
            body: EmptySearchResult(
              onQuery: (String _) {},
              onClearFilters: () => cleared++,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('مسح الفلاتر'), findsOneWidget);
    await tester.tap(find.text('مسح الفلاتر'));
    expect(cleared, 1);
  });

  testWidgets('a popular cover carries its rank and opens on tap', (
    WidgetTester tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
        child: _app(
        Scaffold(
          body: SizedBox(
            width: 130,
            height: 200,
            child: PopularSeriesCard(
              anime: _anime('ون بيس'),
              rank: 1,
              onTap: () => opened++,
            ),
          ),
        ),
      ),
      ),
    );
    await tester.pump();

    expect(find.text('1'), findsOneWidget);
    expect(find.text('ون بيس'), findsOneWidget);
    await tester.tap(find.byType(PopularSeriesCard));
    expect(opened, 1);
  });

  testWidgets('a group title carries its count', (WidgetTester tester) async {
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: ResultsGroupHeader(label: 'المواسم', count: 4),
        ),
      ),
    );
    expect(find.text('المواسم'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
  });

  testWidgets('the top result shows the play action and its facts', (
    WidgetTester tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
        child: _app(
        Scaffold(
          body: Builder(
            builder: (BuildContext context) => TopResultCard(
              anime: _anime('هجوم العمالقة', year: 2013, type: AnimeType.tv),
              l10n: AppLocalizations.of(context),
              onTap: () => opened++,
            ),
          ),
        ),
      ),
      ),
    );
    await tester.pump();

    expect(find.text('شاهد الآن'), findsOneWidget);
    expect(find.text('2013 • مسلسل'), findsOneWidget);
    await tester.tap(find.text('شاهد الآن'));
    expect(opened, 1);
  });

  testWidgets('the offline strip retries from its own line', (
    WidgetTester tester,
  ) async {
    var retried = 0;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: OfflineStrip(
            message: 'لا يوجد اتصال. تُعرض النتائج المحفوظة.',
            onRetry: () => retried++,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('لا يوجد اتصال. تُعرض النتائج المحفوظة.'), findsOneWidget);
    await tester.tap(find.text('إعادة المحاولة'));
    expect(retried, 1);
  });

  testWidgets('the filters sheet keeps its two actions on screen', (
    WidgetTester tester,
  ) async {
    AnimeFilters? chosen;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contentGateProvider.overrideWithValue(ContentGate.open),
        ],
        child: _app(
          Scaffold(
            body: Builder(
              builder: (BuildContext context) => Center(
                child: FilledButton(
                  onPressed: () async {
                    chosen = await showFiltersSheet(
                      context,
                      filters: const AnimeFilters(),
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('تطبيق'), findsOneWidget);
    expect(find.text('إعادة تعيين'), findsOneWidget);
    await tester.tap(find.text('إعادة تعيين'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تطبيق'));
    await tester.pumpAndSettle();

    expect(chosen, isNotNull);
    expect(chosen!.isActive, isFalse);
  });
}

/// The filter icon, kept out of the field while it shows cancel.
abstract final class PhosphorIconsStub {
  static const IconData filters = IconData(0xf000);
}
