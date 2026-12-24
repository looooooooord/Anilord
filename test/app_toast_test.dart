import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/navigation/dock_presence.dart';
import 'package:anilord/core/navigation/focus_policy.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app({
  ThemeData? theme,
  Locale locale = const Locale('ar'),
  double safeBottom = 0,
  double safeTop = 0,
  double keyboard = 0,
  double textScale = 1,
  List<NavigatorObserver> observers = const <NavigatorObserver>[],
  required Widget home,
}) {
  return MaterialApp(
    theme: theme ?? AppTheme.light,
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    navigatorObservers: observers,
    builder: (BuildContext context, Widget? child) {
      final MediaQueryData media = MediaQuery.of(context);
      return MediaQuery(
        data: media.copyWith(
          viewPadding: EdgeInsets.only(top: safeTop, bottom: safeBottom),
          padding: EdgeInsets.only(top: safeTop, bottom: safeBottom),
          viewInsets: EdgeInsets.only(bottom: keyboard),
          textScaler: TextScaler.linear(textScale),
        ),
        child: child ?? const SizedBox.shrink(),
      );
    },
    home: home,
  );
}

Widget _buttons(List<({String label, String message, AppToastKind kind})> items) {
  return Scaffold(
    body: Builder(
      builder: (BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final ({String label, String message, AppToastKind kind}) item
                in items)
              TextButton(
                onPressed: () => AppToast.show(
                  context,
                  item.message,
                  kind: item.kind,
                ),
                child: Text(item.label),
              ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _show(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pump();
  await tester.pump(AppDurations.toast);
}

Future<void> _retire(WidgetTester tester) async {
  AppToast.dismiss();
  await tester.pumpAndSettle();
}

Rect _cardRect(WidgetTester tester) =>
    tester.getRect(find.byKey(AppToast.cardKey));

double _bottomInset(WidgetTester tester) =>
    tester.view.physicalSize.height / tester.view.devicePixelRatio -
    _cardRect(tester).bottom;

void main() {
  setUp(() {
    AppToast.resetForTests();
    AppSheets.debugResetQueue();
    DockPresence.reset();
  });

  tearDown(() {
    AppPopups.closeAll();
    AppToast.resetForTests();
    DockPresence.reset();
    final TestWidgetsFlutterBinding binding =
        TestWidgetsFlutterBinding.instance;
    binding.platformDispatcher.clearAllTestValues();
  });

  group('one toast at a time', () {
    testWidgets('a new message replaces the visible one in place', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _app(
          home: _buttons(<({String label, String message, AppToastKind kind})>[
            (label: 'one', message: 'الأول', kind: AppToastKind.success),
            (label: 'two', message: 'الثاني', kind: AppToastKind.success),
          ]),
        ),
      );
      await _show(tester, 'one');
      expect(find.text('الأول'), findsOneWidget);
      final Rect first = _cardRect(tester);

      await tester.tap(find.text('two'));
      await tester.pumpAndSettle();
      expect(find.text('الأول'), findsNothing);
      expect(find.text('الثاني'), findsOneWidget);
      // It replaces the message where it was; nothing jumps to a new place.
      expect(_cardRect(tester).center.dx, closeTo(first.center.dx, 0.5));
      await _retire(tester);
    });

    testWidgets('a lower priority message never replaces an error', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _app(
          home: _buttons(<({String label, String message, AppToastKind kind})>[
            (label: 'error', message: 'فشل', kind: AppToastKind.error),
            (label: 'info', message: 'معلومة', kind: AppToastKind.info),
            (label: 'warn', message: 'فشل آخر', kind: AppToastKind.error),
          ]),
        ),
      );
      await _show(tester, 'error');
      await tester.tap(find.text('info'));
      await tester.pump();
      await tester.pump(AppDurations.fast);
      expect(find.text('معلومة'), findsNothing);
      expect(find.text('فشل'), findsOneWidget);

      await tester.tap(find.text('warn'));
      await tester.pumpAndSettle();
      expect(find.text('فشل آخر'), findsOneWidget);
      expect(find.text('فشل'), findsNothing);
      await _retire(tester);
    });

    testWidgets('the same message inside the window is shown once', (
      WidgetTester tester,
    ) async {
      DateTime now = DateTime(2026, 1, 1, 12);
      AppToast.clock = () => now;
      await tester.pumpWidget(
        _app(
          home: _buttons(<({String label, String message, AppToastKind kind})>[
            (label: 'again', message: 'نفس الرسالة', kind: AppToastKind.info),
          ]),
        ),
      );
      await _show(tester, 'again');
      await _retire(tester);

      now = now.add(const Duration(seconds: 2));
      await _show(tester, 'again');
      expect(find.text('نفس الرسالة'), findsNothing);

      now = now.add(const Duration(seconds: 4));
      await _show(tester, 'again');
      expect(find.text('نفس الرسالة'), findsOneWidget);
      await _retire(tester);
    });

    testWidgets('the rate limit drops low priority messages', (
      WidgetTester tester,
    ) async {
      DateTime now = DateTime(2026, 1, 1, 12);
      AppToast.clock = () => now;
      await tester.pumpWidget(
        _app(
          home: _buttons(<({String label, String message, AppToastKind kind})>[
            (label: 'a', message: 'أ', kind: AppToastKind.success),
            (label: 'b', message: 'ب', kind: AppToastKind.success),
            (label: 'c', message: 'ج', kind: AppToastKind.success),
            (label: 'd', message: 'د', kind: AppToastKind.info),
          ]),
        ),
      );
      for (final String label in <String>['a', 'b', 'c']) {
        now = now.add(const Duration(seconds: 1));
        await _show(tester, label);
      }
      await _retire(tester);
      now = now.add(const Duration(seconds: 1));
      await _show(tester, 'd');
      expect(find.text('د'), findsNothing);
    });
  });

  group('time on screen', () {
    test('durations come from the kind, the length and the action', () {
      expect(
        AppToast.durationFor(
          kind: AppToastKind.info,
          hasAction: false,
          message: 'قصير',
          placement: AppToastPlacement.dockAware,
        ),
        const Duration(milliseconds: 2000),
      );
      expect(
        AppToast.durationFor(
          kind: AppToastKind.error,
          hasAction: false,
          message: 'فشل',
          placement: AppToastPlacement.dockAware,
        ),
        const Duration(milliseconds: 3000),
      );
      final Duration long = AppToast.durationFor(
        kind: AppToastKind.warning,
        hasAction: false,
        message: 'x' * 90,
        placement: AppToastPlacement.dockAware,
      );
      expect(long, lessThanOrEqualTo(AppToastTokens.maxDuration));
      final Duration action = AppToast.durationFor(
        kind: AppToastKind.success,
        hasAction: true,
        message: 'أُزيل من المكتبة',
        placement: AppToastPlacement.dockAware,
      );
      expect(action.inMilliseconds, inInclusiveRange(4000, 5000));
      final Duration player = AppToast.durationFor(
        kind: AppToastKind.success,
        hasAction: false,
        message: 'حُفظت الصورة',
        placement: AppToastPlacement.top,
      );
      expect(player, lessThan(const Duration(milliseconds: 2000)));
    });

    testWidgets('a message leaves after its own duration', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _app(
          home: _buttons(<({String label, String message, AppToastKind kind})>[
            (label: 'ok', message: 'تم النسخ', kind: AppToastKind.success),
          ]),
        ),
      );
      await _show(tester, 'ok');
      await tester.pump(const Duration(milliseconds: 1800));
      expect(find.text('تم النسخ'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('تم النسخ'), findsNothing);
    });

    testWidgets('pressing it holds the timer', (WidgetTester tester) async {
      await tester.pumpWidget(
        _app(
          home: _buttons(<({String label, String message, AppToastKind kind})>[
            (label: 'ok', message: 'تم النسخ', kind: AppToastKind.success),
          ]),
        ),
      );
      await _show(tester, 'ok');
      await tester.pump(const Duration(milliseconds: 1500));
      final TestGesture gesture = await tester.startGesture(
        _cardRect(tester).center,
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('تم النسخ'), findsOneWidget);
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('تم النسخ'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('تم النسخ'), findsNothing);
    });
  });

  group('placement', () {
    test('the inset follows the dock, the keyboard and the safe area', () {
      expect(
        AppToast.bottomInsetFor(
          safeBottom: 12,
          keyboard: 0,
          dockVisibility: 0,
          placement: AppToastPlacement.dockAware,
        ),
        12 + AppToastTokens.gap,
      );
      const double dock = AppNavBar.height + AppSpacing.sm;
      expect(
        AppToast.bottomInsetFor(
          safeBottom: 12,
          keyboard: 0,
          dockVisibility: 1,
          placement: AppToastPlacement.dockAware,
        ),
        12 + AppToastTokens.gap + dock,
      );
      expect(
        AppToast.bottomInsetFor(
          safeBottom: 12,
          keyboard: 300,
          dockVisibility: 1,
          placement: AppToastPlacement.dockAware,
        ),
        300 + AppToastTokens.gap,
      );
    });

    testWidgets('above the dock when it is visible', (
      WidgetTester tester,
    ) async {
      DockPresence.visibility.value = 1;
      await tester.pumpWidget(
        _app(
          safeBottom: 12,
          home: _buttons(<({String label, String message, AppToastKind kind})>[
            (label: 'ok', message: 'تم النسخ', kind: AppToastKind.success),
          ]),
        ),
      );
      await _show(tester, 'ok');
      expect(
        _bottomInset(tester),
        closeTo(12 + AppToastTokens.gap + AppNavBar.height + AppSpacing.sm, 0.5),
      );
      await _retire(tester);
    });

    testWidgets('above the safe area when the dock is hidden', (
      WidgetTester tester,
    ) async {
      DockPresence.visibility.value = 0;
      await tester.pumpWidget(
        _app(
          safeBottom: 12,
          home: _buttons(<({String label, String message, AppToastKind kind})>[
            (label: 'ok', message: 'تم النسخ', kind: AppToastKind.success),
          ]),
        ),
      );
      await _show(tester, 'ok');
      expect(_bottomInset(tester), closeTo(12 + AppToastTokens.gap, 0.5));
      await _retire(tester);
    });

    testWidgets('it follows the dock while the dock animates', (
      WidgetTester tester,
    ) async {
      DockPresence.visibility.value = 0;
      await tester.pumpWidget(
        _app(
          home: _buttons(<({String label, String message, AppToastKind kind})>[
            (label: 'ok', message: 'تم النسخ', kind: AppToastKind.success),
          ]),
        ),
      );
      await _show(tester, 'ok');
      final double hidden = _bottomInset(tester);
      DockPresence.visibility.value = 0.5;
      await tester.pump();
      final double half = _bottomInset(tester);
      DockPresence.visibility.value = 1;
      await tester.pump();
      final double shown = _bottomInset(tester);
      expect(half, greaterThan(hidden));
      expect(shown, greaterThan(half));
      expect(
        half - hidden,
        closeTo((shown - hidden) / 2, 0.5),
      );
      await _retire(tester);
    });

    testWidgets('above the keyboard when it is open', (
      WidgetTester tester,
    ) async {
      DockPresence.visibility.value = 1;
      await tester.pumpWidget(
        _app(
          keyboard: 300,
          safeBottom: 12,
          home: _buttons(<({String label, String message, AppToastKind kind})>[
            (label: 'ok', message: 'تم النسخ', kind: AppToastKind.success),
          ]),
        ),
      );
      await _show(tester, 'ok');
      expect(_bottomInset(tester), closeTo(300 + AppToastTokens.gap, 0.5));
      await _retire(tester);
    });

    testWidgets('above an open sheet, without covering its buttons', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _app(
          safeTop: 24,
          observers: <NavigatorObserver>[AppRouteObserver()],
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) => Center(
                child: TextButton(
                  onPressed: () {
                    showDialog<void>(
                      context: context,
                      builder: (BuildContext dialogContext) => AlertDialog(
                        title: const Text('خيارات'),
                        actions: <Widget>[
                          TextButton(
                            onPressed: () => AppToast.success(
                              dialogContext,
                              'تم الحفظ',
                            ),
                            child: const Text('احفظ'),
                          ),
                        ],
                      ),
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('خيارات'), findsOneWidget);
      expect(AppPopups.hasOpen, isTrue);

      await tester.tap(find.text('احفظ'));
      await tester.pumpAndSettle();
      expect(find.text('تم الحفظ'), findsOneWidget);
      final Rect card = _cardRect(tester);
      expect(card.top, closeTo(24 + AppToastTokens.gap, 0.5));
      expect(card.bottom, lessThan(tester.view.physicalSize.height / 2));
      await _retire(tester);
      await tester.pumpAndSettle();
    });

    testWidgets('in the player it sits at the top', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _app(
          safeTop: 24,
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) => Center(
                child: TextButton(
                  onPressed: () => AppToast.success(
                    context,
                    'حُفظت الصورة',
                    placement: AppToastPlacement.top,
                  ),
                  child: const Text('shot'),
                ),
              ),
            ),
          ),
        ),
      );
      await _show(tester, 'shot');
      expect(
        _cardRect(tester).top,
        closeTo(24 + AppToastTokens.gap, 0.5),
      );
      await _retire(tester);
    });

    testWidgets('a tablet keeps it centred at the maximum width', (
      WidgetTester tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _app(
          home: _buttons(<({String label, String message, AppToastKind kind})>[
            (label: 'ok', message: 'تم النسخ', kind: AppToastKind.success),
          ]),
        ),
      );
      await _show(tester, 'ok');
      final Rect card = _cardRect(tester);
      expect(card.width, lessThanOrEqualTo(AppToastTokens.maxWidth));
      expect(card.center.dx, closeTo(600, 0.5));
      await _retire(tester);
    });
  });

  group('interaction', () {
    testWidgets('swiping it down dismisses it', (WidgetTester tester) async {
      await tester.pumpWidget(
        _app(
          home: _buttons(<({String label, String message, AppToastKind kind})>[
            (label: 'ok', message: 'تم النسخ', kind: AppToastKind.success),
          ]),
        ),
      );
      await _show(tester, 'ok');
      await tester.drag(find.byKey(AppToast.cardKey), const Offset(0, 60));
      await tester.pumpAndSettle();
      expect(find.text('تم النسخ'), findsNothing);
    });

    testWidgets('the action runs once and closes the message', (
      WidgetTester tester,
    ) async {
      int calls = 0;
      await tester.pumpWidget(
        _app(
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) => Center(
                child: TextButton(
                  onPressed: () => AppToast.undo(
                    context,
                    'أُزيل من المكتبة',
                    actionLabel: 'تراجع',
                    onAction: () => calls++,
                  ),
                  child: const Text('remove'),
                ),
              ),
            ),
          ),
        ),
      );
      await _show(tester, 'remove');
      expect(find.text('تراجع'), findsOneWidget);
      await tester.tap(find.text('تراجع'));
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('أُزيل من المكتبة'), findsNothing);
      expect(find.text('تراجع'), findsNothing);
    });
  });

  group('theme, direction and text', () {
    for (final ({String name, ThemeData theme, Color surface}) sample
        in <({String name, ThemeData theme, Color surface})>[
          (
            name: 'light',
            theme: AppTheme.light,
            surface: AppTheme.light.colorScheme.surfaceContainerLowest,
          ),
          (
            name: 'dark',
            theme: AppTheme.dark,
            surface: AppTheme.dark.colorScheme.surfaceContainerHigh,
          ),
          (
            name: 'black',
            theme: AppTheme.black,
            surface: AppTheme.black.colorScheme.surfaceContainerHigh,
          ),
        ]) {
      testWidgets('uses the design tokens in the ${sample.name} theme', (
        WidgetTester tester,
      ) async {
        await tester.pumpWidget(
          _app(
            theme: sample.theme,
            home: _buttons(<({String label, String message, AppToastKind kind})>[
              (label: 'ok', message: 'تم النسخ', kind: AppToastKind.success),
            ]),
          ),
        );
        await _show(tester, 'ok');
        final DecoratedBox box = tester.widget<DecoratedBox>(
          find.byKey(AppToast.cardKey),
        );
        final BoxDecoration decoration = box.decoration as BoxDecoration;
        expect(decoration.color, sample.surface);
        expect(decoration.gradient, isNull);
        final Icon icon = tester.widget<Icon>(
          find.byIcon(AppIcons.checkCircleFill),
        );
        final bool dark = sample.theme.brightness == Brightness.dark;
        expect(icon.color, dark ? AppColors.successOnDark : AppColors.successOnLight);
        final Text message = tester.widget<Text>(find.text('تم النسخ'));
        expect(message.style?.color, sample.theme.colorScheme.onSurface);
        await _retire(tester);
      });
    }

    testWidgets('the error colour is not the brand red', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _app(
          home: _buttons(<({String label, String message, AppToastKind kind})>[
            (label: 'bad', message: 'تعذّر الحفظ', kind: AppToastKind.error),
          ]),
        ),
      );
      await _show(tester, 'bad');
      final Icon icon = tester.widget<Icon>(
        find.byIcon(AppIcons.warningOctagonFill),
      );
      expect(icon.color, AppColors.errorOnLight);
      expect(icon.color, isNot(AppColors.redOnLight));
      await _retire(tester);
    });

    testWidgets('it mirrors in Arabic and stays LTR in English', (
      WidgetTester tester,
    ) async {
      for (final ({Locale locale, bool rtl, String message}) sample
          in <({Locale locale, bool rtl, String message})>[
            (locale: const Locale('ar'), rtl: true, message: 'نُسخ الاسم'),
            (locale: const Locale('en'), rtl: false, message: 'Name copied'),
          ]) {
        await tester.pumpWidget(
          _app(
            locale: sample.locale,
            home: _buttons(<({String label, String message, AppToastKind kind})>[
              (
                label: 'ok',
                message: sample.message,
                kind: AppToastKind.success,
              ),
            ]),
          ),
        );
        await _show(tester, 'ok');
        final double iconX = tester
            .getCenter(find.byIcon(AppIcons.checkCircleFill))
            .dx;
        final double textX = tester.getCenter(find.text(sample.message)).dx;
        expect(
          sample.rtl ? iconX > textX : iconX < textX,
          isTrue,
          reason: '${sample.locale} direction',
        );
        await _retire(tester);
      }
    });

    testWidgets('two lines at most, even with a large font scale', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _app(
          textScale: 2,
          home: _buttons(<({String label, String message, AppToastKind kind})>[
            (
              label: 'long',
              message:
                  'رسالة طويلة جداً تتجاوز ما يجب أن يكون في شريط صغير '
                  'وتحتاج إلى سطرين فقط ثم نقاط',
              kind: AppToastKind.info,
            ),
          ]),
        ),
      );
      await _show(tester, 'long');
      final Text message = tester.widget<Text>(
        find.textContaining('رسالة طويلة'),
      );
      expect(message.maxLines, 2);
      expect(message.overflow, TextOverflow.ellipsis);
      await _retire(tester);
    });

    testWidgets('it is announced as a polite live region', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          home: _buttons(<({String label, String message, AppToastKind kind})>[
            (label: 'ok', message: 'تم النسخ', kind: AppToastKind.success),
          ]),
        ),
      );
      await _show(tester, 'ok');
      final SemanticsData node = tester
          .getSemantics(find.byKey(AppToast.cardKey))
          .getSemanticsData();
      expect(node.flagsCollection.isLiveRegion, isTrue);
      expect(node.label, contains('تم النسخ'));
      await _retire(tester);
      handle.dispose();
    });
  });
}
