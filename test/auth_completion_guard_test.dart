import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/features/auth/data/local_auth_repository.dart';
import 'package:anilord/features/auth/domain/account_state.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/domain/auth_failure.dart';
import 'package:anilord/features/auth/presentation/auth_validators.dart';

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

    test('verified incomplete account cannot reach verification or the app', () {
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
    });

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
      expect(
        sessionRedirect(
          accountState: AccountState.guest,
          path: AppRoutes.signIn,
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
      expect(normalizeEmailAddress('  Alice@Example.COM '), 'alice@example.com');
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

  group('local completion idempotency and handle race', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    test('completion is idempotent and keeps the first saved values', () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final LocalAuthRepository repo = LocalAuthRepository(prefs);
      await repo.registerWithEmail(
        email: 'Alice@Example.com',
        password: 'secret1',
      );
      final DateTime birth = DateTime.utc(2000, 5, 1);
      final AppUser first = await repo.completeProfile(
        username: 'alice1',
        displayName: 'Alice',
        birthDate: birth,
        countryCode: 'SA',
      );
      expect(first.profileComplete, isTrue);
      expect(first.username, 'alice1');
      expect(first.email, 'alice@example.com');

      final AppUser second = await repo.completeProfile(
        username: 'alice2',
        displayName: 'Someone Else',
        birthDate: birth,
        countryCode: 'EG',
      );
      expect(second.username, 'alice1');
      expect(second.displayName, 'Alice');
      expect(second.countryCode, 'SA');
    });

    test('a second account cannot take a handle already completed', () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final LocalAuthRepository repo = LocalAuthRepository(prefs);
      await repo.registerWithEmail(
        email: 'alice@example.com',
        password: 'secret1',
      );
      final DateTime birth = DateTime.utc(2000, 5, 1);
      await repo.completeProfile(
        username: 'alice1',
        displayName: 'Alice',
        birthDate: birth,
        countryCode: 'SA',
      );

      await repo.registerWithEmail(
        email: 'bob@example.com',
        password: 'secret1',
      );
      await expectLater(
        repo.completeProfile(
          username: 'alice1',
          displayName: 'Bob',
          birthDate: birth,
          countryCode: 'SA',
        ),
        throwsA(isA<AuthUsernameTakenFailure>()),
      );
      await repo.signOut();
    });
  });
}
