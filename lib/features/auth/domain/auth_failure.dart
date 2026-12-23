/// A failure the auth screens can show. It carries no raw backend error and no
/// credentials: the screens map each type to one localized message.
sealed class AuthFailure implements Exception {
  const AuthFailure();

  /// A retryable transport or contention failure: never a username conflict.
  bool get isTransient =>
      this is AuthNetworkFailure || this is AuthTransientFailure;
}

/// The server was busy or two writes collided (Firestore `aborted`).
/// Retrying the same operation is safe; the handle was not taken.
final class AuthTransientFailure extends AuthFailure {
  const AuthTransientFailure();
}

/// The email/password pair does not match an account.
final class AuthInvalidCredentialsFailure extends AuthFailure {
  const AuthInvalidCredentialsFailure();
}

/// The email already belongs to an account.
final class AuthEmailInUseFailure extends AuthFailure {
  const AuthEmailInUseFailure();
}

/// The username is already taken.
final class AuthUsernameTakenFailure extends AuthFailure {
  const AuthUsernameTakenFailure();
}

/// The password does not meet the minimum length.
final class AuthWeakPasswordFailure extends AuthFailure {
  const AuthWeakPasswordFailure();
}

/// The network could not be reached.
final class AuthNetworkFailure extends AuthFailure {
  const AuthNetworkFailure();
}

/// No account exists for the address.
final class AuthUserNotFoundFailure extends AuthFailure {
  const AuthUserNotFoundFailure();
}

/// Anything else.
final class AuthUnknownFailure extends AuthFailure {
  const AuthUnknownFailure();
}

/// Google sign-in failed (not an email/password problem).
final class AuthGoogleSignInFailure extends AuthFailure {
  const AuthGoogleSignInFailure();
}

/// The Google client is misconfigured for this build: the signing key is not
/// registered, the OAuth client or the server client id is wrong, or the
/// provider is disabled. Only a new build can fix it.
final class AuthGoogleConfigurationFailure extends AuthFailure {
  const AuthGoogleConfigurationFailure();
}

/// Google could not be reached or the flow was interrupted.
final class AuthGoogleNetworkFailure extends AuthFailure {
  const AuthGoogleNetworkFailure();
}

/// The handle was already changed within the last 7 days.
final class AuthUsernameCooldownFailure extends AuthFailure {
  const AuthUsernameCooldownFailure({required this.nextAllowed});

  /// The first moment a new handle can be chosen.
  final DateTime nextAllowed;
}

/// The display name was already changed within the last 24 hours.
final class AuthDisplayNameCooldownFailure extends AuthFailure {
  const AuthDisplayNameCooldownFailure({required this.nextAllowed});

  /// The first moment a new display name can be chosen.
  final DateTime nextAllowed;
}

/// The account is younger than the minimum age (13).
final class AuthAgeRestrictedFailure extends AuthFailure {
  const AuthAgeRestrictedFailure();
}

/// Google sign-in found an account with the same email but a password.
/// The credentials must be linked with that password first.
final class AuthAccountExistsWithDifferentCredentialFailure
    extends AuthFailure {
  const AuthAccountExistsWithDifferentCredentialFailure(this.email);

  final String? email;
}

/// The account exists but its email address is not verified yet.
final class AuthEmailNotVerifiedFailure extends AuthFailure {
  const AuthEmailNotVerifiedFailure();
}

/// The Google flow was cancelled by the user: this is silent, not an error.
final class AuthGoogleCancelledFailure extends AuthFailure {
  const AuthGoogleCancelledFailure();
}

/// Google Play Services is missing or out of date.
final class AuthPlayServicesFailure extends AuthFailure {
  const AuthPlayServicesFailure();
}

/// The Google ID token was never issued, so there is nothing to sign in with.
/// A configuration problem in disguise.
final class AuthGoogleMissingTokenFailure extends AuthFailure {
  const AuthGoogleMissingTokenFailure();
}

/// Too many attempts; the backend asks to wait before trying again.
final class AuthTooManyRequestsFailure extends AuthFailure {
  const AuthTooManyRequestsFailure();
}

/// The sign-in method is disabled for this project.
final class AuthOperationNotAllowedFailure extends AuthFailure {
  const AuthOperationNotAllowedFailure();
}

/// The account was disabled by an administrator.
final class AuthUserDisabledFailure extends AuthFailure {
  const AuthUserDisabledFailure();
}

/// A sensitive action needs the password (or Google) again.
final class AuthRequiresRecentLoginFailure extends AuthFailure {
  const AuthRequiresRecentLoginFailure();
}

/// Firestore refused the write (rules or permission configuration).
final class AuthPermissionDeniedFailure extends AuthFailure {
  const AuthPermissionDeniedFailure();
}

/// The password is wrong for an existing account.
final class AuthWrongPasswordFailure extends AuthFailure {
  const AuthWrongPasswordFailure();
}

/// An email action link (verification or reset) is expired or already used.
final class AuthExpiredLinkFailure extends AuthFailure {
  const AuthExpiredLinkFailure();
}
