import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/features/auth/domain/account_state.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_validators.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final AppLocalizations l10n = lookupAppLocalizations(const Locale('en'));

  group('profile completion guard', () {
    test('unverified incomplete account only reaches completion', () {
      for (final String path in <String>[
        AppRoutes.signIn,
        AppRoutes.verifyEmail,
        AppRoutes.register,
        AppRoutes.latest,
        AppRoutes.profile,
      ]) {
        expect(
          sessionRedirect(
            accountState: AccountState.authenticatedUnverified,
            path: path,
            profileComplete: false,
          ),
          AppRoutes.complete,
          reason: path,
        );
      }
      expect(
        sessionRedirect(
          accountState: AccountState.authenticatedUnverified,
          path: AppRoutes.complete,
          profileComplete: false,
        ),
        isNull,
      );
    });

    test('unverified complete account only reaches verification', () {
      expect(
        sessionRedirect(
          accountState: AccountState.authenticatedUnverified,
          path: AppRoutes.complete,
          profileComplete: true,
        ),
        AppRoutes.verifyEmail,
      );
      expect(
        sessionRedirect(
          accountState: AccountState.authenticatedUnverified,
          path: AppRoutes.verifyEmail,
          profileComplete: true,
        ),
        isNull,
      );
    });

    test(
      'verified incomplete account cannot reach verification or the app',
      () {
        for (final String path in <String>[
          AppRoutes.verifyEmail,
          AppRoutes.signIn,
          AppRoutes.latest,
          AppRoutes.profile,
        ]) {
          expect(
            sessionRedirect(
              accountState: AccountState.verifiedProfileIncomplete,
              path: path,
              profileComplete: false,
            ),
            AppRoutes.complete,
            reason: path,
          );
        }
        expect(
          sessionRedirect(
            accountState: AccountState.verifiedProfileIncomplete,
            path: AppRoutes.complete,
            profileComplete: false,
          ),
          isNull,
        );
      },
    );

    test('complete, guest and signed-out states route as before', () {
      expect(
        sessionRedirect(
          accountState: AccountState.complete,
          path: AppRoutes.signIn,
          profileComplete: true,
        ),
        AppRoutes.latest,
      );
      expect(
        sessionRedirect(
          accountState: AccountState.complete,
          path: AppRoutes.latest,
          profileComplete: true,
        ),
        isNull,
      );
      // A guest may open sign-in or register to turn the session into an
      // account; only the other auth screens send them back inside.
      expect(
        sessionRedirect(
          accountState: AccountState.guest,
          path: AppRoutes.signIn,
          profileComplete: true,
        ),
        isNull,
      );
      expect(
        sessionRedirect(
          accountState: AccountState.guest,
          path: AppRoutes.register,
          profileComplete: true,
        ),
        isNull,
      );
      expect(
        sessionRedirect(
          accountState: AccountState.guest,
          path: AppRoutes.complete,
          profileComplete: true,
        ),
        AppRoutes.latest,
      );
      expect(
        sessionRedirect(
          accountState: AccountState.signedOut,
          path: AppRoutes.latest,
          profileComplete: false,
        ),
        AppRoutes.signIn,
      );
    });

    test('state derivation treats a missing/incomplete profile correctly', () {
      const AppUser unverifiedIncomplete = AppUser(
        id: 'u1',
        displayName: '',
        email: 'a@example.com',
        isGuest: false,
        emailVerified: false,
        profileComplete: false,
      );
      const AppUser verifiedIncomplete = AppUser(
        id: 'u1',
        displayName: '',
        email: 'a@example.com',
        isGuest: false,
        emailVerified: true,
        profileComplete: false,
      );
      expect(
        accountStateOf(unverifiedIncomplete),
        AccountState.authenticatedUnverified,
      );
      expect(
        accountStateOf(verifiedIncomplete),
        AccountState.verifiedProfileIncomplete,
      );
      expect(accountStateOf(const AppUser.guest()), AccountState.guest);
      expect(accountStateOf(null), AccountState.signedOut);
    });
  });

  group('auth validators', () {
    test('normalizes email and rejects malformed addresses', () {
      expect(
        normalizeEmailAddress('  Alice@Example.COM '),
        'alice@example.com',
      );
      expect(validateEmail(l10n, '  ALICE@example.com '), isNull);
      expect(validateEmail(l10n, ''), isNotNull);
      expect(validateEmail(l10n, 'alice'), isNotNull);
      expect(validateEmail(l10n, 'alice@example'), isNotNull);
      expect(validateEmail(l10n, 'alice @example.com'), isNotNull);
      expect(validateEmail(l10n, 'alice@.com'), isNotNull);
    });

    test('strong password needs 8+ chars, a letter, a digit and a symbol', () {
      expect(validateStrongPassword(l10n, 'Abcdef1!'), isNull);
      expect(validateStrongPassword(l10n, 'Abcdef1'), isNotNull);
      expect(validateStrongPassword(l10n, 'abcdefg1!'), isNull);
      expect(validateStrongPassword(l10n, 'Abcdefg!!'), isNotNull);
      expect(validateStrongPassword(l10n, 'Abcdefg1'), isNotNull);
      expect(validateStrongPassword(l10n, ''), isNotNull);
    });

    test('sign-in password keeps the six-character Firebase minimum', () {
      expect(validatePassword(l10n, '123456'), isNull);
      expect(validatePassword(l10n, '12345'), isNotNull);
      expect(validatePassword(l10n, ''), isNotNull);
    });
  });
}
