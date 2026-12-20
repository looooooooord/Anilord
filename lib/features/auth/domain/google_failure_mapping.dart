import 'package:anilord/features/auth/domain/auth_failure.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// The one place that turns a Google SDK error code into a typed failure.
///
/// It is pure so every path — including the ones that are hard to reach on a
/// device, such as a signing certificate that no longer matches the OAuth
/// client — is covered by a test.
AuthFailure googleFailureFor(GoogleSignInExceptionCode code) => switch (code) {
  GoogleSignInExceptionCode.canceled => const AuthGoogleCancelledFailure(),
  GoogleSignInExceptionCode.clientConfigurationError ||
  GoogleSignInExceptionCode.providerConfigurationError ||
  GoogleSignInExceptionCode.userMismatch =>
    const AuthGoogleConfigurationFailure(),
  GoogleSignInExceptionCode.interrupted => const AuthGoogleNetworkFailure(),
  GoogleSignInExceptionCode.uiUnavailable => const AuthPlayServicesFailure(),
  GoogleSignInExceptionCode.unknownError => const AuthGoogleSignInFailure(),
};
