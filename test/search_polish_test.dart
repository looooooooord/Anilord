import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/search/highlight.dart';
import 'package:anilord/features/explore/presentation/widgets/explore_search_field.dart';

void main() {
  test('normalization folds diacritics and the Arabic letter variants', () {
    expect(normalizeForSearch('أحمد').text, normalizeForSearch('احمد').text);
    expect(normalizeForSearch('إسراء').text, normalizeForSearch('اسراء').text);
    expect(normalizeForSearch('آلة').text, normalizeForSearch('الة').text);
    expect(normalizeForSearch('مدرسة').text, normalizeForSearch('مدرسه').text);
    expect(normalizeForSearch('مستشفى').text, normalizeForSearch('مستشفي').text);
    expect(normalizeForSearch('مُحَمَّد').text, normalizeForSearch('محمد').text);
    expect(normalizeForSearch('STEINS;GATE').text, 'steins;gate');
    expect(normalizeForSearch('ون بيس ١٠٠٠').text, 'ون بيس 1000');
  });

  test('indices map a folded match back to the original string', () {
    final NormalizedSearchText folded = normalizeForSearch('مُحَمَّد علي');
    final int at = folded.text.indexOf(normalizeForSearch('محمد').text);
    expect(at, 0);
    expect(folded.origin[at], 0);

    // "علي" starts after the diacritics, at the original index 8.
    final int ali = folded.text.indexOf(normalizeForSearch('علي').text);
    expect(folded.origin[ali], 'مُحَمَّد '.length);
  });

  test('the highlighted span carries the original text', () {
    const String title = 'مُحَمَّد علي وون بيس 1000';
    final List<TextSpan> spans = highlightMatches(
      text: title,
      query: 'محمد',
      highlightStyle: const TextStyle(fontWeight: FontWeight.w800),
    );
    expect(
      spans.map((TextSpan span) => span.text).join(),
      title,
    );
    expect(spans.first.style?.fontWeight, FontWeight.w800);
    expect(spans.first.text, 'مُحَمَّد');
  });

  test('Latin matches ignore case and mixed titles keep their text', () {
    const String title = 'Steins;Gate 0';
    final List<TextSpan> spans = highlightMatches(
      text: title,
      query: 'gate',
      highlightStyle: const TextStyle(fontWeight: FontWeight.w800),
    );
    expect(spans.map((TextSpan span) => span.text).join(), title);
    expect(spans.where((TextSpan s) => s.style != null).length, 1);
    expect(spans[1].text, 'Gate');
  });

  testWidgets('the search hint cycles titles while idle and pauses focused', (
    WidgetTester tester,
  ) async {
    final TextEditingController controller = TextEditingController();
    final FocusNode focus = FocusNode();
    addTearDown(() {
      controller.dispose();
      focus.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExploreSearchField(
            controller: controller,
            focusNode: focus,
            hint: 'ابحث عن أنمي',
            clearTooltip: 'مسح',
            filtersTooltip: 'تصفية',
            activeFilters: 0,
            hints: const <String>['ون بيس', 'ناروتو'],
            onChanged: (_) {},
            onSubmitted: (_) {},
            onClear: () {},
            onOpenFilters: () {},
          ),
        ),
      ),
    );
    expect(find.text('ون بيس'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('ناروتو'), findsOneWidget);

    focus.requestFocus();
    await tester.pump();
    final String before = controller.text;
    await tester.pump(const Duration(seconds: 8));
    expect(controller.text, before);
  });
}
