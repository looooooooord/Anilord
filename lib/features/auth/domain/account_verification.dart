/// What asking the server about the signed-in account produced.
///
/// `unreachable` is not `deleted`: an offline device keeps its session and
/// re-checks later, while only a confirmed answer may end it.
enum AccountVerification { alive, deleted, unreachable }

/// Decides when a missing profile document really means «deleted».
///
/// A listener fires for the local cache first, and a new account has no
/// document at all until its first write. Neither is a deletion. The account
/// counts as deleted only when a snapshot that came from the server says the
/// document is gone after this device already saw it exist.
class AccountPresenceTracker {
  bool _seenExisting = false;

  /// Whether a server snapshot has already shown the document.
  bool get hasSeenExisting => _seenExisting;

  /// Feeds one snapshot; returns whether it proves a deletion.
  bool onSnapshot({required bool exists, required bool fromCache}) {
    if (fromCache) return false;
    if (exists) {
      _seenExisting = true;
      return false;
    }
    return _seenExisting;
  }

  /// Starting again for another session forgets what was seen before.
  void reset() {
    _seenExisting = false;
  }
}
