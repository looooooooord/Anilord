import 'package:anilord/core/constants/storage_keys.dart';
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
      _pruneSeenKeys(seen.keys, limit: maxKeys),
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

List<String> _pruneSeenKeys(Iterable<String> keys, {required int limit}) {
  final List<String> list = keys.toList();
  if (list.length <= limit) return list;
  return list.sublist(list.length - limit);
}
