import 'package:anilord/features/library/domain/watch_progress.dart';

/// The schema version written on every synced document, so a future migration
/// can read old documents without guessing.
const int kSyncSchemaVersion = 1;

/// At most this many writes per batch (the Firestore limit is 500).
const int kSyncBatchLimit = 500;

/// Library and profile writes wait only for the burst to settle.
///
/// It used to be 1.5 s, which is a visible lag on the other device; the write
/// is still coalesced (and compared with what was already sent), so a burst of
/// changes costs one document per title either way.
const Duration kLibraryDebounce = Duration(milliseconds: 300);

/// Progress is written at most once a minute while playing. Pause, an episode
/// change, exit and backgrounding still flush it immediately.
const Duration kProgressMinInterval = Duration(seconds: 5);

/// Statistics follow a short pace, plus the immediate flush on backgrounding.
const Duration kStatsMinInterval = Duration(minutes: 1);

/// Tombstones are kept this long so a removal reaches every device before it
/// is cleaned up.
const Duration kTombstoneTtl = Duration(days: 30);

/// Above this many writes a day, the service widens its batching and only
/// flushes on pause/exit. One account watching all day, with the progress and
/// statistics paces above, stays around a tenth of it.
const int kDailyWriteBudget = 4000;

/// A marker the writer turns into `FieldValue.serverTimestamp()` at write
/// time. It keeps tombstones on server time while the outbox stays plain JSON.
const Map<String, Object?> kServerTimestampMarker = <String, Object?>{
  '__serverTimestamp': true,
};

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
  final WatchProgress newer =
      remote.updatedAt.isAfter(local.updatedAt) ? remote : local;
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
    nextEpisodeNumber:
        newer.nextEpisodeNumber ?? older.nextEpisodeNumber,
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
  if (key.startsWith('auth.')) return false;
  if (key.startsWith('notifications.')) return false;
  if (key.startsWith('downloads.')) return false;
  if (key == 'settings.dataSaverMode') return false;
  if (key.startsWith('sources.')) return false;
  if (key == 'app.updateDismissed') return false;
  // The last tab is a device-level preference, not a shared setting.
  if (key == 'appearance.lastTab') return false;
  if (key == 'appearance.lastTabRestored') return false;
  if (key == 'sync_outbox') return false;
  if (key == 'sync_writes') return false;
  if (key.startsWith('guest.')) return false;
  if (key.startsWith('diagnostics.')) return false;
  if (key.startsWith('explore.')) return false;
  if (key.startsWith('problem_report')) return false;
  return true;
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
    final bool localChanged =
        local.containsKey(key) && baseline[key] != local[key];
    result[key] = localChanged ? local[key] : entry.value;
  }
  return result;
}

/// The settings that changed locally since the last successful push.
Map<String, Object?> changedSettings({
  required Map<String, Object?> local,
  required Map<String, Object?> baseline,
}) {
  final Map<String, Object?> changed = <String, Object?>{};
  for (final MapEntry<String, Object?> entry in local.entries) {
    if (baseline[entry.key] != entry.value) changed[entry.key] = entry.value;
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
