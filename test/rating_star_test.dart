import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/widgets/rating_star.dart';

Widget _host(Widget child, {AppNumbers numbers = const AppNumbers(languageCode: 'en')}) {
  return ProviderScope(
    overrides: [appNumbersProvider.overrideWithValue(numbers)],
    child: MaterialApp(home: Scaffold(body: Center(child: child))),
  );
}

void main() {
  testWidgets('the filled star is clipped to the rating fraction', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_host(const RatingStar(rating: 7.5)));

    final Align clip = tester.widget<Align>(
      find.descendant(
        of: find.byType(RatingStar),
        matching: find.byType(Align),
      ),
    );
    expect(clip.widthFactor, closeTo(0.75, 0.0001));
    expect(find.byIcon(PhosphorIconsFill.star), findsOneWidget);
    expect(find.byIcon(PhosphorIconsRegular.star), findsOneWidget);
    expect(find.text('7.5'), findsOneWidget);
  });

  testWidgets('ratings are normalized to a 0–10 scale', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_host(const RatingStar(rating: 12)));
    final Align clip = tester.widget<Align>(
      find.descendant(
        of: find.byType(RatingStar),
        matching: find.byType(Align),
      ),
    );
    expect(clip.widthFactor, 1);
  });

  testWidgets('a missing rating renders nothing', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_host(const RatingStar(rating: null)));
    expect(find.byIcon(PhosphorIconsRegular.star), findsNothing);
  });

  testWidgets('compact counts respect the digits option', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_host(const AppCountText(value: 1200)));
    expect(find.text('1.2K'), findsOneWidget);

    await tester.pumpWidget(
      _host(
        const AppCountText(value: 3400000),
        numbers: const AppNumbers(languageCode: 'ar'),
      ),
    );
    expect(find.textContaining('مليون'), findsOneWidget);

    await tester.pumpWidget(
      _host(
        const AppCountText(value: 1200),
        numbers: const AppNumbers(
          languageCode: 'ar',
          digits: AppDigits.arabicIndic,
        ),
      ),
    );
    expect(find.textContaining('ألف'), findsOneWidget);
  });
}
