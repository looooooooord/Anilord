import 'package:anilord/features/auth/domain/auth_failure.dart';
import 'package:anilord/features/auth/domain/google_failure_mapping.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';

void main() {
  group('every Google SDK code maps to one typed failure', () {
    test('cancelled is its own, quiet path', () {
      expect(
        googleFailureFor(GoogleSignInExceptionCode.canceled),
        isA<AuthGoogleCancelledFailure>(),
      );
    });

    test('a misconfigured client is a configuration failure', () {
      for (final GoogleSignInExceptionCode code in <GoogleSignInExceptionCode>[
        GoogleSignInExceptionCode.clientConfigurationError,
        GoogleSignInExceptionCode.providerConfigurationError,
        GoogleSignInExceptionCode.userMismatch,
      ]) {
        expect(googleFailureFor(code), isA<AuthGoogleConfigurationFailure>());
      }
    });

    test('an interruption is a network failure', () {
      expect(
        googleFailureFor(GoogleSignInExceptionCode.interrupted),
        isA<AuthGoogleNetworkFailure>(),
      );
    });

    test('a missing Play Services UI is reported as such', () {
      expect(
        googleFailureFor(GoogleSignInExceptionCode.uiUnavailable),
        isA<AuthPlayServicesFailure>(),
      );
    });

    test('the catch-all stays a sign-in failure', () {
      expect(
        googleFailureFor(GoogleSignInExceptionCode.unknownError),
        isA<AuthGoogleSignInFailure>(),
      );
    });

    test('no code is left unmapped', () {
      // A new SDK code would make the switch in googleFailureFor fail to
      // compile; this keeps the count honest for the tests above.
      expect(GoogleSignInExceptionCode.values.length, 7);
    });
  });
}
