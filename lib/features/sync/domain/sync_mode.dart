import 'package:flutter/foundation.dart';

/// How this device talks to the cloud account.
///
/// The mode is a device setting: it is stored only in this device's
/// preferences and never uploaded with the account.
enum SyncMode { off, instant, hourly, sixHours, daily }

extension SyncModeX on SyncMode {
  /// Stable name used in preferences. The enum's built-in name matches these
  /// values, so no separate mapping is needed.
  static SyncMode fromName(String? value) {
    for (final SyncMode mode in SyncMode.values) {
      if (mode.name == value) return mode;
    }
    return SyncMode.instant;
  }

  /// The upload/download interval of a scheduled mode. Instant and off have
  /// no fixed interval.
  Duration? get interval => switch (this) {
    SyncMode.off => null,
    SyncMode.instant => null,
    SyncMode.hourly => const Duration(hours: 1),
    SyncMode.sixHours => const Duration(hours: 6),
    SyncMode.daily => const Duration(hours: 24),
  };

  bool get isInstant => this == SyncMode.instant;
  bool get isScheduled => interval != null;
  bool get isOff => this == SyncMode.off;

  /// Workmanager unique task name; one periodic task serves every scheduled
  /// mode and is updated when the mode changes.
  static const String taskName = 'anilord_sync_periodic';

  /// Shared preferences keys that belong to the device, not the account.
  static const String preferenceKey = 'sync.mode';
  static const String deviceIdKey = 'sync.deviceId';
}

/// Whether a scheduled sync is due at [now] given [lastSyncedAt].
bool syncIntervalElapsed({
  required DateTime? lastSyncedAt,
  required Duration interval,
  DateTime? now,
}) {
  if (lastSyncedAt == null) return true;
  final DateTime current = now ?? DateTime.now().toUtc();
  return !current.toUtc().isBefore(lastSyncedAt.toUtc().add(interval));
}

/// The live sync state shown in the profile page and used by the UI.
@immutable
class SyncState {
  const SyncState({
    this.status = SyncStatus.off,
    this.mode = SyncMode.off,
    this.lastSyncedAt,
    this.pendingChanges = 0,
    this.message,
  });

  final SyncStatus status;
  final SyncMode mode;
  final DateTime? lastSyncedAt;
  final int pendingChanges;

  /// A short technical marker for diagnostics; the UI never shows it raw.
  final String? message;

  SyncState copyWith({
    SyncStatus? status,
    SyncMode? mode,
    DateTime? lastSyncedAt,
    int? pendingChanges,
    String? message,
    bool clearMessage = false,
  }) => SyncState(
    status: status ?? this.status,
    mode: mode ?? this.mode,
    lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    pendingChanges: pendingChanges ?? this.pendingChanges,
    message: clearMessage ? null : (message ?? this.message),
  );
}

/// The public status values. «off» means sync is disabled by mode.
/// [throttled] means the daily safety valve reduced pulls to an interval;
/// changes still queue and push.
enum SyncStatus { off, idle, syncing, synced, offline, error, throttled }
