import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/voice/voice_search_providers.dart';
import 'package:anilord/core/voice/voice_search_service.dart';
import 'package:anilord/core/voice/voice_search_sheet.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'voice_fakes.dart';

class _Harness extends StatelessWidget {
  const _Harness({required this.result});

  final ValueNotifier<String?> result;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () async {
            result.value = await showVoiceSearchSheet(context);
          },
          child: const Text('open'),
        ),
      ),
    );
  }
}

Widget _app({
  required FakeVoiceEngine engine,
  required List<VoiceLocale> locales,
  required ValueNotifier<String?> result,
  required SharedPreferences prefs,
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
      home: _Harness(result: result),
    ),
  );
}

/// Pumps a few short frames: the sheet's pulse repeats forever, so
/// pumpAndSettle would never return.
Future<void> _pump(WidgetTester tester, [int frames = 24]) async {
  for (int i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> _open(WidgetTester tester, FakeVoiceEngine engine) async {
  await tester.tap(find.text('open'));
  await _pump(tester);
  expect(engine.listenCalls, 1);
}

void main() {
  late SharedPreferences prefs;
  late ValueNotifier<String?> result;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    result = ValueNotifier<String?>(null);
  });

  tearDown(() {
    result.dispose();
  });

  testWidgets('the sheet walks initialising, listening and the final text', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final FakeVoiceEngine engine = FakeVoiceEngine();
    await tester.pumpWidget(
      _app(
        engine: engine,
        locales: engine.localesValue,
        result: result,
        prefs: prefs,
      ),
    );
    await _open(tester, engine);

    expect(find.text('تحدّث الآن'), findsOneWidget);

    engine.emitResult('ناروتو', isFinal: false);
    await tester.pump();
    expect(find.text('ناروتو'), findsOneWidget);

    engine.emitResult('ناروتو شيبودن', isFinal: true);
    await _pump(tester);

    expect(find.text('تحدّث الآن'), findsNothing);
    // Arabic goes through the shared normalisation used by search.
    expect(result.value, 'ناروتو شيبودن');
    expect(engine.stopCalls, greaterThan(0));
  });

  testWidgets('the sheet is a floating popup over the page below', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final FakeVoiceEngine engine = FakeVoiceEngine();
    await tester.pumpWidget(
      _app(
        engine: engine,
        locales: engine.localesValue,
        result: result,
        prefs: prefs,
      ),
    );
    await _open(tester, engine);

    final Element marker = tester.element(find.text('تحدّث الآن'));
    final ModalRoute<dynamic> route = ModalRoute.of(marker)!;
    expect(route.opaque, isFalse);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('a sound level repaints only the pulse, not the sheet', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final FakeVoiceEngine engine = FakeVoiceEngine();
    await tester.pumpWidget(
      _app(
        engine: engine,
        locales: engine.localesValue,
        result: result,
        prefs: prefs,
      ),
    );
    await _open(tester, engine);

    final Element status = tester.element(find.text('تحدّث الآن'));
    for (int i = 0; i < 12; i++) {
      engine.emitLevel(i * 0.5);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('تحدّث الآن'), findsOneWidget);
    expect(identical(tester.element(find.text('تحدّث الآن')), status), isTrue);
  });

  testWidgets('no speech, no connection and unavailable show their message', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final FakeVoiceEngine engine = FakeVoiceEngine();
    await tester.pumpWidget(
      _app(
        engine: engine,
        locales: engine.localesValue,
        result: result,
        prefs: prefs,
      ),
    );
    await _open(tester, engine);

    engine.emitError(const VoiceError(VoiceErrorKind.noConnection));
    await tester.pump();
    expect(
      find.text('يلزم اتصال بالإنترنت لخدمة التعرّف على الصوت.'),
      findsOneWidget,
    );
    expect(find.text('إعادة المحاولة'), findsOneWidget);

    await tester.ensureVisible(find.text('إعادة المحاولة'));
    await tester.pump();
    await tester.tap(find.text('إعادة المحاولة'));
    await _pump(tester);
    engine.emitError(const VoiceError(VoiceErrorKind.noSpeech));
    await tester.pump();
    expect(find.text('لم أسمع شيئاً، حاول مرة أخرى.'), findsOneWidget);
  });

  testWidgets('a device without installed locales explains it', (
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
        result: result,
        prefs: prefs,
      ),
    );
    await tester.tap(find.text('open'));
    await _pump(tester);

    expect(
      find.text('لا توجد لغة تعرّف صوتي مثبتة على هذا الجهاز.'),
      findsOneWidget,
    );
    expect(engine.listenCalls, 0);
  });

  testWidgets('the permission is asked after a rationale, and a permanent '
      'refusal offers the settings action', (WidgetTester tester) async {
    AppSheets.debugResetQueue();
    final FakeVoiceEngine engine = FakeVoiceEngine(
      permission: false,
      initializeResult: false,
    );
    await tester.pumpWidget(
      _app(
        engine: engine,
        locales: engine.localesValue,
        result: result,
        prefs: prefs,
      ),
    );
    await tester.tap(find.text('open'));
    await _pump(tester);

    // A short rationale comes first, before any system prompt.
    expect(
      find.text(
        'يحتاج البحث الصوتي إلى الميكروفون لتحويل كلامك إلى نص. لا يُسجَّل شيء بعد انتهاء البحث.',
      ),
      findsOneWidget,
    );
    expect(engine.initializeCalls, 0);

    await tester.ensureVisible(find.text('متابعة'));
    await tester.pump();
    await tester.tap(find.text('متابعة'));
    await _pump(tester);
    expect(engine.initializeCalls, 1);
    expect(
      find.text('لم يتم منح إذن الميكروفون. افتح الإعدادات لتمكينه.'),
      findsOneWidget,
    );

    // The second refusal is permanent: the sheet points at the settings.
    await tester.ensureVisible(find.text('إعادة المحاولة'));
    await tester.pump();
    await tester.tap(find.text('إعادة المحاولة'));
    await _pump(tester);
    expect(find.text('فتح الإعدادات'), findsOneWidget);
  });

  testWidgets('choosing a language persists it and restarts the recogniser', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final FakeVoiceEngine engine = FakeVoiceEngine();
    await tester.pumpWidget(
      _app(
        engine: engine,
        locales: engine.localesValue,
        result: result,
        prefs: prefs,
      ),
    );
    await _open(tester, engine);
    expect(engine.lastLocaleId, 'ar_SA');

    await tester.ensureVisible(find.text('日本語 (日本)'));
    await tester.pump();
    await tester.tap(find.text('日本語 (日本)'));
    await _pump(tester);

    expect(prefs.getString('voice.locale'), 'ja_JP');
    expect(engine.cancelCalls, greaterThan(0));
    expect(engine.listenCalls, 2);
    expect(engine.lastLocaleId, 'ja_JP');
  });

  testWidgets('back and background both stop the recogniser', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final FakeVoiceEngine engine = FakeVoiceEngine();
    await tester.pumpWidget(
      _app(
        engine: engine,
        locales: engine.localesValue,
        result: result,
        prefs: prefs,
      ),
    );
    await _open(tester, engine);
    final int before = engine.cancelCalls;

    Navigator.of(tester.element(find.text('تحدّث الآن'))).pop();
    await _pump(tester);
    expect(engine.cancelCalls, greaterThan(before));
    expect(result.value, isNull);
    expect(find.text('تحدّث الآن'), findsNothing);

    await tester.tap(find.text('open'));
    await _pump(tester);
    final int afterReopen = engine.cancelCalls;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    // No frames are scheduled while the app is away; the sheet is already
    // popped and is gone as soon as it comes back.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _pump(tester);
    expect(engine.cancelCalls, greaterThan(afterReopen));
    expect(result.value, isNull);
    expect(find.text('تحدّث الآن'), findsNothing);
  });

  testWidgets('the finished text never opens the keyboard', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final FakeVoiceEngine engine = FakeVoiceEngine();
    await tester.pumpWidget(
      _app(
        engine: engine,
        locales: engine.localesValue,
        result: result,
        prefs: prefs,
      ),
    );
    await _open(tester, engine);
    engine.emitResult('بوكيمون', isFinal: true);
    await _pump(tester, 20);

    expect(result.value, 'بوكيمون');
    // Nothing is focused and no text input is attached: the field stays
    // unfocused and the keyboard closed.
    expect(find.byType(EditableText), findsNothing);
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<EditableText>(),
      isNull,
    );
  });
}
