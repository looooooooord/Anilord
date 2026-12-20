import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/features/auth/presentation/widgets/birth_date_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const Locale _ar = Locale('ar');
const Locale _en = Locale('en');

DateTime? _confirmed;

Future<void> _pumpPicker(
  WidgetTester tester, {
  DateTime? current,
  DateTime? now,
  Locale locale = _ar,
  bool rtl = true,
}) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  _confirmed = null;
  final AppLocalizations l10n = lookupAppLocalizations(locale);
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Directionality(
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          body: SingleChildScrollView(
            child: BirthDatePickerSheet(
              title: l10n.birthDateChoose,
              action: l10n.confirmAction,
              current: current,
              now: now,
              onConfirm: (DateTime date) => _confirmed = date,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

FilledButton _confirm(WidgetTester tester) => tester.widget<FilledButton>(
  find.byKey(const ValueKey<String>('birth-date-confirm')),
);

String _preview(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const ValueKey<String>('birth-date-preview')))
    .data!;

void main() {
  final AppLocalizations ar = lookupAppLocalizations(_ar);
  final AppLocalizations en = lookupAppLocalizations(_en);

  test('the months are named in both languages, January first', () {
    expect(monthNames(ar).first, 'يناير');
    expect(monthNames(ar)[2], 'مارس');
    expect(monthNames(ar).last, 'ديسمبر');
    expect(monthNames(en).first, 'January');
    expect(monthNames(en)[11], 'December');
    expect(monthNames(ar).length, 12);
  });

  test('a birth date is written day, month name, year', () {
    expect(formatBirthDate(ar, DateTime(2008, 3, 15)), '15 مارس 2008');
    expect(formatBirthDate(en, DateTime(2008, 3, 15)), '15 March 2008');
  });

  testWidgets('the sheet opens on a sensible default and shows it', (
    WidgetTester tester,
  ) async {
    await _pumpPicker(tester, now: DateTime(2026, 3, 15));

    // 18 years before the injected clock.
    expect(_preview(tester), contains('15 مارس 2008'));
    expect(_preview(tester), contains('18'));
    expect(_confirm(tester).onPressed, isNotNull);
  });

  testWidgets('moving a wheel updates the preview and the confirmed value', (
    WidgetTester tester,
  ) async {
    await _pumpPicker(
      tester,
      now: DateTime(2026, 3, 15),
      current: DateTime(2008, 3, 15),
    );
    expect(_preview(tester), contains('15 مارس 2008'));
    expect(_confirmed, isNull);

    // The month wheel is the second one; one row up is April.
    await tester.drag(
      find.byType(ListWheelScrollView).at(1),
      const Offset(0, -46),
    );
    await tester.pumpAndSettle();
    expect(_preview(tester), contains('أبريل'));
    expect(_preview(tester), contains('17'));

    await tester.tap(find.byKey(const ValueKey<String>('birth-date-confirm')));
    await tester.pumpAndSettle();
    expect(_confirmed, DateTime(2008, 4, 15));
  });

  testWidgets('a leap day survives and clamps in a common year', (
    WidgetTester tester,
  ) async {
    await _pumpPicker(
      tester,
      now: DateTime(2026, 3, 15),
      current: DateTime(2008, 2, 29),
    );
    expect(_preview(tester), contains('29 فبراير 2008'));

    // The year wheel is the third one; one row up is 2009, a common year.
    await tester.drag(
      find.byType(ListWheelScrollView).at(2),
      const Offset(0, -46),
    );
    await tester.pumpAndSettle();
    expect(_preview(tester), contains('28 فبراير 2009'));
  });

  testWidgets('someone younger than 13 cannot confirm', (
    WidgetTester tester,
  ) async {
    await _pumpPicker(
      tester,
      now: DateTime(2026, 3, 15),
      current: DateTime(2013, 12, 31),
    );
    expect(_preview(tester), ar.birthDateTooYoung);
    expect(_confirm(tester).onPressed, isNull);
  });

  testWidgets('the wheels read right to left', (WidgetTester tester) async {
    await _pumpPicker(
      tester,
      now: DateTime(2026, 3, 15),
      current: DateTime(2008, 3, 15),
    );
    expect(
      Directionality.of(tester.element(find.byType(BirthDatePickerSheet))),
      TextDirection.rtl,
    );
    expect(find.text('مارس'), findsWidgets);
  });

  testWidgets('English shows English month names', (WidgetTester tester) async {
    await _pumpPicker(
      tester,
      now: DateTime(2026, 3, 15),
      current: DateTime(2008, 3, 15),
      locale: _en,
      rtl: false,
    );
    expect(_preview(tester), contains('15 March 2008'));
    expect(find.text('March'), findsWidgets);
  });
}
