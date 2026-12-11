/// Remembers what was just said, so the same news is not said twice.
///
/// The toast service shows one message at a time. A message that repeats
/// inside [window] — a double tap on a button, two cards failing together — is
/// dropped instead of flashing the same pill again. State messages that carry
/// a [token] are keyed by it, so a download's new state always replaces its old
/// one, however close together they land.
class ToastLedger {
  ToastLedger({this.window = const Duration(seconds: 2)});

  final Duration window;
  final Map<String, DateTime> _last = <String, DateTime>{};

  /// Whether this message may be shown at [now].
  bool admit(String key, DateTime now) {
    _sweep(now);
    final DateTime? seen = _last[key];
    if (seen != null && now.difference(seen) < window) return false;
    _last[key] = now;
    return true;
  }

  /// Forgets a message, e.g. once its action was used.
  void forget(String key) => _last.remove(key);

  void _sweep(DateTime now) {
    _last.removeWhere(
      (String _, DateTime at) => now.difference(at) >= window,
    );
  }
}
