import 'package:anilord/features/auth/domain/auth_flow.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AUTH-01 idempotent bootstrap and resumable registration', () {
    test('a missing profile document is never treated as complete', () {
      expect(AuthFlowPolicy.profileCompleteOf(null), isFalse);
      expect(AuthFlowPolicy.needsMinimalProfile(null), isTrue);
      expect(
        AuthFlowPolicy.needsMinimalProfile(<String, dynamic>{
          'profileComplete': true,
        }),
        isFalse,
      );
    });

    test('minimal profile fields match the minimal create shape', () {
      final Map<String, Object?> fields = AuthFlowPolicy.minimalProfileFields(
        displayName: '  Alice  ',
        email: 'alice@example.com',
        providers: <String>['email'],
      );
      expect(fields.keys.toSet(), AuthFlowPolicy.minimalProfileKeys.toSet());
      expect(fields['displayName'], 'Alice');
      expect(fields['username'], '');
      expect(fields['profileComplete'], false);
      expect(fields['syncEnabled'], true);
    });

    test('registration resumes only when the existing account is incomplete', () {
      expect(AuthFlowPolicy.shouldResumeRegistration(null), isTrue);
      expect(
        AuthFlowPolicy.shouldResumeRegistration(<String, dynamic>{
          'profileComplete': false,
        }),
        isTrue,
      );
      expect(
        AuthFlowPolicy.shouldResumeRegistration(<String, dynamic>{
          'profileComplete': true,
        }),
        isFalse,
      );
    });

    test('cleanup deletes only an Auth user created in this attempt without a profile', () {
      expect(
        AuthFlowPolicy.shouldCleanupAuthUserAfterBootstrap(
          createdThisAttempt: true,
          profileExists: false,
        ),
        isTrue,
      );
      expect(
        AuthFlowPolicy.shouldCleanupAuthUserAfterBootstrap(
          createdThisAttempt: false,
          profileExists: false,
        ),
        isFalse,
      );
      expect(
        AuthFlowPolicy.shouldCleanupAuthUserAfterBootstrap(
          createdThisAttempt: true,
          profileExists: true,
        ),
        isFalse,
      );
    });

    test('legacy avatar detection and value validation', () {
      expect(AuthFlowPolicy.hasLegacyAvatar(null), isFalse);
      expect(
        AuthFlowPolicy.hasLegacyAvatar(<String, dynamic>{'avatarUrl': 'data:x'}),
        isTrue,
      );
      expect(
        AuthFlowPolicy.legacyAvatarValue(<String, dynamic>{'avatarUrl': 'data:x'}),
        'data:x',
      );
      expect(
        AuthFlowPolicy.legacyAvatarValue(<String, dynamic>{'avatarUrl': 4}),
        isNull,
      );
    });
  });

  group('profile retry backoff', () {
    test('grows and stays bounded', () {
      const ProfileRetryBackoff backoff = ProfileRetryBackoff();
      expect(backoff.delayFor(0), const Duration(seconds: 2));
      expect(backoff.delayFor(1), const Duration(seconds: 5));
      expect(backoff.delayFor(2), const Duration(seconds: 15));
      expect(backoff.delayFor(3), const Duration(seconds: 30));
      expect(backoff.delayFor(4), const Duration(seconds: 60));
      expect(backoff.delayFor(99), const Duration(seconds: 60));
      expect(backoff.delayFor(-1), const Duration(seconds: 2));
    });
  });
}
