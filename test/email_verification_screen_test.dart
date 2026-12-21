import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/domain/auth_repository.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/email_verification_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAuthController extends AuthController {
  _FakeAuthController(this.result, {this.delay = Duration.zero});

  final EmailVerificationCheck result;
  final Duration delay;
  int calls = 0;

  @override
  Future<AppUser?> build() async => const AppUser(
    id: 'test',
    email: 'alice@example.com',
    displayName: 'Alice',
    isGuest: false,
    emailVerified: false,
    profileComplete: false,
  );

  @override
  Future<EmailVerificationCheck> checkEmailVerified() async {
    calls++;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return result;
  }
}

Future<_FakeAuthController> _pump(
  WidgetTester tester,
  EmailVerificationCheck result, {
  Duration delay = Duration.zero,
}) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final _FakeAuthController controller = _FakeAuthController(
    result,
    delay: delay,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [authControllerProvider.overrideWith(() => controller)],
      child: const MaterialApp(
        locale: Locale('ar'),
        localizationsDelegates: <LocalizationsDelegate<dynamic>>[
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: EmailVerificationScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return controller;
}

Finder get _button => find.byKey(const ValueKey<String>('verification-check'));

Text _notice(WidgetTester tester) => tester.widget<Text>(
  find.byKey(const ValueKey<String>('verification-notice')),
);

void main() {
  final AppLocalizations l10n = lookupAppLocalizations(const Locale('ar'));

  testWidgets('an unverified address says so instead of staying silent', (
    WidgetTester tester,
  ) async {
    final _FakeAuthController controller = await _pump(
      tester,
      EmailVerificationCheck.pending,
    );

    expect(
      find.byKey(const ValueKey<String>('verification-notice')),
      findsNothing,
    );
    await tester.tap(_button);
    await tester.pump();
    await tester.pump();

    expect(controller.calls, 1);
    expect(_notice(tester).data, l10n.emailVerificationPending);
    // Nothing blocks the next attempt.
    expect(tester.widget<OutlinedButton>(_button).onPressed, isNotNull);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('a failed reload is an error with a retry gate', (
    WidgetTester tester,
  ) async {
    await _pump(tester, EmailVerificationCheck.unreachable);

    await tester.tap(_button);
    await tester.pump();
    await tester.pump();

    expect(_notice(tester).data, l10n.emailVerificationOffline);
    expect(tester.widget<OutlinedButton>(_button).onPressed, isNull);
    expect(find.text(l10n.emailVerificationRetryIn(5)), findsOneWidget);

    // The gate lifts on its own after the countdown.
    await tester.pump(const Duration(seconds: 5));
    expect(tester.widget<OutlinedButton>(_button).onPressed, isNotNull);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('the button spins while the check is running', (
    WidgetTester tester,
  ) async {
    await _pump(
      tester,
      EmailVerificationCheck.pending,
      delay: const Duration(seconds: 1),
    );
    await tester.tap(_button);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.widget<OutlinedButton>(_button).onPressed, isNull);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 400));
  });
}
