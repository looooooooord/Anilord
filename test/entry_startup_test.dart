import 'dart:async';

import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/startup/entry_startup.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/entry/domain/entry_route.dart';
import 'package:anilord/features/entry/presentation/entry_shell.dart';
// ignore: depend_on_referenced_packages
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FirstFrameDeferral', () {
    test('releases the first frame exactly once when ready', () {
      fakeAsync((FakeAsync async) {
        int released = 0;
        final FirstFrameDeferral deferral = FirstFrameDeferral(
          allowFrame: () => released++,
        );
        deferral.hold(const Duration(milliseconds: 900));
        async.elapse(const Duration(milliseconds: 500));
        expect(released, 0);
        deferral.ready();
        deferral.ready();
        expect(released, 1);
        async.elapse(const Duration(seconds: 2));
        expect(released, 1);
        deferral.dispose();
      });
    });

    test('releases exactly once on timeout and ignores a late ready', () {
      fakeAsync((FakeAsync async) {
        int released = 0;
        final FirstFrameDeferral deferral = FirstFrameDeferral(
          allowFrame: () => released++,
        );
        deferral.hold(const Duration(milliseconds: 900));
        async.elapse(const Duration(milliseconds: 900));
        expect(released, 1);
        deferral.ready();
        expect(released, 1);
        deferral.dispose();
      });
    });
  });

  group('EntryStartupMachine', () {
    test('starts the short hold only after the first frame renders', () {
      fakeAsync((FakeAsync async) {
        int glides = 0;
        int exits = 0;
        final EntryStartupMachine machine = EntryStartupMachine(
          onGlide: () => glides++,
          onExit: () => exits++,
        )..start();
        async.elapse(const Duration(milliseconds: 399));
        expect(glides, 0);
        expect(exits, 0);

        machine.firstFrameRendered();
        async.elapse(const Duration(milliseconds: 300));
        expect(glides, 0, reason: 'still inside the minimum hold');
        async.elapse(const Duration(milliseconds: 100));
        expect(glides, 1);
        expect(exits, 1);
        expect(machine.gliding, isTrue);
        expect(machine.exited, isTrue);

        async.elapse(const Duration(seconds: 5));
        expect(glides, 1);
        expect(exits, 1);
        machine.dispose();
      });
    });

    test('hard maximum proceeds even without a first-frame signal', () {
      fakeAsync((FakeAsync async) {
        int glides = 0;
        int exits = 0;
        final EntryStartupMachine machine = EntryStartupMachine(
          onGlide: () => glides++,
          onExit: () => exits++,
        )..start();
        async.elapse(const Duration(milliseconds: 2599));
        expect(glides, 0);
        expect(exits, 0);
        async.elapse(const Duration(milliseconds: 1));
        expect(glides, 1);
        expect(exits, 1);
        async.elapse(const Duration(seconds: 5));
        expect(glides, 1);
        expect(exits, 1);
        machine.dispose();
      });
    });

    test(
      'watchdog guarantees forward progress when the hard timer is absent',
      () {
        fakeAsync((FakeAsync async) {
          int exits = 0;
          final EntryStartupMachine machine = EntryStartupMachine(
            onGlide: () {},
            onExit: () => exits++,
            hardMaximum: const Duration(hours: 1),
            watchdog: const Duration(milliseconds: 3000),
          )..start();
          async.elapse(const Duration(milliseconds: 2999));
          expect(exits, 0);
          async.elapse(const Duration(milliseconds: 1));
          expect(exits, 1);
          machine.dispose();
        });
      },
    );

    test('late first-frame signal after the watchdog does not fire twice', () {
      fakeAsync((FakeAsync async) {
        int exits = 0;
        final EntryStartupMachine machine = EntryStartupMachine(
          onGlide: () {},
          onExit: () => exits++,
          hardMaximum: const Duration(hours: 1),
          watchdog: const Duration(milliseconds: 3000),
        )..start();
        async.elapse(const Duration(milliseconds: 3000));
        expect(exits, 1);
        machine.firstFrameRendered();
        async.elapse(const Duration(seconds: 2));
        expect(exits, 1);
        machine.dispose();
      });
    });
  });

  group('decideEntryRoute (local state only)', () {
    const AppUser unknown = AppUser(
      id: 'u1',
      displayName: '',
      profileKnown: false,
      profileComplete: false,
      emailVerified: true,
    );
    const AppUser complete = AppUser(id: 'u2', displayName: 'A');

    test('first run opens setup before anything else', () {
      expect(
        decideEntryRoute(
          notificationPath: null,
          setupDone: false,
          lastTab: 0,
          sessionResolved: true,
          user: complete,
          cachedCompleteProfile: true,
        ),
        AppRoutes.setup,
      );
    });

    test(
      'unknown profile is the neutral profile-unknown route, never completion',
      () {
        final String route = decideEntryRoute(
          notificationPath: null,
          setupDone: true,
          lastTab: 0,
          sessionResolved: true,
          user: unknown,
          cachedCompleteProfile: false,
        );
        expect(route, AppRoutes.profileUnknown);
        expect(route, isNot(AppRoutes.complete));
      },
    );

    test('unresolved session proceeds with the cached complete marker', () {
      expect(
        decideEntryRoute(
          notificationPath: null,
          setupDone: true,
          lastTab: 2,
          sessionResolved: false,
          user: null,
          cachedCompleteProfile: true,
        ),
        AppRoutes.library,
      );
      expect(
        decideEntryRoute(
          notificationPath: null,
          setupDone: true,
          lastTab: 0,
          sessionResolved: false,
          user: null,
          cachedCompleteProfile: false,
        ),
        AppRoutes.signIn,
      );
    });

    test('a notification target wins once setup is done', () {
      expect(
        decideEntryRoute(
          notificationPath: '/anime/x',
          setupDone: true,
          lastTab: 0,
          sessionResolved: true,
          user: complete,
          cachedCompleteProfile: true,
        ),
        '/anime/x',
      );
    });
  });

  testWidgets(
    'stage keeps its identity and logo geometry across entry, setup and sign-in',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'settings.setupDone': false,
      });
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final GoRouter router = GoRouter(
        initialLocation: AppRoutes.entry,
        routes: <RouteBase>[
          ShellRoute(
            builder: (
              BuildContext context,
              GoRouterState state,
              Widget child,
            ) => EntryShell(location: state.uri.path, child: child),
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.entry,
                pageBuilder: (BuildContext context, GoRouterState state) =>
                    const NoTransitionPage<void>(child: SizedBox.shrink()),
              ),
              GoRoute(
                path: AppRoutes.setup,
                builder: (BuildContext context, GoRouterState state) =>
                    const Center(child: Text('setup')),
              ),
              GoRoute(
                path: AppRoutes.signIn,
                builder: (BuildContext context, GoRouterState state) =>
                    const Center(child: Text('sign-in')),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp.router(
            locale: const Locale('en'),
            routerConfig: router,
            theme: ThemeData(
              brightness: Brightness.light,
              scaffoldBackgroundColor: Colors.black,
            ),
          ),
        ),
      );
      final Element shell = tester.element(find.byType(EntryShell));
      final Element scaffold = tester.element(
        find.descendant(
          of: find.byType(EntryShell),
          matching: find.byType(Scaffold),
        ),
      );
      final Rect splashRect = tester.getRect(find.byKey(entryLogoKey));
      expect(splashRect.size, const Size(158, 158));
      expect(splashRect.center, const Offset(180, 400));

      // The entry background is the entry token, not the scaffold default.
      final Scaffold shellScaffold = tester.widget<Scaffold>(
        find.descendant(
          of: find.byType(EntryShell),
          matching: find.byType(Scaffold),
        ),
      );
      expect(shellScaffold.backgroundColor, const Color(0xFFF6F6F7));

      // Still inside the hold: no glide has started.
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.getRect(find.byKey(entryLogoKey)), splashRect);

      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.setup);
      expect(find.text('setup'), findsOneWidget);
      expect(tester.element(find.byType(EntryShell)), same(shell));
      expect(
        tester.element(
          find.descendant(
            of: find.byType(EntryShell),
            matching: find.byType(Scaffold),
          ),
        ),
        same(scaffold),
      );
      final Rect setupHeaderRect = tester.getRect(find.byKey(entryLogoKey));
      expect(setupHeaderRect.size, const Size(64, 64));
      expect(setupHeaderRect.top, 12);

      router.go(AppRoutes.signIn);
      await tester.pumpAndSettle();
      expect(find.text('sign-in'), findsOneWidget);
      expect(tester.element(find.byType(EntryShell)), same(shell));
      expect(tester.getRect(find.byKey(entryLogoKey)), setupHeaderRect);
    },
  );

  testWidgets('no animation runs while startup work is still pending', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'settings.setupDone': false,
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final GoRouter router = GoRouter(
      initialLocation: AppRoutes.entry,
      routes: <RouteBase>[
        ShellRoute(
          builder: (BuildContext context, GoRouterState state, Widget child) =>
              EntryShell(location: state.uri.path, child: child),
          routes: <RouteBase>[
            GoRoute(
              path: AppRoutes.entry,
              builder: (BuildContext context, GoRouterState state) =>
                  const SizedBox.shrink(),
            ),
            GoRoute(
              path: AppRoutes.setup,
              builder: (BuildContext context, GoRouterState state) =>
                  const Text('setup'),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp.router(
          locale: const Locale('en'),
          routerConfig: router,
        ),
      ),
    );
    final Rect before = tester.getRect(find.byKey(entryLogoKey));
    // Pump frames before the first-frame hold elapses: the logo must be still.
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.getRect(find.byKey(entryLogoKey)), before);
    }
    expect(router.state.uri.path, AppRoutes.entry);
  });

  testWidgets(
    'an unresolved session still leaves the splash for sign-in by the hard maximum',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'settings.setupDone': true,
      });
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final GoRouter router = GoRouter(
        initialLocation: AppRoutes.entry,
        routes: <RouteBase>[
          ShellRoute(
            builder: (
              BuildContext context,
              GoRouterState state,
              Widget child,
            ) => EntryShell(location: state.uri.path, child: child),
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.entry,
                builder: (BuildContext context, GoRouterState state) =>
                    const SizedBox.shrink(),
              ),
              GoRoute(
                path: AppRoutes.signIn,
                builder: (BuildContext context, GoRouterState state) =>
                    const Text('sign-in-page'),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            authControllerProvider.overrideWith(
              _NeverResolvingAuthController.new,
            ),
          ],
          child: MaterialApp.router(
            locale: const Locale('en'),
            routerConfig: router,
          ),
        ),
      );
      expect(find.text('sign-in-page'), findsNothing);
      // The auth/profile state never resolves; the hard maximum still moves.
      await tester.pump(const Duration(milliseconds: 3000));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(router.state.uri.path, AppRoutes.signIn);
      expect(find.text('sign-in-page'), findsOneWidget);
      // The entry stage stays only as the auth shell, not as the splash state.
      expect(find.byType(EntryShell), findsOneWidget);
    },
  );

  testWidgets(
    'the entry stage is replaced by the app shell and the shell is hit-testable',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'settings.setupDone': true,
        'auth.profileComplete.u1': true,
      });
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      bool tapped = false;
      final GoRouter router = GoRouter(
        initialLocation: AppRoutes.entry,
        routes: <RouteBase>[
          ShellRoute(
            builder: (
              BuildContext context,
              GoRouterState state,
              Widget child,
            ) => EntryShell(location: state.uri.path, child: child),
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.entry,
                builder: (BuildContext context, GoRouterState state) =>
                    const SizedBox.shrink(),
              ),
              GoRoute(
                path: AppRoutes.setup,
                builder: (BuildContext context, GoRouterState state) =>
                    const Text('setup-page'),
              ),
              GoRoute(
                path: AppRoutes.signIn,
                builder: (BuildContext context, GoRouterState state) =>
                    const Text('sign-in-page'),
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.latest,
            builder: (BuildContext context, GoRouterState state) => Scaffold(
              body: Center(
                child: TextButton(
                  key: const Key('shell-button'),
                  onPressed: () => tapped = true,
                  child: const Text('shell-ready'),
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            authControllerProvider.overrideWith(
              _NeverResolvingAuthController.new,
            ),
          ],
          child: MaterialApp.router(
            locale: const Locale('en'),
            routerConfig: router,
          ),
        ),
      );
      expect(find.byType(EntryShell), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 3000));
      await tester.pump();
      // Let the route transition finish, then nothing from the entry remains.
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.latest);
      // Nothing from the splash remains in the tree or above the shell.
      expect(find.byType(EntryShell), findsNothing);
      expect(find.byKey(entryLogoKey), findsNothing);
      // No Offstage or pointer-absorbing layer keeps a splash copy around.
      expect(
        find.descendant(
          of: find.byType(Offstage),
          matching: find.byKey(entryLogoKey),
        ),
        findsNothing,
      );
      expect(find.text('shell-ready'), findsOneWidget);
      // The shell takes taps: no splash overlay or blocker absorbs them.
      await tester.tap(find.byKey(const Key('shell-button')));
      await tester.pump();
      expect(tapped, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a broken local read still leaves the splash for a defined destination',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final GoRouter router = GoRouter(
        initialLocation: AppRoutes.entry,
        routes: <RouteBase>[
          ShellRoute(
            builder: (
              BuildContext context,
              GoRouterState state,
              Widget child,
            ) => EntryShell(location: state.uri.path, child: child),
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.entry,
                builder: (BuildContext context, GoRouterState state) =>
                    const SizedBox.shrink(),
              ),
              GoRoute(
                path: AppRoutes.setup,
                builder: (BuildContext context, GoRouterState state) =>
                    const Text('setup-page'),
              ),
              GoRoute(
                path: AppRoutes.signIn,
                builder: (BuildContext context, GoRouterState state) =>
                    const Text('signin-page'),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWith(
              (Ref ref) => throw StateError('preferences unavailable'),
            ),
            authControllerProvider.overrideWith(
              _NeverResolvingAuthController.new,
            ),
          ],
          child: MaterialApp.router(
            locale: const Locale('en'),
            routerConfig: router,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 3000));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // The decision threw; the fallback still reached a defined route.
      expect(router.state.uri.path, AppRoutes.signIn);
      expect(find.text('signin-page'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('disposing the deferral cancels the timeout without releasing', () {
    fakeAsync((FakeAsync async) {
      int released = 0;
      final FirstFrameDeferral deferral = FirstFrameDeferral(
        allowFrame: () => released++,
      );
      deferral.hold(const Duration(milliseconds: 1500));
      deferral.dispose();
      async.elapse(const Duration(seconds: 3));
      expect(released, 0);
    });
  });
}

/// Session and profile state that never resolves, the worst case for startup.
class _NeverResolvingAuthController extends AuthController {
  @override
  Future<AppUser?> build() => Completer<AppUser?>().future;
}
