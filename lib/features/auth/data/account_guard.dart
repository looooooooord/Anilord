import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/features/auth/domain/account_verification.dart';

/// Watches the signed-in account while the app is in use.
///
/// Two independent proofs can end the session: the account document vanishes
/// in a server snapshot after this device saw it exist, or a server check
/// (`reload()` plus a fresh read) answers that the account is gone. The guard
/// fires [onDeleted] at most once per session, so a sign-out racing a snapshot
/// cannot purge twice.
class AccountGuard {
  AccountGuard({
    required FirebaseFirestore firestore,
    required this.uid,
    required Future<AccountVerification> Function() verify,
    required this.onDeleted,
  })  // A named parameter cannot be private, so these stay initializer-list
      // assignments.
      // ignore: prefer_initializing_formals
      : _firestore = firestore,
        // ignore: prefer_initializing_formals
        _verify = verify;

  final FirebaseFirestore _firestore;
  final String uid;

  /// Asks the backend right now (used on resume after a long background).
  final Future<AccountVerification> Function() _verify;
  final VoidCallback onDeleted;

  final AccountPresenceTracker _presence = AccountPresenceTracker();

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;
  bool _fired = false;
  bool _checking = false;

  bool get isWatching => _sub != null;

  void start() {
    if (_sub != null) return;
    _sub = _firestore
        .collection('users')
        .doc(uid)
        .snapshots()
        .listen(
          _onSnapshot,
          onError: (Object error) {
            DiagnosticsLog.instance.error('account', error);
          },
        );
  }

  void _onSnapshot(DocumentSnapshot<Map<String, dynamic>> snap) {
    final bool deleted = _presence.onSnapshot(
      exists: snap.exists,
      fromCache: snap.metadata.isFromCache,
    );
    if (deleted) _fire();
  }

  /// A resume after the app spent time in the background: the listener may be
  /// holding a cached snapshot, so ask the server directly.
  Future<void> verifyNow() async {
    if (_fired || _checking) return;
    _checking = true;
    try {
      final AccountVerification result = await _verify();
      if (result == AccountVerification.deleted) _fire();
    } on Object catch (error) {
      DiagnosticsLog.instance.error('account', error);
    } finally {
      _checking = false;
    }
  }

  void _fire() {
    if (_fired) return;
    _fired = true;
    DiagnosticsLog.instance.event('account', 'server confirms the account is gone');
    stop();
    onDeleted();
  }

  void stop() {
    unawaited(_sub?.cancel());
    _sub = null;
    _presence.reset();
  }
}
