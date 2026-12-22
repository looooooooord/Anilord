import 'dart:convert';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/features/notifications/domain/alert_rules.dart';
import 'package:anilord/features/notifications/domain/notification_report.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The baseline and the episodes already announced, read from disk.
class NotificationSeen {
  const NotificationSeen({
    required this.primed,
    required this.keys,
    this.lastRunAt,
  });

  final bool primed;
  final Set<String> keys;
  final DateTime? lastRunAt;
}

/// Persists the baseline and the notified-episode keys.
///
/// Keys are only added after a notification was really posted, so a blocked
/// permission or a failed post never swallows an episode forever.
class NotificationSeenStore {
  NotificationSeenStore(this._preferences);

  static const int maxKeys = 600;

  final SharedPreferences _preferences;

  Future<NotificationSeen> load({bool reload = false}) async {
    if (reload) await _reload(_preferences);
    final List<String> stored =
        _preferences.getStringList(StorageKeys.notificationSeenEpisodes) ??
        const <String>[];
    return NotificationSeen(
      primed: _preferences.getBool(StorageKeys.notificationPrimed) ?? false,
      keys: <String>{...stored},
      lastRunAt: DateTime.tryParse(
        _preferences.getString(StorageKeys.notificationLastRun) ?? '',
      ),
    );
  }

  Future<void> save(NotificationSeen seen) async {
    await _preferences.setStringList(
      StorageKeys.notificationSeenEpisodes,
      pruneKeys(seen.keys, limit: maxKeys),
    );
    await _preferences.setBool(StorageKeys.notificationPrimed, seen.primed);
    final DateTime? last = seen.lastRunAt;
    if (last != null) {
      await _preferences.setString(
        StorageKeys.notificationLastRun,
        last.toIso8601String(),
      );
    }
  }

  Future<void> reset() async {
    await _preferences.remove(StorageKeys.notificationSeenEpisodes);
    await _preferences.remove(StorageKeys.notificationPrimed);
    await _preferences.remove(StorageKeys.notificationLastRun);
  }
}

/// Stores the last-run report shown by the hidden diagnostics page.
class NotificationDiagnosticsStore {
  NotificationDiagnosticsStore(this._preferences);

  final SharedPreferences _preferences;

  NotificationDiagnosticsState load() =>
      NotificationDiagnosticsState.tryParse(
        _preferences.getString(StorageKeys.notificationDiagnostics),
      ) ??
      const NotificationDiagnosticsState();

  Future<NotificationDiagnosticsState> loadFresh({bool reload = false}) async {
    if (reload) await _reload(_preferences);
    return load();
  }

  Future<void> save(NotificationDiagnosticsState state) =>
      _preferences.setString(
        StorageKeys.notificationDiagnostics,
        jsonEncode(state.toJson()),
      );
}

/// Stores whether the periodic task was registered and with which interval.
class NotificationScheduleStore {
  NotificationScheduleStore(this._preferences);

  final SharedPreferences _preferences;

  NotificationScheduleState load() => NotificationScheduleState.tryParse(
    _preferences.getString(StorageKeys.notificationSchedule),
  );

  Future<NotificationScheduleState> loadFresh({bool reload = false}) async {
    if (reload) await _reload(_preferences);
    return load();
  }

  Future<void> save(NotificationScheduleState state) =>
      _preferences.setString(
        StorageKeys.notificationSchedule,
        jsonEncode(state.toJson()),
      );
}

/// Shared preferences cache values per isolate; the foreground app and the
/// background task each hold their own copy. Reloading before a read sees what
/// the other isolate wrote, so keys and inbox rows are never doubled.
Future<void> _reload(SharedPreferences preferences) async {
  try {
    await preferences.reload();
  } on Object {
    // Keep the cached copy when the platform cannot reload.
  }
}
