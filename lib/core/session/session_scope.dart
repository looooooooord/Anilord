import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:flutter/foundation.dart';

/// Which account owns the data the running session may read.
///
/// Every piece of user data on the device belongs to exactly one scope, and a
/// session may only ever read its own. The account's scope id carries its uid,
/// so two accounts can never share data; the guest session has a scope of its
/// own, and the signed-out app has none.
@immutable
class SessionScope {
  const SessionScope({
    required this.id,
    required this.userId,
    required this.isGuest,
  });

  /// Nobody is signed in: the splash and the auth screens.
  static const SessionScope none = SessionScope(
    id: 'none',
    userId: null,
    isGuest: false,
  );

  /// The guest session.
  static const SessionScope guest = SessionScope(
    id: 'guest',
    userId: null,
    isGuest: true,
  );

  factory SessionScope.forUser(AppUser? user) {
    if (user == null) return none;
    if (user.isGuest) return guest;
    return SessionScope(id: 'user:${user.id}', userId: user.id, isGuest: false);
  }

  final String id;

  /// The account's uid; null for a guest or for no session at all.
  final String? userId;
  final bool isGuest;

  /// A registered account owns data that survives a sign-out.
  bool get isAccount => userId != null;

  /// Whether moving from [previous] to [next] must wipe what the device holds
  /// before [next] may read anything.
  ///
  /// Signing in, and turning a guest into an account, are continuations: the
  /// first account on a device keeps what is there and the guest's data is
  /// merged into the account it becomes. Everything else — a sign-out, an
  /// ended session, a guest session ending, or a different account signing
  /// in on the same device — starts from an empty device.
  static bool requiresPurge(SessionScope previous, SessionScope next) {
    if (previous.id == next.id) return false;
    if (next.isAccount && !previous.isAccount) return false;
    return true;
  }
}
