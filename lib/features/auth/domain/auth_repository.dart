import 'package:anilord/features/auth/domain/app_user.dart';

/// The authentication backend. The screens depend on this interface only, so
/// replacing the local mock with Firebase means replacing one implementation.
/// What asking the backend about the address produced. A reload that failed
/// is not the same answer as an address that is still waiting, and the screen
/// has to say which one happened.
enum EmailVerificationCheck {
  /// The address is verified and the token carries the fresh claim.
  verified,

  /// The reload succeeded and the address is still unverified.
  pending,

  /// The reload never reached the backend (offline, rate limited, no user).
  unreachable,
}

abstract interface class AuthRepository {
  /// The current session, then every later change: sign-in, sign-out, upgrade.
  Stream<AppUser?> authStateChanges();

  Future<AppUser> signInWithEmail(String email, String password);

  Future<AppUser> registerWithEmail({
    required String email,
    required String password,
    String displayName = '',
    String username = '',
  });

  Future<AppUser> signInWithGoogle();

  /// Completes the profile in one atomic transaction: all required fields,
  /// `profileComplete = true` and the username reservation together. Repeated
  /// calls with the same completed profile are idempotent.
  Future<AppUser> completeProfile({
    required String username,
    required String displayName,
    required DateTime birthDate,
    required String countryCode,
    String? avatarUrl,
  });

  /// Links Google to an existing email/password account after Google
  /// sign-in reported an account with a different credential.
  Future<AppUser> completeGoogleLink({
    required String email,
    required String password,
  });

  /// Sets the language of verification and reset emails (and error codes).
  void setLanguageCode(String languageCode);

  Future<AppUser> continueAsGuest();

  Future<void> sendPasswordReset(String email);

  /// Sends a verification email to the signed-in account.
  Future<void> sendEmailVerification();

  /// Reloads the signed-in account and returns its verified state.
  Future<EmailVerificationCheck> checkEmailVerified();

  /// Triggers Firebase's verify-before-update flow for a new email.
  Future<void> verifyBeforeUpdateEmail(String newEmail);

  /// Whether [username] is free to claim. The account's own current handle is
  /// always free. Throws a typed failure when the backend cannot be reached;
  /// a failed lookup is never reported as available.
  Future<bool> checkUsernameAvailable(String username);

  /// Updates the signed-in account's profile. A null [avatarUrl] keeps the
  /// current photo, [clearAvatar] removes it.
  Future<AppUser> updateProfile({
    required String displayName,
    required String username,
    String? avatarUrl,
    bool clearAvatar = false,
  });

  /// Changes only the display name, enforcing the 24-hour limit on the server.
  Future<AppUser> updateDisplayName(String displayName);

  /// Changes only the username with an atomic server-side reservation and the
  /// 7-day limit.
  Future<AppUser> updateUsername(String username);

  /// One server timestamp for the device-clock offset correction used by the
  /// change-limit countdowns.
  Future<DateTime> fetchServerTime();

  /// Saves the optional profile fields edited on the Profile screen.
  ///
  /// [birthDate] is stored as a server timestamp and must imply an age of at
  /// least 13; [age] is kept alongside it for quick reads. This method never
  /// marks an incomplete profile as complete; completion has its own atomic
  /// write.
  Future<AppUser> updateDetails({
    int? age,
    DateTime? birthDate,
    String? countryCode,
    String? preferredLanguage,
    bool? syncEnabled,
    bool? profileComplete,
  });

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });

  /// Links a second sign-in provider («google» or «email»).
  Future<AppUser> linkProvider(String provider);

  /// Adds a password sign-in to a Google account, using the account's own
  /// address and the chosen password.
  Future<AppUser> linkEmailPassword({required String password});

  /// Removes one linked sign-in provider («google» or «email»). Requires a
  /// recent authentication; leaves at least one provider on the account.
  Future<AppUser> unlinkProvider(String provider);

  Future<void> signOut();

  /// Deletes the backend's local cache (Firestore persistence), so the
  /// documents of a signed-out account can never be read by the next one.
  Future<void> clearLocalCaches();

  /// Deletes the signed-in account and its stored data.
  Future<void> reauthenticate({String? password, bool google = false});

  Future<void> deleteAccount();

  /// Resumes an account deletion that has a local marker. Safe to call when
  /// there is no marker or when the Auth user is already gone.
  Future<void> resumeDeleteAccount();

  /// Re-reads the signed-in account's profile from the server. Used by the
  /// unknown-profile retry path.
  Future<AppUser?> refreshProfile();
}
