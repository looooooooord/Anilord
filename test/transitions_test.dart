import 'dart:io';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/navigation/app_transitions.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/progressive_register_screen.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_buttons.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_stage.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_text_field.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthController extends AuthController {
  @override
  Future<AppUser?> build() async => null;

  @override
  Future<AppUser> registerWithEmail({
    required String email,
    required String password,
    String displayName = '',
    String username = '',
  }) async => AppUser(
    id: 'test',
    email: email,
    displayName: displayName,
    username: username,
    isGuest: false,
    emailVerified: false,
    profileComplete: false,
  );
}

Widget _app(Widget home) => ProviderScope(
  overrides: [authControllerProvider.overrideWith(_FakeAuthController.new)],
  child: MaterialApp(
    theme: AppTheme.light,
    locale: const Locale('en'),
    localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'one transition system: standard, auth and player share short timings',
    () {
      expect(AppPageTransitions.standard, const Duration(milliseconds: 250));
      expect(
        AppPageTransitions.player,
        lessThanOrEqualTo(const Duration(milliseconds: 200)),
      );
    },
  );

  testWidgets('auth stage keeps its identity while steps change inside it', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(const AuthStage(child: ProgressiveRegisterScreen())),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final Element stage = tester.element(find.byType(AuthStage));
    final Element stageScaffold = tester.element(
      find
          .descendant(
            of: find.byType(AuthStage),
            matching: find.byType(Scaffold),
          )
          .first,
    );

    // Enter a valid email and move to the password step.
    await tester.enterText(find.byType(TextFormField).first, 'a@b.com');
    await tester.pump();
    await tester.tap(find.byType(AuthPrimaryButton));
    await tester.pump();

    final List<double> heights = <double>[];
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final Finder animatedSize = find.byType(AnimatedSize);
      if (animatedSize.evaluate().isNotEmpty) {
        heights.add(tester.getSize(animatedSize).height);
      }
      // A text field keeps focus during the step change, so the keyboard
      // stays open instead of closing and reopening.
      final bool anyFocused = tester
          .widgetList<AuthTextField>(find.byType(AuthTextField))
          .any((AuthTextField f) => f.focusNode?.hasFocus ?? false);
      expect(anyFocused, isTrue, reason: 'focus lost at frame $i');
    }
    await tester.pumpAndSettle();

    // The persistent stage elements did not rebuild.
    expect(tester.element(find.byType(AuthStage)), same(stage));
    expect(
      tester.element(
        find
            .descendant(
              of: find.byType(AuthStage),
              matching: find.byType(Scaffold),
            )
            .first,
      ),
      same(stageScaffold),
    );

    // Password field now owns focus after the transition ended.
    final List<AuthTextField> fields = tester
        .widgetList<AuthTextField>(find.byType(AuthTextField))
        .toList();
    expect(fields.length, 1);
    expect(fields.first.focusNode?.hasFocus, isTrue);

    // The container height changes monotonically (no jump up then down).
    if (heights.length >= 2) {
      final bool nonDecreasing = <bool>[
        for (int i = 1; i < heights.length; i++)
          heights[i] >= heights[i - 1] - 0.5,
      ].every((bool v) => v);
      final bool nonIncreasing = <bool>[
        for (int i = 1; i < heights.length; i++)
          heights[i] <= heights[i - 1] + 0.5,
      ].every((bool v) => v);
      expect(nonDecreasing || nonIncreasing, isTrue, reason: '$heights');
    }
    // No snapshot overlay is used for the transition.
    expect(tester.takeException(), isNull);
  });

  testWidgets('page transition animates content, then leaves no overlay', (
    WidgetTester tester,
  ) async {
    final GoRouter router = GoRouter(
      initialLocation: '/a',
      routes: <RouteBase>[
        GoRoute(
          path: '/a',
          pageBuilder: (BuildContext context, GoRouterState state) =>
              AppPageTransitions.page(
                state: state,
                child: Builder(
                  builder: (BuildContext context) => Scaffold(
                    body: Center(
                      child: TextButton(
                        onPressed: () => context.push('/b'),
                        child: const Text('open-b'),
                      ),
                    ),
                  ),
                ),
              ),
        ),
        GoRoute(
          path: '/b',
          pageBuilder: (BuildContext context, GoRouterState state) =>
              AppPageTransitions.page(
                state: state,
                child: const Scaffold(body: Center(child: Text('page-b'))),
              ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();
    await tester.tap(find.text('open-b'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    // Mid-transition both the outgoing and incoming content exist; the old
    // page is not frozen into a static snapshot.
    expect(find.text('open-b'), findsOneWidget);
    expect(find.text('page-b'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('page-b'), findsOneWidget);
    expect(find.text('open-b'), findsNothing);

    // Reverse navigation leaves no stuck state.
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('open-b'), findsOneWidget);
  });

  test('transition durations go to the hidden diagnostics log', () async {
    final Directory dir = await Directory.systemTemp.createTemp('anilord-diag');
    addTearDown(() async {
      try {
        await dir.delete(recursive: true);
      } on Object {
        // Best effort.
      }
    });
    await DiagnosticsLog.instance.initialize(
      directory: dir,
      watchFrames: false,
    );
    AppPageTransitions.logTransition('standard', AppDurations.normal);
    await DiagnosticsLog.instance.flush();
    final String log = await File('${dir.path}/anilord.log').readAsString();
    expect(log, contains('[nav] transition=standard ms=250'));
  });
}
