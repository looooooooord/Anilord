import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/navigation/focus_policy.dart';
import 'package:anilord/core/navigation/navigation_guard.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

final GlobalKey _pageKey = GlobalKey();

Widget _home() {
  return Scaffold(
    body: Builder(
      key: _pageKey,
      builder: (BuildContext context) => Column(
        children: <Widget>[
          TextButton(
            onPressed: () {
              AppNavigation.pushOnce(context, '/details');
              AppNavigation.pushOnce(context, '/details');
            },
            child: const Text('open-details'),
          ),
          TextButton(
            onPressed: () {
              AppSheets.raw<void>(
                context,
                builder: (BuildContext sheetContext) => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('popup-body'),
                ),
              );
            },
            child: const Text('open-popup'),
          ),
          const TextButton(
            onPressed: AppPopups.closeAll,
            child: Text('close-popups'),
          ),
        ],
      ),
    ),
  );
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
        builder: (BuildContext context, GoRouterState state) =>
            const Scaffold(body: Text('details-page')),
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
  );
}

void main() {
  setUp(() {
    AppNavigation.reset();
    AppPopups.reset();
  });

  testWidgets('a rapid double tap pushes the details page once', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final GoRouter router = _router();
    await tester.pumpWidget(_app(router));
    await tester.pumpAndSettle();

    await tester.tap(find.text('open-details'));
    await tester.pumpAndSettle();

    expect(find.text('details-page'), findsOneWidget);
    expect(router.state.uri.path, '/details');
    // One route, not two: a single back returns home.
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('open-details'), findsOneWidget);

    router.dispose();
  });

  testWidgets('a popup closes when the page under it is left', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final GoRouter router = _router();
    await tester.pumpWidget(_app(router));
    await tester.pumpAndSettle();

    await tester.tap(find.text('open-popup'));
    await tester.pumpAndSettle();
    expect(find.text('popup-body'), findsOneWidget);
    expect(AppPopups.hasOpen, isTrue);

    AppNavigation.pushOnce(_pageKey.currentContext!, '/details');
    await tester.pumpAndSettle();

    expect(find.text('popup-body'), findsNothing);
    expect(find.text('details-page'), findsOneWidget);
    expect(AppPopups.hasOpen, isFalse);

    router.dispose();
  });

  testWidgets('closing the popups of a screen leaves its page in place', (
    WidgetTester tester,
  ) async {
    AppSheets.debugResetQueue();
    final GoRouter router = _router();
    await tester.pumpWidget(_app(router));
    await tester.pumpAndSettle();

    await tester.tap(find.text('open-popup'));
    await tester.pumpAndSettle();
    expect(find.text('popup-body'), findsOneWidget);

    await tester.tap(find.text('close-popups'));
    await tester.pumpAndSettle();

    expect(find.text('popup-body'), findsNothing);
    expect(find.text('open-popup'), findsOneWidget);
    expect(router.state.uri.path, '/');

    router.dispose();
  });

  test(
    'the push guard drops an immediate repeat and admits a later one',
    () async {
      AppNavigation.reset();
      expect(AppNavigation.allows('/anime/x'), isTrue);
      expect(AppNavigation.allows('/anime/x'), isFalse);
      // A different destination is never blocked.
      expect(AppNavigation.allows('/anime/y'), isTrue);
      await Future<void>.delayed(
        AppNavigation.window + const Duration(milliseconds: 40),
      );
      expect(AppNavigation.allows('/anime/x'), isTrue);
    },
  );
}
