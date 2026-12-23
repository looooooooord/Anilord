import 'package:anilord/features/auth/domain/auth_failure.dart';
import 'package:anilord/features/auth/domain/auth_retry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AUTH-06 aborted vs username-taken mapping', () {
    test('aborted and already-exists are transient, never username taken', () {
      final AuthFailure aborted = mapFirestoreFailureCode('aborted');
      expect(aborted, isA<AuthTransientFailure>());
      expect(aborted, isNot(isA<AuthUsernameTakenFailure>()));
      expect(aborted.isTransient, isTrue);

      final AuthFailure exists = mapFirestoreFailureCode('already-exists');
      expect(exists, isA<AuthTransientFailure>());
      expect(exists, isNot(isA<AuthUsernameTakenFailure>()));
    });

    test('unavailable, deadline and cancelled are retryable network failures', () {
      for (final String code in <String>[
        'unavailable',
        'deadline-exceeded',
        'cancelled',
      ]) {
        final AuthFailure failure = mapFirestoreFailureCode(code);
        expect(failure, isA<AuthNetworkFailure>(), reason: code);
        expect(failure.isTransient, isTrue, reason: code);
      }
    });

    test('permission denied is permanent', () {
      final AuthFailure failure = mapFirestoreFailureCode('permission-denied');
      expect(failure, isA<AuthPermissionDeniedFailure>());
      expect(failure.isTransient, isFalse);
    });
  });

  group('retryTransient', () {
    test('retries transient errors and succeeds', () async {
      int calls = 0;
      final String result = await retryTransient<String>(
        () async {
          calls++;
          if (calls < 3) throw const _FakeCode('aborted');
          return 'ok';
        },
        isTransient: (Object e) => e is _FakeCode && isTransientFirestoreCode(e.code),
        mapError: (Object e) => mapFirestoreFailureCode((e as _FakeCode).code),
        backoff: (_) => Duration.zero,
      );
      expect(result, 'ok');
      expect(calls, 3);
    });

    test('stops after two retries and throws the mapped transient failure', () async {
      int calls = 0;
      await expectLater(
        retryTransient<void>(
          () async {
            calls++;
            throw const _FakeCode('aborted');
          },
          isTransient: (Object e) => e is _FakeCode && isTransientFirestoreCode(e.code),
          mapError: (Object e) => mapFirestoreFailureCode((e as _FakeCode).code),
          backoff: (_) => Duration.zero,
        ),
        throwsA(isA<AuthTransientFailure>()),
      );
      expect(calls, 3);
    });

    test('does not retry a permanent failure', () async {
      int calls = 0;
      await expectLater(
        retryTransient<void>(
          () async {
            calls++;
            throw const _FakeCode('permission-denied');
          },
          isTransient: (Object e) => e is _FakeCode && isTransientFirestoreCode(e.code),
          mapError: (Object e) => mapFirestoreFailureCode((e as _FakeCode).code),
          backoff: (_) => Duration.zero,
        ),
        throwsA(isA<AuthPermissionDeniedFailure>()),
      );
      expect(calls, 1);
    });
  });
}

class _FakeCode implements Exception {
  const _FakeCode(this.code);
  final String code;
}
