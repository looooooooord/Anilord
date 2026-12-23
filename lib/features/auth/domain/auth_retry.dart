import 'package:anilord/features/auth/domain/auth_failure.dart';

/// Firestore codes that mean "try again", never a username conflict.
const Set<String> kTransientFirestoreCodes = <String>{
  'aborted',
  'unavailable',
  'deadline-exceeded',
  'cancelled',
  'already-exists',
};

bool isTransientFirestoreCode(String code) =>
    kTransientFirestoreCodes.contains(code);

/// Maps a Firestore error code to a typed auth failure.
///
/// `aborted`, `unavailable`, `deadline-exceeded` and `already-exists` are
/// retryable transport/contention failures. The username-taken failure is
/// reserved for a real ownership conflict found inside the transaction.
AuthFailure mapFirestoreFailureCode(String code) {
  switch (code) {
    case 'permission-denied':
    case 'unauthenticated':
      return const AuthPermissionDeniedFailure();
    case 'unavailable':
    case 'deadline-exceeded':
    case 'cancelled':
      return const AuthNetworkFailure();
    case 'aborted':
    case 'already-exists':
      return const AuthTransientFailure();
    default:
      return const AuthUnknownFailure();
  }
}

/// Runs [action], retrying transient failures with backoff.
///
/// After [retries] extra attempts the failure is mapped through [mapError]
/// and thrown. A non-transient failure is mapped and thrown at once.
Future<T> retryTransient<T>(
  Future<T> Function() action, {
  required bool Function(Object error) isTransient,
  required AuthFailure Function(Object error) mapError,
  int retries = 2,
  Duration Function(int attempt)? backoff,
}) async {
  int attempt = 0;
  while (true) {
    try {
      return await action();
    } on Object catch (error) {
      if (!isTransient(error) || attempt >= retries) {
        throw mapError(error);
      }
      final Duration wait =
          backoff?.call(attempt) ??
          Duration(milliseconds: 100 * (1 << (attempt + 1)));
      await Future<void>.delayed(wait);
      attempt++;
    }
  }
}
