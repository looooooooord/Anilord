import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/widgets/app_title_text.dart';

void main() {
  group('direction', () {
    test('Latin titles read left to right', () {
      for (final String title in <String>[
        'Re:Zero',
        'Attack on Titan 2',
        'Fate/Zero',
        'Steins;Gate',
        'Dr. Stone: Ryuusui',
      ]) {
        expect(
          AppTitleText.directionOf(title),
          TextDirection.ltr,
          reason: title,
        );
        expect(AppTitleText.needsIsolation(title), isFalse, reason: title);
      }
    });

    test('Arabic titles read right to left', () {
      expect(AppTitleText.directionOf('ون بيس'), TextDirection.rtl);
      expect(AppTitleText.directionOf('ون بيس 1000'), TextDirection.rtl);
      expect(AppTitleText.directionOf('قاتل الشياطين'), TextDirection.rtl);
    });

    test('a mixed title stays RTL while it carries Arabic', () {
      expect(
        AppTitleText.directionOf('ون بيس One Piece'),
        TextDirection.rtl,
      );
      expect(
        AppTitleText.directionOf('One Piece ون بيس'),
        TextDirection.rtl,
      );
      expect(
        AppTitleText.directionOf('Attack on Titan الموسم الرابع'),
        TextDirection.ltr,
      );
    });
  });

  group('isolation', () {
    test('is applied only where bidi can reorder', () {
      expect(AppTitleText.isolate('Re:Zero'), 'Re:Zero');
      expect(AppTitleText.isolate('ون بيس'), 'ون بيس');
      for (final String title in <String>[
        'ون بيس 1000',
        'ون بيس One Piece',
        'Fate/Zero ون بيس',
        'Dr. Stone: Ryuusui 2',
      ]) {
        expect(
          AppTitleText.isolate(title).startsWith('\u2068'),
          title == 'Dr. Stone: Ryuusui 2' ? isFalse : isTrue,
          reason: title,
        );
      }
      expect(AppTitleText.isolate('ون بيس 1000'), '\u2068ون بيس 1000\u2069');
    });

    testWidgets('the widget aligns to its dominant start and keeps the text',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Column(
              children: <Widget>[
                AppTitleText('ون بيس 1000'),
                AppTitleText('Re:Zero'),
              ],
            ),
          ),
        ),
      );
      final Text rtl = tester.widget<Text>(
        find.byWidgetPredicate(
          (Widget widget) =>
              widget is Text && widget.data!.contains('ون بيس 1000'),
        ),
      );
      final Text ltr = tester.widget<Text>(
        find.byWidgetPredicate(
          (Widget widget) => widget is Text && widget.data == 'Re:Zero',
        ),
      );
      expect(rtl.textDirection, TextDirection.rtl);
      expect(rtl.textAlign, TextAlign.start);
      expect(ltr.textDirection, TextDirection.ltr);
      expect(ltr.textAlign, TextAlign.start);
    });
  });
}
