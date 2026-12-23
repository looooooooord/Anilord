import 'dart:convert';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The local marker of an account deletion that has started but not finished.
class PendingDeletion {
  const PendingDeletion({
    required this.uid,
    required this.username,
    required this.startedAt,
  });

  final String uid;
  final String username;
  final DateTime startedAt;

  PendingDeletion copyWith({String? username}) => PendingDeletion(
    uid: uid,
    username: username ?? this.username,
    startedAt: startedAt,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'uid': uid,
    'username': username,
    'startedAt': startedAt.toUtc().toIso8601String(),
  };

  static PendingDeletion? fromJson(Object? raw) {
    if (raw is! String || raw.isEmpty) return null;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final Object? uid = decoded['uid'];
      if (uid is! String || uid.isEmpty) return null;
      final Object? username = decoded['username'];
      final Object? startedAt = decoded['startedAt'];
      return PendingDeletion(
        uid: uid,
        username: username is String ? username : '',
        startedAt:
            DateTime.tryParse(startedAt is String ? startedAt : '')?.toUtc() ??
            DateTime.utc(1970),
      );
    } on Object {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is PendingDeletion &&
      other.uid == uid &&
      other.username == username &&
      other.startedAt == startedAt;

  @override
  int get hashCode => Object.hash(uid, username, startedAt);
}

/// Stores the pending deletion marker on the device.
abstract interface class PendingDeletionStore {
  Future<PendingDeletion?> read();
  Future<void> write(PendingDeletion pending);
  Future<void> clear();
}

class PreferencesDeletionStore implements PendingDeletionStore {
  const PreferencesDeletionStore(this._preferences);

  final SharedPreferences _preferences;

  @override
  Future<PendingDeletion?> read() async =>
      PendingDeletion.fromJson(_preferences.getString(StorageKeys.pendingDeletion));

  @override
  Future<void> write(PendingDeletion pending) async {
    await _preferences.setString(
      StorageKeys.pendingDeletion,
      jsonEncode(pending.toJson()),
    );
  }

  @override
  Future<void> clear() async {
    await _preferences.remove(StorageKeys.pendingDeletion);
  }
}

/// The remote operations of one deletion. Every step is safe to repeat.
abstract interface class AccountDeletionBackend {
  /// Best-effort "deletion in progress" marker on the user document.
  Future<void> markRemote(PendingDeletion pending);

  /// Deletes subcollections, then the handle and the profile in one batch.
  Future<void> deleteCloudData(PendingDeletion pending);

  /// Deletes the Auth account. A missing user counts as done.
  Future<void> deleteAuthUser();
}

/// The retry-safe deletion sequence:
///
/// 1. write the local marker, then the best-effort remote marker;
/// 2. delete cloud data (repeatable);
/// 3. delete the Auth user;
/// 4. caller clears local account data, then clears the marker.
///
/// A failure at any step leaves the marker in place so the next launch can
/// resume instead of routing the account to profile completion.
class AccountDeletionRunner {
  AccountDeletionRunner({required this.store, required this.backend});

  final PendingDeletionStore store;
  final AccountDeletionBackend backend;

  Future<PendingDeletion?> pending() => store.read();

  /// Writes the marker before any destructive step. A failed remote marker is
  /// ignored: the local marker is authoritative for resume.
  Future<PendingDeletion> begin({
    required String uid,
    required String username,
    DateTime? now,
  }) async {
    final PendingDeletion? existing = await store.read();
    final PendingDeletion pending =
        existing != null && existing.uid == uid
        ? existing.copyWith(username: username)
        : PendingDeletion(
            uid: uid,
            username: username,
            startedAt: (now ?? DateTime.now()).toUtc(),
          );
    await store.write(pending);
    try {
      await backend.markRemote(pending);
    } on Object {
      // The remote marker is optional; local data stays until everything ends.
    }
    return pending;
  }

  /// Cloud data then Auth. Repeatable when called again after a failure.
  Future<void> deleteCloudAndAuth(PendingDeletion pending) async {
    await backend.deleteCloudData(pending);
    await backend.deleteAuthUser();
  }

  Future<PendingDeletion?> resume() async {
    final PendingDeletion? pending = await store.read();
    if (pending == null) return null;
    await deleteCloudAndAuth(pending);
    return pending;
  }

  /// Clears the marker only after local account data is gone.
  Future<void> finish() => store.clear();
}
