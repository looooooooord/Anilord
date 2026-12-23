import 'package:anilord/features/auth/domain/app_user.dart';

/// The one state machine behind the router:
///
/// signedOut → guest | authenticatedUnverified → verifiedProfileIncomplete
///           → complete
///
/// Every state has exactly one next destination, so a redirect can never leave
/// the app on a dead end, and a resumed launch lands on the first missing step.
enum AccountState {
  /// No session at all.
  signedOut,

  /// A deletion marker exists for this account and must be resumed.
  deletionPending,

  /// The profile document could not be read yet: neither complete nor
  /// incomplete is known. Never routes to profile completion.
  profileUnknown,

  /// A guest session: the whole app works, the account can be upgraded later.
  guest,

  /// A real account whose email address is not verified yet.
  authenticatedUnverified,

  /// A verified account that has not finished its profile.
  verifiedProfileIncomplete,

  /// A verified account with a complete profile and a claimed handle.
  complete;

  /// Whether this state lets the user inside the app.
  bool get isInside =>
      this == AccountState.guest || this == AccountState.complete;
}

/// Derives the state from the current session. This is the only place the
/// state is decided.
AccountState accountStateOf(AppUser? user) {
  if (user == null) return AccountState.signedOut;
  if (user.isGuest) return AccountState.guest;
  if (user.deletionPending) return AccountState.deletionPending;
  if (!user.profileKnown) return AccountState.profileUnknown;
  if (!user.emailVerified) return AccountState.authenticatedUnverified;
  if (!user.profileComplete) return AccountState.verifiedProfileIncomplete;
  return AccountState.complete;
}

/// Whether [path] is one of the auth screens outside the tab shell.
bool isAuthPath(String path) => path.startsWith('/auth/');
