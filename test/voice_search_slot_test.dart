import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/voice/voice_search_providers.dart';
import 'package:anilord/core/voice/voice_search_service.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/voice_search_button.dart';
import 'package:anilord/features/explore/presentation/widgets/explore_search_field.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'voice_fakes.dart';

Widget _app({
  required FakeVoiceEngine engine,
  required List<VoiceLocale> locales,
  required TextEditingController controller,
  required FocusNode focus,
  required SharedPreferences prefs,
  ValueChanged<String>? onSubmitted,
}) {
  return ProviderScope(
    overrides: [
      voiceEngineProvider.overrideWithValue(engine),
      voiceLocalesProvider.overrideWith((Ref ref) async => locales),
      sharedPreferencesProvider.overrideWithValue(prefs),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 360,
            child: ExploreSearchField(
              controller: controller,
              focusNode: focus,
              hint: 'ابحث',
              clearTooltip: 'مسح',
              filtersTooltip: 'فلاتر',
              activeFilters: 0,
              onChanged: (_) {},
              onSubmitted: onSubmitted ?? (_) {},
              onClear: controller.clear,
              onOpenFilters: () {},
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  late TextEditingController controller;
  late FocusNode focus;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    controller = TextEditingController();
    focus = FocusNode();
  });

  tearDown(() {
    controller.dispose();
    focus.dispose();
  });

  testWidgets('the slot shows the microphone while the field is empty', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final FakeVoiceEngine engine = FakeVoiceEngine();
    await tester.pumpWidget(
      _app(
        engine: engine,
        locales: engine.localesValue,
        controller: controller,
        focus: focus,
        prefs: prefs,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('microphone')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('clear')), findsNothing);
    // Exactly one microphone in the field: no second copy anywhere.
    expect(find.byIcon(Icons.mic), findsNothing);
  });

  testWidgets('typing swaps the microphone for the clear action', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final FakeVoiceEngine engine = FakeVoiceEngine();
    await tester.pumpWidget(
      _app(
        engine: engine,
        locales: engine.localesValue,
        controller: controller,
        focus: focus,
        prefs: prefs,
      ),
    );
    await tester.pumpAndSettle();

    controller.text = 'ناروتو';
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('clear')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('microphone')), findsNothing);

    controller.clear();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('microphone')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('clear')), findsNothing);
  });

  testWidgets('the slot never changes size, so the text never shifts', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final FakeVoiceEngine engine = FakeVoiceEngine();
    await tester.pumpWidget(
      _app(
        engine: engine,
        locales: engine.localesValue,
        controller: controller,
        focus: focus,
        prefs: prefs,
      ),
    );
    await tester.pumpAndSettle();

    Size slot() =>
        tester.getSize(find.byKey(const ValueKey<String>('voice-slot')));
    double innerWidth() => tester.getSize(find.byType(EditableText)).width;

    final Size emptySlot = slot();
    final double emptyInner = innerWidth();
    expect(emptySlot.width, 48);
    expect(emptySlot.height, 48);

    controller.text = 'ناروتو';
    await tester.pumpAndSettle();
    expect(slot(), emptySlot);
    expect(innerWidth(), emptyInner);

    controller.clear();
    await tester.pumpAndSettle();
    expect(slot(), emptySlot);
    expect(innerWidth(), emptyInner);
  });

  testWidgets('no speech service means no microphone at all', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final FakeVoiceEngine engine = FakeVoiceEngine(
      localesValue: const <VoiceLocale>[],
    );
    await tester.pumpWidget(
      _app(
        engine: engine,
        locales: const <VoiceLocale>[],
        controller: controller,
        focus: focus,
        prefs: prefs,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('microphone')), findsNothing);
    // The slot keeps its size even when it is empty.
    expect(
      tester.getSize(find.byKey(const ValueKey<String>('voice-slot'))).width,
      48,
    );
  });

  testWidgets('the slot shows the listening indicator while recording', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final FakeVoiceEngine engine = FakeVoiceEngine();
    await tester.pumpWidget(
      _app(
        engine: engine,
        locales: engine.localesValue,
        controller: controller,
        focus: focus,
        prefs: prefs,
        onSubmitted: (String value) => controller.text = value,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('microphone')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byKey(const ValueKey<String>('listening')), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey<String>('voice-slot'))).width,
      48,
    );

    // Cancelling closes the sheet and the microphone comes back.
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(engine.cancelCalls, greaterThan(0));
    expect(find.byKey(const ValueKey<String>('microphone')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('listening')), findsNothing);
  });

  testWidgets('a double tap on the microphone opens one sheet', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final FakeVoiceEngine engine = FakeVoiceEngine();
    await tester.pumpWidget(
      _app(
        engine: engine,
        locales: engine.localesValue,
        controller: controller,
        focus: focus,
        prefs: prefs,
      ),
    );
    await tester.pumpAndSettle();

    final Finder mic = find.byKey(const ValueKey<String>('microphone'));
    await tester.tap(mic);
    await tester.tap(mic, warnIfMissed: false);
    for (int i = 0; i < 24; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    expect(find.text('جارٍ التهيئة…').evaluate().length, lessThanOrEqualTo(1));
    expect(find.byType(VoiceSearchSlot), findsOneWidget);
    expect(find.text('تحدّث الآن'), findsOneWidget);
    // One listening session, not two.
    expect(engine.listenCalls, 1);
  });
}
