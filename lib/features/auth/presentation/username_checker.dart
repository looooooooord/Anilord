import 'package:anilord/features/auth/presentation/username_rules.dart';

/// A small client-side throttle for live handle checks: at most
/// [maxChecks] checks per [window], so the free quota is protected. The
/// clock can be replaced in tests.
class UsernameCheckThrottle {
  UsernameCheckThrottle({
    this.maxChecks = 30,
    this.window = const Duration(seconds: 10),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final int maxChecks;
  final Duration window;
  final DateTime Function() _clock;
  final List<DateTime> _recent = <DateTime>[];

  /// Whether a check may start now.
  bool get canCheck {
    final DateTime now = _clock();
    _recent.removeWhere((DateTime time) => now.difference(time) >= window);
    return _recent.length < maxChecks;
  }

  /// How long to wait before the next check is allowed.
  Duration get wait {
    if (canCheck) return Duration.zero;
    final DateTime now = _clock();
    return window - now.difference(_recent.first);
  }

  /// Records a check that is starting now.
  void record() {
    final DateTime now = _clock();
    _recent.removeWhere((DateTime time) => now.difference(time) >= window);
    _recent.add(now);
  }

  void reset() => _recent.clear();
}

/// The handle lookups of one session: a name that was checked once is not
/// checked again.
class UsernameCheckCache {
  final Map<String, bool> _results = <String, bool>{};

  bool? result(String username) => _results[normalizeUsername(username)];

  void put(String username, bool available) =>
      _results[normalizeUsername(username)] = available;

  void remove(String username) => _results.remove(normalizeUsername(username));

  void clear() => _results.clear();
}

/// The status line under the handle field.
enum UsernameStatus {
  /// Nothing typed yet.
  empty,

  /// The handle is structurally invalid.
  invalid,

  /// A lookup is running.
  checking,

  /// The handle is free (confirmed by the server), or it is the account's own
  /// current handle.
  available,

  /// The handle is taken.
  taken,

  /// The lookup could not run (network): never shown as available.
  unknown,
}

/// An immutable snapshot of the live availability state for one input value.
class UsernameAvailability {
  const UsernameAvailability({
    required this.status,
    required this.username,
    this.reason,
    this.suggestions = const <String>[],
    this.requestId = 0,
    this.isOwn = false,
  });

  final UsernameStatus status;
  final String username;
  final String? reason;
  final List<String> suggestions;
  final int requestId;
  final bool isOwn;

  bool get isAvailable => status == UsernameStatus.available;

  bool get needsLookup => status == UsernameStatus.checking;
}

/// Pure availability state machine shared by registration, Google completion
/// and the profile username editor.
///
/// The caller debounces input and runs the backend lookup, while this class
/// owns the transitions, the current request id, the own-username exception
/// and the rule that a late answer from an old input can never win.
class UsernameAvailabilityMachine {
  UsernameAvailability _state = const UsernameAvailability(
    status: UsernameStatus.empty,
    username: '',
  );
  int _requestCounter = 0;

  UsernameAvailability get state => _state;

  /// Starts evaluating [raw]. Returns the new state. A returned status of
  /// [UsernameStatus.checking] must be followed by [resolve] or [fail] with
  /// the same [UsernameAvailability.requestId] once the lookup completes.
  UsernameAvailability begin(String raw, {String? ownUsername}) {
    final String username = normalizeUsername(raw);
    final int requestId = ++_requestCounter;
    final String own = normalizeUsername(ownUsername ?? '');
    if (username.isEmpty) {
      _state = UsernameAvailability(
        status: UsernameStatus.empty,
        username: '',
        requestId: requestId,
      );
      return _state;
    }
    final String? reason = usernameInvalidReason(username);
    if (reason != null) {
      _state = UsernameAvailability(
        status: UsernameStatus.invalid,
        username: username,
        reason: reason,
        requestId: requestId,
      );
      return _state;
    }
    if (own.isNotEmpty && username == own) {
      _state = UsernameAvailability(
        status: UsernameStatus.available,
        username: username,
        requestId: requestId,
        isOwn: true,
      );
      return _state;
    }
    _state = UsernameAvailability(
      status: UsernameStatus.checking,
      username: username,
      requestId: requestId,
    );
    return _state;
  }

  /// Marks the current lookup as checking again (retry / throttled).
  UsernameAvailability restartLookup() {
    if (_state.username.isEmpty) return _state;
    final int requestId = ++_requestCounter;
    _state = UsernameAvailability(
      status: UsernameStatus.checking,
      username: _state.username,
      requestId: requestId,
    );
    return _state;
  }

  /// Applies a backend answer. Returns true when it was accepted; a stale
  /// request id or a different input is ignored and returns false.
  bool resolve(
    int requestId, {
    required bool available,
    List<String>? suggestions,
  }) {
    if (requestId != _state.requestId) return false;
    if (_state.status != UsernameStatus.checking) return false;
    _state = UsernameAvailability(
      status: available ? UsernameStatus.available : UsernameStatus.taken,
      username: _state.username,
      requestId: requestId,
      suggestions: available
          ? const <String>[]
          : (suggestions ?? _state.suggestions),
    );
    return true;
  }

  /// Marks the current lookup as failed (network). Never becomes available.
  bool fail(int requestId) {
    if (requestId != _state.requestId) return false;
    if (_state.status != UsernameStatus.checking) return false;
    _state = UsernameAvailability(
      status: UsernameStatus.unknown,
      username: _state.username,
      requestId: requestId,
    );
    return true;
  }

  /// Updates the verified suggestions for the current taken username.
  bool setSuggestions(
    String username,
    List<String> suggestions, {
    int? requestId,
  }) {
    final String normalized = normalizeUsername(username);
    if (_state.username != normalized) return false;
    if (_state.status != UsernameStatus.taken) return false;
    if (requestId != null && requestId != _state.requestId) return false;
    _state = UsernameAvailability(
      status: _state.status,
      username: _state.username,
      reason: _state.reason,
      suggestions: List<String>.unmodifiable(suggestions),
      requestId: _state.requestId,
      isOwn: _state.isOwn,
    );
    return true;
  }

  /// The server rejected the save because the handle was taken in a race.
  /// The current input becomes «taken» and any in-flight answer is ignored.
  UsernameAvailability markTaken() {
    final String username = _state.username;
    final int requestId = ++_requestCounter;
    _state = UsernameAvailability(
      status: username.isEmpty ? UsernameStatus.empty : UsernameStatus.taken,
      username: username,
      requestId: requestId,
      suggestions: const <String>[],
    );
    return _state;
  }

  /// Drops any in-flight answer and returns to the empty state.
  void cancel() {
    _requestCounter++;
    _state = UsernameAvailability(
      status: UsernameStatus.empty,
      username: '',
      requestId: _requestCounter,
    );
  }
}

/// Verifies candidates in order and returns at most [limit] confirmed free
/// names. Stale runs stop as soon as [isCurrent] becomes false, and a failed
/// lookup is skipped (never shown as available).
Future<List<String>> verifiedUsernameSuggestions({
  required List<String> candidates,
  required Future<bool> Function(String username) check,
  required bool Function() isCurrent,
  int limit = 3,
}) async {
  final List<String> verified = <String>[];
  final Set<String> seen = <String>{};
  for (final String raw in candidates) {
    if (verified.length >= limit) break;
    if (!isCurrent()) break;
    final String name = normalizeUsername(raw);
    if (!isValidUsername(name)) continue;
    if (!seen.add(name)) continue;
    try {
      final bool available = await check(name);
      if (!isCurrent()) break;
      if (available) verified.add(name);
    } catch (_) {
      // A failed check cannot prove the name is free.
    }
  }
  return verified;
}
