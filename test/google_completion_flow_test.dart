import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/google_completion_flow.dart';

class _FakeAuth extends AuthController {
  @override
  Future<AppUser?> build() async => const AppUser(
    id: 'g1',
    displayName: 'Lina',
    username: '',
    email: 'lina@example.com',
    providers: <String>['google'],
    emailVerified: true,
    profileComplete: false,
  );

  @override
  Future<bool> checkUsernameAvailable(String username) async => true;

  @override
  Future<void> signOut() async {}
}

void main() {
  testWidgets('keystrokes never rebuild the completion page', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_FakeAuth.new),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: <LocalizationsDelegate<dynamic>>[
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(
            body: GoogleCompletionFlow(onCompleted: () {}),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('اسمك'), findsOneWidget);

    GoogleCompletionFlow.debugBuilds = 0;
    await tester.enterText(find.byType(TextField).first, 'Lina Updated');
    await tester.pump();
    expect(
      GoogleCompletionFlow.debugBuilds,
      0,
      reason: 'the field updates its own notifier, not the page',
    );
    // Let the diagnostics flush timer finish before the tree is disposed.
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('the suggested handle is ready in one tap and opens page two', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_FakeAuth.new),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: <LocalizationsDelegate<dynamic>>[
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(
            body: GoogleCompletionFlow(onCompleted: () {}),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    final Finder chip = find.byType(ActionChip);
    expect(chip, findsOneWidget);
    await tester.tap(chip);
    // The handle check is debounced before its first request.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('متوفر'), findsOneWidget);

    final FilledButton next = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'التالي'),
    );
    expect(next.onPressed, isNotNull, reason: 'the button must be enabled');
    await tester.tap(find.widgetWithText(FilledButton, 'التالي'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('صورتك'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });
}
