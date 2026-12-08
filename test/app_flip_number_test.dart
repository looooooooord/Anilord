import 'package:animated_flip_counter/animated_flip_counter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/widgets/app_flip_number.dart';

Widget _app(AppNumbers numbers, Widget child) => ProviderScope(
  overrides: [appNumbersProvider.overrideWithValue(numbers)],
  child: MaterialApp(
    locale: const Locale('ar'),
    home: Scaffold(
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: child,
      ),
    ),
  ),
);

void main() {
  testWidgets('western digits flip through the animated counter', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const AppNumbers(languageCode: 'en'),
        const AppFlipNumber(value: 12),
      ),
    );
    await tester.pumpAndSettle();
    // The counter draws one flipping glyph per digit, not one Text.
    expect(find.byType(AnimatedFlipCounter), findsOneWidget);
  });

  testWidgets('Arabic-Indic digits keep a correct static value', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const AppNumbers(languageCode: 'ar', digits: AppDigits.arabicIndic),
        const AppFlipNumber(value: 12),
      ),
    );
    await tester.pumpAndSettle();
    // The flip widget only draws Latin glyphs, so the Arabic option reads as
    // text instead of a wrong number.
    expect(find.text('١٢'), findsOneWidget);
  });

  testWidgets('a percentage carries its suffix', (WidgetTester tester) async {
    await tester.pumpWidget(
      _app(
        const AppNumbers(languageCode: 'en'),
        const AppFlipNumber(value: 42, suffix: '%'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AnimatedFlipCounter), findsOneWidget);
    expect(find.text('%'), findsOneWidget);
  });
}
