import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_models.dart';

/// The schema version written on every synced document, so a future migration
/// can read old documents without guessing.
const int kSyncSchemaVersion = 1;

/// At most this many writes per batch (the Firestore limit is 500).
const int kSyncBatchLimit = 500;

/// Library and profile writes wait for the burst to settle.
const Duration kLibraryDebounce = Duration(milliseconds: 1500);

/// Progress may be written at most once a minute while playing; pause, an
/// episode change, exit and backgrounding flush it immediately.
const Duration kProgressMinInterval = Duration(seconds: 60);

/// Statistics move at most every five minutes, plus on backgrounding.
const Duration kStatsMinInterval = Duration(minutes: 5);

/// Kept for source compatibility: «فوري» now uses the same low statistics
/// cadence as the other active modes.
const Duration kStatsInstantInterval = kStatsMinInterval;

/// A settings burst coalesces into one debounced document write.
const Duration kSettingsDebounce = Duration(seconds: 1);

/// Local settings prefs are compared this often; it is a local check only.
const Duration kSettingsLocalCheckInterval = Duration(seconds: 2);

/// A playing position must move at least this much before the interval push.
const int kProgressMeaningfulDeltaMs = 5000;

/// Cursor queries re-read this small window so equal timestamps are not lost.
/// Applying a document twice is idempotent.
const Duration kCursorOverlap = Duration(seconds: 2);

/// Cursor changes are persisted in batches, not once per delivered document.
const Duration kCursorPersistDelay = Duration(seconds: 2);

/// Tombstones are kept this long so a removal reaches every device before it
/// is cleaned up. A device offline longer than this does a full reconciliation.
const Duration kTombstoneTtl = Duration(days: 60);

/// Local tombstones older than the retention are deleted by id at most this
/// often, on Wi-Fi, in the background and only when idle.
const Duration kTombstoneCleanupInterval = Duration(days: 1);
const int kTombstoneCleanupBatch = 50;

/// A full integrity read is allowed at most once every this many days.
const Duration kIntegrityCheckInterval = Duration(days: 7);

/// In throttled (safety-valve) mode pulls are interval-based like a schedule.
const Duration kThrottledPullInterval = Duration(minutes: 15);

/// Listeners detach after this long in the background and reattach with the
/// stored cursor on return (no full read).
const Duration kBackgroundListenerGrace = Duration(minutes: 2);

/// Daily local budget guard. Crossing either threshold switches the rest of
/// the day to throttled sync; a new day returns to the chosen mode.
const int kDailyReadBudget = 3000;
const int kDailyWriteBudget = 4000;

/// A push retry backoff cap for failed outbox flushes.
const Duration kOutboxRetryMax = Duration(minutes: 5);

/// Listener re-attach backoff cap after an error.
const Duration kListenerRetryMax = Duration(minutes: 1);

/// A removal marker: kept instead of hard-deleting, so another device cannot
/// bring the entry back.
Map<String, Object?> tombstone(DateTime at) => <String, Object?>{
  'deleted': true,
  'updatedAt': at.toIso8601String(),
  'schemaVersion': kSyncSchemaVersion,
};

/// Whether a remote document marks a removal.
bool isTombstone(Map<String, Object?> data) => data['deleted'] == true;

/// Whether a tombstone is old enough to be cleaned up.
bool tombstoneExpired(DateTime updatedAt, {DateTime? now}) =>
    (now ?? DateTime.now()).difference(updatedAt) > kTombstoneTtl;

/// Splits a batch into chunks of at most [size].
List<List<T>> chunked<T>(List<T> items, [int size = kSyncBatchLimit]) {
  if (size <= 0) return <List<T>>[items];
  final List<List<T>> chunks = <List<T>>[];
  for (int start = 0; start < items.length; start += size) {
    final int end = (start + size).clamp(0, items.length);
    chunks.add(items.sublist(start, end));
  }
  return chunks;
}

/// The local library leaves on the device must never reappear from another
/// device: every id that was synced before and is gone now becomes a
/// tombstone.
List<String> removedIds(Set<String> previouslySynced, Set<String> current) {
  return previouslySynced
      .where((String id) => !current.contains(id))
      .toList(growable: false);
}

