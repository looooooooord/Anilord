import 'dart:async';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/navigation/focus_policy.dart';
import 'package:anilord/core/navigation/navigation_guard.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

Widget _home() {
  return Scaffold(
    body: Column(
      children: <Widget>[
        const TextField(key: ValueKey<String>('field')),
        Builder(
          key: _navKey,
          builder: (BuildContext context) => TextButton(
            onPressed: () => AppNavigation.pushOnce(context, '/details'),
            child: const Text('details'),
          ),
        ),
      ],
    ),
  );
}

final GlobalKey _navKey = GlobalKey();

Widget _details() => const Scaffold(body: Text('details-page'));

/// A field that dismisses the keyboard on submit, like the search field.
class _SearchField extends StatefulWidget {
  const _SearchField();

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      focusNode: _focus,
      textInputAction: TextInputAction.search,
      onSubmitted: (_) => AppFocusPolicy.dismissKeyboard(),
    );
  }
}

GoRouter _router() {
  return GoRouter(
    observers: <NavigatorObserver>[AppRouteObserver()],
    initialLocation: '/',
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext context, GoRouterState state) => _home(),
      ),
      GoRoute(
        path: '/details',
        builder: (BuildContext context, GoRouterState state) => _details(),
      ),
    ],
  );
}

Widget _app(GoRouter router) {
  return MaterialApp.router(
    theme: AppTheme.light,
    locale: const Locale('ar'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    routerConfig: router,
    builder: (BuildContext context, Widget? child) =>
        AppFocusLifecycle(child: child ?? const SizedBox.shrink()),
  );
}

Future<void> _focusField(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey<String>('field')));
  await tester.pump();
  expect(FocusManager.instance.primaryFocus?.hasFocus, isTrue);
}

/// The keyboard is hidden and no text field holds the focus. Only the
/// enclosing scope may keep it, which is exactly what keeps the keyboard
/// closed when the field comes back on screen.
void expectKeyboardClosed(WidgetTester tester) {
  expect(tester.testTextInput.isVisible, isFalse);
  final FocusNode? primary = FocusManager.instance.primaryFocus;
  if (primary == null) return;
  expect(
    primary.context?.findAncestorWidgetOfExactType<EditableText>(),
    isNull,
    reason: 'a text field still holds the primary focus',
  );
}

void main() {
  setUp(() {
    AppNavigation.reset();
    AppPopups.reset();
  });

  testWidgets(
    'pushing a page dismisses the keyboard, and back keeps it closed',
    (WidgetTester tester) async {
      final GoRouter router = _router();
      await tester.pumpWidget(_app(router));
      await tester.pumpAndSettle();
      await _focusField(tester);

      await tester.tap(find.text('details'));
      await tester.pumpAndSettle();
      expect(find.text('details-page'), findsOneWidget);
      expectKeyboardClosed(tester);

      router.pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('field')), findsOneWidget);
      expectKeyboardClosed(tester);

      router.dispose();
    },
  );

  testWidgets('a hidden tab cannot take focus and a shown one can', (
    WidgetTester tester,
  ) async {
    final FocusNode node = FocusNode();
    addTearDown(node.dispose);
    bool active = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) {
              return Column(
                children: <Widget>[
                  TabFocusScope(
                    active: active,
                    child: TextField(focusNode: node),
                  ),
                  TextButton(
                    onPressed: () => setState(() => active = !active),
                    child: const Text('toggle'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );

    // A tap on a field inside the hidden tab cannot focus it.
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(node.hasFocus, isFalse);

    await tester.tap(find.text('toggle'));
    await tester.pump();
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(node.hasFocus, isTrue);
  });

  testWidgets('the search action key closes the keyboard', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: _SearchField())),
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'ناروتو');
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expectKeyboardClosed(tester);
  });

  testWidgets('opening and closing a popup over a focused field keeps the '
      'keyboard closed', (WidgetTester tester) async {
    final GoRouter router = _router();
    await tester.pumpWidget(_app(router));
    await tester.pumpAndSettle();
    await _focusField(tester);

    unawaited(
      AppSheets.raw<void>(
        _navKey.currentContext!,
        builder: (BuildContext context) =>
            const Padding(padding: EdgeInsets.all(24), child: Text('popup')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('popup'), findsOneWidget);
    expectKeyboardClosed(tester);

    Navigator.of(tester.element(find.text('popup'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('popup'), findsNothing);
    expectKeyboardClosed(tester);

    router.dispose();
  });

  testWidgets('sending the app to the background releases the keyboard', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final GoRouter router = _router();
    await tester.pumpWidget(_app(router));
    await tester.pumpAndSettle();
    await _focusField(tester);

    // The platform walks the states in order on the way out and back.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expectKeyboardClosed(tester);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expectKeyboardClosed(tester);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expectKeyboardClosed(tester);

    router.dispose();
  });

  testWidgets('tapping outside a field dismisses the keyboard', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: KeyboardDismissOnTap(
            child: Column(
              children: <Widget>[
                const TextField(key: ValueKey<String>('field')),
                Expanded(
                  child: Container(key: const ValueKey<String>('space')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await _focusField(tester);
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey<String>('space'))),
    );
    await tester.pump();
    expectKeyboardClosed(tester);
  });
}