/// Progress keeps the furthest position and OR-merges «watched», so a device
/// that stopped earlier never rewinds another one.
WatchProgress mergeProgress(WatchProgress local, WatchProgress remote) {
  final WatchProgress newer = remote.updatedAt.isAfter(local.updatedAt)
      ? remote
      : local;
  final WatchProgress older = identical(newer, remote) ? local : remote;
  final int position = local.positionMs > remote.positionMs
      ? local.positionMs
      : remote.positionMs;
  return WatchProgress(
    animeRef: newer.animeRef,
    episodeRef: newer.episodeRef,
    episodeNumber: newer.episodeNumber,
    positionMs: position,
    durationMs: newer.durationMs > 0 ? newer.durationMs : older.durationMs,
    isWatched: local.isWatched || remote.isWatched,
    updatedAt: newer.updatedAt,
    animeTitle: newer.animeTitle.isNotEmpty
        ? newer.animeTitle
        : older.animeTitle,
    coverUrl: newer.coverUrl.isNotEmpty ? newer.coverUrl : older.coverUrl,
    nextEpisodeRef: newer.nextEpisodeRef ?? older.nextEpisodeRef,
    nextEpisodeNumber: newer.nextEpisodeNumber ?? older.nextEpisodeNumber,
  );
}

/// Whether a remote progress document changes the local one.
bool progressNeedsImport(WatchProgress local, WatchProgress remote) {
  if (remote.updatedAt.isAfter(local.updatedAt)) return true;
  if (remote.positionMs > local.positionMs) return true;
  if (remote.isWatched && !local.isWatched) return true;
  return false;
}

/// Keys that never leave the device.
///
/// Notifications (centre and settings), every download preference (Wi-Fi
/// only, speed limit, concurrency, gallery visibility, delete-after-watching,
/// auto-download, download notifications), the data-saver mode, the source
/// configuration, the update flag, the local search history, the guest flag
/// and the sync bookkeeping itself.
bool isSyncedSettingKey(String key) {
  // The recent searches are the one Explore key that travels with the
  // account, so every device of the same account offers the same list.
  if (key == kRecentSearchesKey) return true;
  if (key.startsWith('auth.')) return false;
  if (key.startsWith('notifications.')) return false;
  if (key.startsWith('downloads.')) return false;
  if (key == 'settings.dataSaverMode') return false;
  if (key.startsWith('sources.')) return false;
  if (key == 'app.updateDismissed') return false;
  // The first-run setup belongs to this installation, not to the account.
  if (key == 'settings.setupDone') return false;
  // The session scope and the account's password record stay on the device.
  if (key.startsWith('session.')) return false;
  // The last tab is a device-level preference, not a shared setting.
  if (key == 'appearance.lastTab') return false;
  if (key == 'appearance.lastTabRestored') return false;
  // The voice search language belongs to this device's recogniser.
  if (key == 'voice.locale') return false;
  // Every bookkeeping key, including the sync mode of this device, the
  // device id, the outbox and the conflict baselines, stays on the device.
  if (key == 'sync_outbox') return false;
  if (key == 'sync_writes') return false;
  if (key.startsWith('sync.')) return false;
  if (key.startsWith('sync_')) return false;
  if (key.startsWith('guest.')) return false;
  if (key.startsWith('diagnostics.')) return false;
  if (key.startsWith('explore.')) return false;
  if (key.startsWith('problem_report')) return false;
  return true;
}

/// The recent search list, the only Explore key that is shared.
const String kRecentSearchesKey = 'explore.recentSearches';

/// The list keeps the newest ten queries, as the Explore screen does.
const int kRecentSearchesLimit = 10;

List<String> _stringList(Object? value) {
  if (value is! List) return const <String>[];
  return <String>[
    for (final Object? item in value)
      if (item != null && item.toString().trim().isNotEmpty)
        item.toString().trim(),
  ];
}

bool _sameSearches(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (int index = 0; index < a.length; index++) {
    if (a[index] != b[index]) return false;
  }
  return true;
}

/// Joins two recent-search lists: [first] keeps its order, then every query
/// that only [second] has, capped at [kRecentSearchesLimit] and without
/// repeated queries.
List<String> mergeRecentSearches(List<String> first, List<String> second) {
  final List<String> out = <String>[];
  for (final String raw in <String>[...first, ...second]) {
    final String query = raw.trim();
    if (query.isEmpty) continue;
    if (out.any((String item) => item.toLowerCase() == query.toLowerCase())) {
      continue;
    }
    out.add(query);
    if (out.length == kRecentSearchesLimit) break;
  }
  return out;
}

/// The recent searches merge as a list, not as a single value: a search made
/// on another device is added here, and a clear on this device wins.
List<String> _mergeSearchKey({
  required Object? local,
  required Object? baseline,
  required Object? remote,
}) {
  final List<String> localList = _stringList(local);
  final List<String> remoteList = _stringList(remote);
  final List<String> baselineList = _stringList(baseline);
  // A clear is a change too: it must reach the other devices.
  if (localList.isEmpty && baselineList.isNotEmpty) return const <String>[];
  final bool localChanged = !_sameSearches(localList, baselineList);
  // Without a local change the remote list is taken as it is, so a clear on
  // another device also clears this one instead of being merged back.
  if (!localChanged) return remoteList;
  return mergeRecentSearches(localList, remoteList);
}

/// Per-setting merge: a setting the user changed on this device since the last
/// pull wins; every other setting takes the remote value.
Map<String, Object?> mergeSettings({
  required Map<String, Object?> local,
  required Map<String, Object?> baseline,
  required Map<String, Object?> remote,
}) {
  final Map<String, Object?> result = <String, Object?>{};
  for (final MapEntry<String, Object?> entry in remote.entries) {
    final String key = entry.key;
    if (key == kRecentSearchesKey) {
      result[key] = _mergeSearchKey(
        local: local[key],
        baseline: baseline[key],
        remote: entry.value,
      );
      continue;
    }
    // A key this device removed since the baseline stays removed.
    if (!local.containsKey(key) && baseline.containsKey(key)) continue;
    final bool localChanged =
        local.containsKey(key) && baseline[key] != local[key];
    result[key] = localChanged ? local[key] : entry.value;
  }
  // A key that only exists locally is kept; a merge never drops it. A key the
  // remote removed stays removed unless this device changed it locally.
  for (final MapEntry<String, Object?> entry in local.entries) {
    if (remote.containsKey(entry.key)) continue;
    final bool hadBaseline = baseline.containsKey(entry.key);
    final bool localChanged = hadBaseline && baseline[entry.key] != entry.value;
    if (hadBaseline && !localChanged) continue;
    result[entry.key] = entry.value;
  }
  return result;
}

/// Adds two daily statistics snapshots field by field. Used with a per-device
/// delta (local minus its last synced baseline) so remote totals are never
/// double counted.
DailyWatchStats addDailyStats(DailyWatchStats a, DailyWatchStats b) {
  final Map<String, AnimeWatchTime> anime = <String, AnimeWatchTime>{
    for (final MapEntry<String, AnimeWatchTime> entry in a.animeSeconds.entries)
      entry.key: entry.value,
  };
  for (final MapEntry<String, AnimeWatchTime> entry in b.animeSeconds.entries) {
    final AnimeWatchTime? previous = anime[entry.key];
    if (previous == null) {
      anime[entry.key] = entry.value;
    } else {
      anime[entry.key] = previous.copyWith(
        title: entry.value.title.isNotEmpty
            ? entry.value.title
            : previous.title,
        coverUrl: entry.value.coverUrl.isNotEmpty
            ? entry.value.coverUrl
            : previous.coverUrl,
        seconds: previous.seconds + entry.value.seconds,
      );
    }
  }
  final Map<String, int> genres = <String, int>{
    for (final MapEntry<String, int> entry in a.genreSeconds.entries)
      entry.key: entry.value,
  };
  for (final MapEntry<String, int> entry in b.genreSeconds.entries) {
    genres[entry.key] = (genres[entry.key] ?? 0) + entry.value;
  }
  final List<int> hours = List<int>.filled(24, 0);
  for (int i = 0; i < 24; i++) {
    final int first = i < a.hourSeconds.length ? a.hourSeconds[i] : 0;
    final int second = i < b.hourSeconds.length ? b.hourSeconds[i] : 0;
    hours[i] = first + second;
  }
  return DailyWatchStats(
    date: a.date,
    watchedSeconds: a.watchedSeconds + b.watchedSeconds,
    episodes: a.episodes + b.episodes,
    animeSeconds: anime,
    genreSeconds: genres,
    hourSeconds: hours,
  );
}

/// The part of [local] that has not been synced since [baseline], clamped at
/// zero so a reset can never subtract from another device's totals.
DailyWatchStats statsDelta(DailyWatchStats local, DailyWatchStats? baseline) {
  if (baseline == null) return local;
  int nonNegative(int value) => value < 0 ? 0 : value;
  final Map<String, AnimeWatchTime> anime = <String, AnimeWatchTime>{};
  for (final MapEntry<String, AnimeWatchTime> entry
      in local.animeSeconds.entries) {
    final int previous = baseline.animeSeconds[entry.key]?.seconds ?? 0;
    final int seconds = nonNegative(entry.value.seconds - previous);
    if (seconds > 0) {
      anime[entry.key] = entry.value.copyWith(seconds: seconds);
    }
  }
  final Map<String, int> genres = <String, int>{};
  for (final MapEntry<String, int> entry in local.genreSeconds.entries) {
    final int seconds = nonNegative(
      entry.value - (baseline.genreSeconds[entry.key] ?? 0),
    );
    if (seconds > 0) genres[entry.key] = seconds;
  }
  final List<int> hours = List<int>.filled(24, 0);
  for (int i = 0; i < 24; i++) {
    final int current = i < local.hourSeconds.length ? local.hourSeconds[i] : 0;
    final int previous = i < baseline.hourSeconds.length
        ? baseline.hourSeconds[i]
        : 0;
    hours[i] = nonNegative(current - previous);
  }
  return DailyWatchStats(
    date: local.date,
    watchedSeconds: nonNegative(local.watchedSeconds - baseline.watchedSeconds),
    episodes: nonNegative(local.episodes - baseline.episodes),
    animeSeconds: anime,
    genreSeconds: genres,
    hourSeconds: hours,
  );
}

/// Merges a device's daily statistics with the cloud copy without double
/// counting: remote total + the local change since the last baseline.
DailyWatchStats mergeDailyStats({
  required DailyWatchStats local,
  required DailyWatchStats? baseline,
  required DailyWatchStats? remote,
}) {
  final DailyWatchStats delta = statsDelta(local, baseline);
  if (remote == null) return delta;
  return addDailyStats(remote, delta);
}

/// The settings that changed locally since the last successful push.
Map<String, Object?> changedSettings({
  required Map<String, Object?> local,
  required Map<String, Object?> baseline,
}) {
  final Map<String, Object?> changed = <String, Object?>{};
  for (final MapEntry<String, Object?> entry in local.entries) {
    if (!baseline.containsKey(entry.key) ||
        baseline[entry.key] != entry.value) {
      changed[entry.key] = entry.value;
    }
  }
  // A removed key is a change too; null marks the removal.
  for (final String key in baseline.keys) {
    if (!local.containsKey(key)) changed[key] = null;
  }
  return changed;
}

/// The day key of the local write counter.
String writeDayKey(DateTime at) =>
    'sync_writes_${at.toIso8601String().substring(0, 10)}';

/// A local daily write counter. When a day goes over [limit], the service
/// only writes on pause/exit instead of on every change.
class SyncWriteBudget {
  SyncWriteBudget({
    this.limit = kDailyWriteBudget,
    required this.read,
    required this.write,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final int limit;
  final int Function(String key) read;
  final void Function(String key, int value) write;
  final DateTime Function() _clock;

  bool canWrite({int cost = 1}) {
    final int used = read(writeDayKey(_clock()));
    return used + cost <= limit;
  }

  void record({int cost = 1}) {
    final String key = writeDayKey(_clock());
    write(key, read(key) + cost);
  }
}
