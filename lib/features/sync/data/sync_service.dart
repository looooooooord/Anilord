import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/library_repository.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/sync/data/sync_firestore.dart';
import 'package:anilord/features/sync/domain/sync_mode.dart';
import 'package:anilord/features/sync/domain/sync_rules.dart';
import 'package:anilord/features/sync/domain/sync_usage.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_models.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'package:anilord/features/sync/domain/sync_mode.dart'
    show SyncMode, SyncModeX, SyncStatus, SyncState;
export 'package:anilord/features/sync/domain/sync_usage.dart'
    show CollectionUsage, SyncUsageSnapshot;

/// One collection's line in the hidden diagnostics report.
class SyncCollectionDiagnostics {
  const SyncCollectionDiagnostics({
    required this.name,
    required this.readsSinceStart,
    required this.writesSinceStart,
    required this.readsToday,
    required this.writesToday,
  });

  final String name;
  final int readsSinceStart;
  final int writesSinceStart;
  final int readsToday;
  final int writesToday;
}

/// Cursor age for one collection.
class SyncCursorDiagnostics {
  const SyncCursorDiagnostics({
    required this.collection,
    required this.at,
    required this.lastSyncedAt,
    required this.age,
  });

  final String collection;
  final DateTime? at;
  final DateTime? lastSyncedAt;
  final Duration? age;
}

/// A privacy-safe report for the hidden diagnostics page.
class SyncDiagnostics {
  const SyncDiagnostics({
    required this.dayKey,
    required this.readsToday,
    required this.writesToday,
    required this.collections,
    required this.cursors,
    required this.outboxSize,
    required this.attachedListeners,
    required this.lastFullReadReason,
    required this.safetyValveTriggers,
    required this.throttled,
  });

  final String dayKey;
  final int readsToday;
  final int writesToday;
  final List<SyncCollectionDiagnostics> collections;
  final List<SyncCursorDiagnostics> cursors;
  final int outboxSize;
  final List<String> attachedListeners;
  final String? lastFullReadReason;
  final int safetyValveTriggers;
  final bool throttled;
}

class _Cursor {
  const _Cursor({required this.at, required this.lastSync});

  final DateTime at;
  final DateTime lastSync;

  Map<String, Object?> toJson() => <String, Object?>{
    'at': at.toUtc().toIso8601String(),
    'lastSync': lastSync.toUtc().toIso8601String(),
  };

  static _Cursor? fromJson(Object? value) {
    if (value is! Map) return null;
    final DateTime? at = DateTime.tryParse(value['at'] as String? ?? '');
    final DateTime? last = DateTime.tryParse(
      value['lastSync'] as String? ?? '',
    );
    if (at == null || last == null) return null;
    return _Cursor(at: at.toUtc(), lastSync: last.toUtc());
  }
}

class _ProgressMark {
  const _ProgressMark({required this.changed, required this.urgent});

  final bool changed;
  final bool urgent;
}

/// Keeps the local library, progress, statistics and settings in step with
/// Firestore for a verified, complete account.
///
/// Design in one place:
/// * pulls are cursor queries (`updatedAt >= cursor - small overlap`), with a
///   full collection read only for documented cases (first sync, cursor loss,
///   cursor older than tombstone retention, rare Wi-Fi integrity check, or a
///   cursor-query failure during manual sync);
/// * writes are dirty-driven through a persisted, coalescing outbox (document
///   path plus monotonic local version), batched and never followed by a pull;
/// * all Firestore access goes through [SyncFirestore], which counts reads and
///   writes per collection and feeds the daily safety valve.
class SyncService {
  SyncService({
    required this._firestore,
    required this._library,
    required this._progress,
    required this._preferences,
    this._stats,
    this._onSettingsApplied,
    DateTime Function()? clock,
    this._onWifi,
    this._readLimit = kDailyReadBudget,
    this._writeLimit = kDailyWriteBudget,
    this._deviceNamespace = '',
  }) : _clock = clock ?? DateTime.now {
    _usage = SyncUsage(
      preferences: _preferences,
      clock: _clock,
      readLimit: _readLimit,
      writeLimit: _writeLimit,
      onThrottle: _onThrottleTriggered,
    );
    _access = SyncFirestore(firestore: _firestore, usage: _usage);
  }

  final FirebaseFirestore _firestore;
  final LibraryRepository _library;
  final WatchProgressRepository _progress;
  final SharedPreferences _preferences;
  final WatchStatsRepository? _stats;
  final void Function()? _onSettingsApplied;
  final DateTime Function() _clock;
  final Future<bool> Function()? _onWifi;
  final String _deviceNamespace;
  final int _readLimit;
  final int _writeLimit;
  late final SyncUsage _usage;
  late final SyncFirestore _access;

  /// The old single-status notifier, kept for existing callers.
  final ValueNotifier<SyncStatus> status = ValueNotifier<SyncStatus>(
    SyncStatus.off,
  );

  /// The complete state read by the sync section in Profile.
  final ValueNotifier<SyncState> syncState = ValueNotifier<SyncState>(
    const SyncState(),
  );

  /// How many documents this service has actually committed.
  @visibleForTesting
  int documentsWritten = 0;

  String? _uid;
  SyncMode _mode = SyncMode.off;
  bool _enabled = false;
  bool _verified = true;
  int _generation = 0;
  bool _applyingRemote = false;
  Future<bool>? _syncFuture;
  bool _writeFailed = false;
  bool _writingOutbox = false;
  bool _throttled = false;
  bool _inBackground = false;
  bool _backgroundListenersDetached = false;
  bool _weakConnection = false;
  bool _settingsRemoteKnown = false;
  String? _lastFullReadReason;
  int _localVersion = 0;
  int _outboxAttempts = 0;
  int _listenerRetryAttempt = 0;
  DateTime? _lastProgressPush;
  DateTime? _lastStatsPush;
  DateTime? _lastIntegrityAt;
  String? _lastCleanupDay;

  final Map<String, String> _sentLibrary = <String, String>{};
  final Map<String, String> _sentProgress = <String, String>{};
  final Map<String, String> _sentStats = <String, String>{};
  Map<String, Object?> _settingsBaseline = <String, Object?>{};
  Map<String, Object?> _lastRemoteSettings = <String, Object?>{};
  final Map<String, AnimeRef> _knownLibrary = <String, AnimeRef>{};
  final Map<String, EpisodeRef> _knownProgress = <String, EpisodeRef>{};
  final Map<String, WatchProgress> _lastLocalProgress =
      <String, WatchProgress>{};
  final Map<String, int> _lastPushedProgressPos = <String, int>{};
  final Map<String, bool> _lastPushedProgressWatched = <String, bool>{};
  final Map<String, DailyWatchStats> _statsBaseline =
      <String, DailyWatchStats>{};
  final Map<String, _Cursor> _cursors = <String, _Cursor>{};
  final Map<String, Map<String, DateTime>> _seenTombstones =
      <String, Map<String, DateTime>>{
        'library': <String, DateTime>{},
        'progress': <String, DateTime>{},
      };
  final List<Map<String, Object?>> _outbox = <Map<String, Object?>>[];
  final Set<String> _attachedCollections = <String>{};
  bool _cursorDirty = false;

  StreamSubscription<List<LibraryEntry>>? _localLibrarySub;
  StreamSubscription<List<WatchProgress>>? _localProgressSub;
  StreamSubscription<List<DailyWatchStats>>? _localStatsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _remoteLibrarySub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _remoteProgressSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _remoteStatsSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _remoteSettingsSub;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  Timer? _libraryTimer;
  Timer? _progressTimer;
  Timer? _statsTimer;
  Timer? _settingsDebounceTimer;
  Timer? _settingsCheckTimer;
  Timer? _outboxTimer;
  Timer? _dueTimer;
  Timer? _throttledTimer;
  Timer? _listenerRetryTimer;
  Timer? _cursorPersistTimer;
  Timer? _backgroundDetachTimer;
  Timer? _heartbeatTimer;

  bool get _ready => _enabled && _uid != null && !_mode.isOff && _verified;

  bool get _stretchPushes =>
      _throttled ||
      _weakConnection ||
      (_preferences.getString('settings.dataSaverMode') ?? 'off') != 'off';

  Duration _stretch(Duration interval) =>
      _stretchPushes ? interval * 4 : interval;

  /// Whether writes for the current account are waiting in the outbox.
  bool get hasPendingWrites {
    final String? uid = _uid;
    if (uid == null) return false;
    return _outboxLength(uid) > 0 || syncState.value.pendingChanges > 0;
  }

  // --------------------------------------------------------------- attach

  /// Starts syncing for [uid] in [mode] (or [SyncMode.off] when disabled).
  Future<void> attach(
    String uid, {
    required bool enabled,
    SyncMode? mode,
    bool verified = true,
    bool background = false,
  }) async {
    final SyncMode resolved =
        mode ?? (enabled ? SyncMode.instant : SyncMode.off);
    await detach();
    _uid = uid;
    _mode = resolved;
    _enabled = !resolved.isOff;
    _verified = verified;
    _inBackground = background;
    final int generation = ++_generation;
    await _loadAccountState(uid);
    _usage.refreshDay();
    _throttled = _usage.throttled;
    _setState(
      SyncState(
        status: resolved.isOff
            ? SyncStatus.off
            : (_throttled ? SyncStatus.throttled : SyncStatus.idle),
        mode: resolved,
        lastSyncedAt: _lastSynced(uid),
      ),
    );
    if (resolved.isOff || !verified) return;

    _startLocalListeners(uid, generation);
    unawaited(_startConnectivity(uid, generation));
    _startHeartbeat(uid, generation);
    _startSettingsCheck(uid, generation);

    final bool runNow;
    if (_mode.isInstant) {
      runNow = true;
    } else {
      runNow = _due(uid, _mode);
    }
    if (runNow) {
      await _syncOnce(uid, generation, manual: false);
    } else {
      await _refreshPending(uid, generation);
    }
    if (generation != _generation || !_ready) return;

    if (_mode.isInstant) {
      if (_throttled) {
        _startThrottledTimer(uid, generation);
      } else {
        await _attachRemoteListeners(uid, generation);
      }
    } else {
      _dueTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (generation != _generation || !_ready) return;
        if (_mode.isScheduled && _due(uid, _mode)) {
          unawaited(_syncOnce(uid, generation, manual: false));
        }
      });
    }
  }

  /// Forces one safe synchronisation in any mode. It pulls with the cursor
  /// first and only falls back to a full read when the cursor is missing, has
  /// expired, a rare integrity check is due on Wi-Fi, or the cursor query
  /// fails. In Off mode it leaves no listeners behind.
  Future<bool> syncNow({String? uid}) async {
    final bool wasOff = _uid == null || _mode.isOff || !_enabled;
    final String? target = uid ?? _uid;
    if (target == null || target.isEmpty) return false;
    int generation = _generation;
    if (wasOff) {
      _uid = target;
      _mode = SyncMode.instant;
      _enabled = true;
      _verified = true;
      generation = ++_generation;
      await _loadAccountState(target);
      _usage.refreshDay();
      _throttled = _usage.throttled;
      _access.setAccount(target);
    }
    final bool ok = await _serialized(
      target,
      generation,
      () => _runSync(target, generation, manual: true),
    );
    if (wasOff) {
      final DateTime? last = _lastSynced(target);
      final int pending = _outboxLength(target);
      await detach();
      _setState(
        SyncState(
          status: SyncStatus.off,
          mode: SyncMode.off,
          lastSyncedAt: last,
          pendingChanges: pending,
        ),
      );
    }
    return ok;
  }

  /// App went to the background: flush dirty progress and statistics (and any
  /// other queued item) immediately. Listeners detach after a grace period
  /// and reattach with the stored cursor on return, never with a full read.
  Future<void> onBackground() async {
    if (!_ready) return;
    _inBackground = true;
    await flushProgress();
    await flushStats();
    await flushOutbox();
    final int generation = _generation;
    if (_mode.isInstant && _attachedCollections.isNotEmpty) {
      _backgroundDetachTimer?.cancel();
      _backgroundDetachTimer = Timer(kBackgroundListenerGrace, () {
        if (generation != _generation || !_ready || !_inBackground) return;
        _detachRemoteListeners();
        _backgroundListenersDetached = true;
      });
    }
    unawaited(_maybeCleanupTombstones(_uid!));
  }

  /// App came back to the foreground. It only flushes queued changes and
  /// makes sure the listeners are attached with the stored cursor. It never
  /// reads a collection.
  Future<void> onResume() async {
    _inBackground = false;
    _backgroundDetachTimer?.cancel();
    _backgroundDetachTimer = null;
    if (!_ready) return;
    _usage.refreshDay();
    if (_throttled != _usage.throttled) {
      await _syncThrottleState(_uid!, _generation);
    }
    if (_mode.isInstant &&
        !_throttled &&
        (_backgroundListenersDetached || _attachedCollections.isEmpty)) {
      _backgroundListenersDetached = false;
      await _attachRemoteListeners(_uid!, _generation);
    }
    await flushOutbox();
  }

  @visibleForTesting
  Future<void> tick() async {
    final String? uid = _uid;
    if (uid == null || !_ready) return;
    final int generation = _generation;
    _usage.refreshDay();
    if (_throttled != _usage.throttled) {
      await _syncThrottleState(uid, generation);
    }
    if (_mode.isScheduled && _due(uid, _mode)) {
      unawaited(_syncOnce(uid, generation, manual: false));
    }
    if (_mode.isInstant &&
        !_throttled &&
        !_backgroundListenersDetached &&
        _attachedCollections.isEmpty &&
        _listenerRetryTimer == null) {
      await _attachRemoteListeners(uid, generation);
    }
    if (_inBackground) unawaited(_maybeCleanupTombstones(uid));
  }

  Future<void> detach() async {
    _generation++;
    await _localLibrarySub?.cancel();
    await _localProgressSub?.cancel();
    await _localStatsSub?.cancel();
    await _detachRemoteListeners();
    await _connectivitySub?.cancel();
    for (final Timer? timer in <Timer?>[
      _libraryTimer,
      _progressTimer,
      _statsTimer,
      _settingsDebounceTimer,
      _settingsCheckTimer,
      _outboxTimer,
      _dueTimer,
      _throttledTimer,
      _listenerRetryTimer,
      _cursorPersistTimer,
      _backgroundDetachTimer,
      _heartbeatTimer,
    ]) {
      timer?.cancel();
    }
    _libraryTimer = null;
    _progressTimer = null;
    _statsTimer = null;
    _settingsDebounceTimer = null;
    _settingsCheckTimer = null;
    _outboxTimer = null;
    _dueTimer = null;
    _throttledTimer = null;
    _listenerRetryTimer = null;
    _cursorPersistTimer = null;
    _backgroundDetachTimer = null;
    _heartbeatTimer = null;
    _localLibrarySub = null;
    _localProgressSub = null;
    _localStatsSub = null;
    _connectivitySub = null;
    _remoteLibrarySub = null;
    _remoteProgressSub = null;
    _remoteStatsSub = null;
    _remoteSettingsSub = null;
    if (_uid != null) {
      await _saveOutbox();
      await _persistCursors(force: true);
      _persistKnown();
      _persistSent();
      _persistSettingsBaseline();
      _persistStatsBaseline();
      _persistTombstones();
    }
    _knownLibrary.clear();
    _knownProgress.clear();
    _lastLocalProgress.clear();
    _lastPushedProgressPos.clear();
    _lastPushedProgressWatched.clear();
    _sentLibrary.clear();
    _sentProgress.clear();
    _sentStats.clear();
    _settingsBaseline = <String, Object?>{};
    _lastRemoteSettings = <String, Object?>{};
    _statsBaseline.clear();
    _cursors.clear();
    _outbox.clear();
    _seenTombstones['library']?.clear();
    _seenTombstones['progress']?.clear();
    _attachedCollections.clear();
    _lastProgressPush = null;
    _lastStatsPush = null;
    _applyingRemote = false;
    _writeFailed = false;
    _writingOutbox = false;
    _throttled = false;
    _inBackground = false;
    _backgroundListenersDetached = false;
    _settingsRemoteKnown = false;
    _listenerRetryAttempt = 0;
    _outboxAttempts = 0;
    _cursorDirty = false;
    _syncFuture = null;
    _uid = null;
    _mode = SyncMode.off;
    _enabled = false;
    _verified = true;
    _usage.setAccount(null);
    _access.setAccount(null);
    _setState(const SyncState());
  }

  void _setState(SyncState state) {
    syncState.value = state;
    status.value = state.status;
  }


  // ----------------------------------------------------------- persistence

  String preferencesKey(String prefix, String uid) {
    final String body = prefix.startsWith('sync.')
        ? prefix.substring(5)
        : prefix;
    final String scope = _deviceNamespace.isEmpty ? '' : '$_deviceNamespace.';
    return 'sync.$scope$body.$uid';
  }

  Future<void> _loadAccountState(String uid) async {
    _knownLibrary.clear();
    _knownProgress.clear();
    _lastLocalProgress.clear();
    _lastPushedProgressPos.clear();
    _lastPushedProgressWatched.clear();
    _sentLibrary.clear();
    _sentProgress.clear();
    _sentStats.clear();
    _settingsBaseline = <String, Object?>{};
    _lastRemoteSettings = <String, Object?>{};
    _statsBaseline.clear();
    _cursors.clear();
    _outbox.clear();
    _seenTombstones['library'] = <String, DateTime>{};
    _seenTombstones['progress'] = <String, DateTime>{};
    _cursorDirty = false;
    _settingsRemoteKnown = false;
    _lastIntegrityAt = _parseDate(
      _preferences.getString(preferencesKey('sync.lastIntegrity', uid)),
    );
    _lastFullReadReason = _preferences.getString(
      preferencesKey('sync.lastFullRead', uid),
    );
    _lastCleanupDay = _preferences.getString(
      preferencesKey('sync.lastCleanup', uid),
    );
    _localVersion = _preferences.getInt(preferencesKey('sync.version', uid)) ?? 0;
    _usage.setAccount(uid);
    _access.setAccount(uid);
    _throttled = _usage.throttled;

    final Object? libraryJson = _readJson(
      preferencesKey('sync.known.library', uid),
    );
    if (libraryJson is Map) {
      for (final MapEntry<Object?, Object?> entry in libraryJson.entries) {
        if (entry.value is Map) {
          final AnimeRef ref = AnimeRef.fromJson(
            (entry.value! as Map).cast<String, Object?>(),
          );
          if (ref.key.isNotEmpty) _knownLibrary[entry.key.toString()] = ref;
        }
      }
    }
    final Object? progressJson = _readJson(
      preferencesKey('sync.known.progress', uid),
    );
    if (progressJson is Map) {
      for (final MapEntry<Object?, Object?> entry in progressJson.entries) {
        if (entry.value is Map) {
          _knownProgress[entry.key.toString()] = EpisodeRef.fromJson(
            (entry.value! as Map).cast<String, Object?>(),
          );
        }
      }
    }
    for (final MapEntry<String, Map<String, String>> pair
        in <String, Map<String, String>>{
          'library': _sentLibrary,
          'progress': _sentProgress,
          'stats': _sentStats,
        }.entries) {
      final Object? raw = _readJson(
        preferencesKey('sync.sent.${pair.key}', uid),
      );
      if (raw is Map) {
        for (final MapEntry<Object?, Object?> entry in raw.entries) {
          if (entry.value is String) {
            pair.value[entry.key.toString()] = entry.value! as String;
          }
        }
      }
    }
    final Object? settings = _readJson(preferencesKey('sync.settings', uid));
    if (settings is Map) {
      _settingsBaseline = <String, Object?>{
        for (final MapEntry<Object?, Object?> entry in settings.entries)
          entry.key.toString(): _plainValue(entry.value),
      };
    }
    final Object? stats = _readJson(
      preferencesKey('sync.statsBaseline', uid),
    );
    if (stats is Map) {
      for (final MapEntry<Object?, Object?> entry in stats.entries) {
        if (entry.value is Map) {
          _statsBaseline[entry.key.toString()] = DailyWatchStats.fromJson(
            (entry.value! as Map).cast<String, Object?>(),
          );
        }
      }
    }
    final Object? outboxRaw = _readJson(preferencesKey('sync.outbox', uid));
    if (outboxRaw is List) {
      for (final Object? item in outboxRaw) {
        if (item is Map) {
          _outbox.add(<String, Object?>{
            for (final MapEntry<Object?, Object?> entry in item.entries)
              entry.key.toString(): _plainValue(entry.value),
          });
        }
      }
    }
    for (final String collection in <String>[
      'library',
      'progress',
      'stats',
    ]) {
      final _Cursor? cursor = _Cursor.fromJson(
        _readJson(preferencesKey('sync.cursor.$collection', uid)),
      );
      if (cursor != null) _cursors[collection] = cursor;
    }
    final Object? tombstones = _readJson(
      preferencesKey('sync.tombstones', uid),
    );
    if (tombstones is Map) {
      for (final String collection in <String>['library', 'progress']) {
        final Object? raw = tombstones[collection];
        if (raw is! Map) continue;
        for (final MapEntry<Object?, Object?> entry in raw.entries) {
          final DateTime? at = _parseDate(entry.value);
          if (at != null) {
            _seenTombstones[collection]![entry.key.toString()] = at;
          }
        }
      }
    }
    // Seed the progress comparison map from the local store so the first
    // local emit is compared with what the user already had.
    try {
      _lastLocalProgress.addEntries(<MapEntry<String, WatchProgress>>[
        for (final WatchProgress item
            in await _progress.watchAll().first)
          MapEntry<String, WatchProgress>(item.episodeRef.opaque, item),
      ]);
    } catch (_) {}
  }

  Object? _readJson(String key) {
    final String? raw = _preferences.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } on FormatException {
      return null;
    }
  }

  void _persistMap(String prefix, Map<String, Object?> value) {
    final String? uid = _uid;
    if (uid == null) return;
    unawaited(
      _preferences.setString(
        preferencesKey(prefix, uid),
        jsonEncode(value),
      ),
    );
  }

  void _persistKnown() {
    final String? uid = _uid;
    if (uid == null) return;
    _persistMap('sync.known.library', <String, Object?>{
      for (final MapEntry<String, AnimeRef> entry in _knownLibrary.entries)
        entry.key: entry.value.toJson(),
    });
    _persistMap('sync.known.progress', <String, Object?>{
      for (final MapEntry<String, EpisodeRef> entry in _knownProgress.entries)
        entry.key: entry.value.toJson(),
    });
  }

  void _persistSent() {
    _persistMap('sync.sent.library', _sentLibrary);
    _persistMap('sync.sent.progress', _sentProgress);
    _persistMap('sync.sent.stats', _sentStats);
  }

  void _persistSettingsBaseline() {
    _persistMap('sync.settings', _settingsBaseline);
  }

  void _persistStatsBaseline() {
    final String? uid = _uid;
    if (uid == null) return;
    _persistMap('sync.statsBaseline', <String, Object?>{
      for (final MapEntry<String, DailyWatchStats> entry
          in _statsBaseline.entries)
        entry.key: entry.value.toJson(),
    });
  }

  void _persistTombstones() {
    _persistMap('sync.tombstones', <String, Object?>{
      for (final String collection in <String>['library', 'progress'])
        collection: <String, Object?>{
          for (final MapEntry<String, DateTime> entry
              in _seenTombstones[collection]!.entries)
            entry.key: entry.value.toUtc().toIso8601String(),
        },
    });
  }

  Future<void> _saveOutbox() async {
    final String? uid = _uid;
    if (uid == null) return;
    await _preferences.setString(
      preferencesKey('sync.outbox', uid),
      jsonEncode(_outbox),
    );
  }


  Future<void> _persistCursors({bool force = false}) async {
    if (!_cursorDirty && !force) return;
    final String? uid = _uid;
    if (uid == null) return;
    for (final String collection in <String>[
      'library',
      'progress',
      'stats',
    ]) {
      final _Cursor? cursor = _cursors[collection];
      if (cursor == null) continue;
      await _preferences.setString(
        preferencesKey('sync.cursor.$collection', uid),
        jsonEncode(cursor.toJson()),
      );
    }
    _cursorDirty = false;
  }

  void _markCursorDirty() {
    _cursorDirty = true;
    _cursorPersistTimer?.cancel();
    _cursorPersistTimer = Timer(kCursorPersistDelay, () {
      _cursorPersistTimer = null;
      unawaited(_persistCursors());
    });
  }

  DateTime? _lastSynced(String uid) => _parseDate(
    _preferences.getString(preferencesKey('sync.lastSynced', uid)),
  );

  Future<void> _markSynced(String uid) async {
    final DateTime now = _clock().toUtc();
    await _preferences.setString(
      preferencesKey('sync.lastSynced', uid),
      now.toIso8601String(),
    );
    if (_uid == uid) {
      _setState(
        syncState.value.copyWith(
          status: _throttled ? SyncStatus.throttled : SyncStatus.synced,
          lastSyncedAt: now,
          clearMessage: true,
        ),
      );
    }
  }

  bool _due(String uid, SyncMode mode) {
    final Duration? interval = mode.interval;
    if (interval == null) return true;
    return syncIntervalElapsed(
      lastSyncedAt: _lastSynced(uid),
      interval: interval,
      now: _clock().toUtc(),
    );
  }

  static DateTime? _parseDate(Object? value) => remoteDate(value);

  // -------------------------------------------------------------- helpers

  static String canonical(Object? value) {
    if (value is Map) {
      final List<String> keys =
          value.keys.map((Object? key) => key.toString()).toList()..sort();
      return '{${<String>[for (final String key in keys) '${jsonEncode(key)}:${canonical(value[key])}'].join(',')}}';
    }
    if (value is List) return '[${value.map<Object?>(canonical).join(',')}]';
    return jsonEncode(value);
  }

  static Object? _plainValue(Object? value) {
    if (value is Timestamp) return value.toDate().toUtc().toIso8601String();
    if (value is Map) {
      return value.map<String, Object?>(
        (Object? key, Object? item) =>
            MapEntry<String, Object?>(key.toString(), _plainValue(item)),
      );
    }
    if (value is List) return value.map<Object?>(_plainValue).toList();
    return value;
  }

  static Map<String, Object?> _stringKeyMap(Map<Object?, Object?> raw) =>
      <String, Object?>{
        for (final MapEntry<Object?, Object?> entry in raw.entries)
          entry.key.toString(): _plainValue(entry.value),
      };

  /// The content signature ignores updatedAt: timestamps are server-owned and
  /// must not make identical data look different.
  static String _signature(Map<String, Object?> data) {
    final Map<String, Object?> copy = Map<String, Object?>.from(data)
      ..remove('updatedAt');
    return canonical(copy);
  }

  static String _librarySignature(LibraryEntry entry) => _signature(
    <String, Object?>{...entry.toJson(), 'schemaVersion': kSyncSchemaVersion},
  );

  static String _progressSignature(WatchProgress item) => _signature(
    <String, Object?>{...item.toJson(), 'schemaVersion': kSyncSchemaVersion},
  );

  static String _statsSignature(DailyWatchStats day) => _signature(
    <String, Object?>{...day.toJson(), 'schemaVersion': kSyncSchemaVersion},
  );

  static Map<String, Object?> _withoutUpdatedAt(Map<String, Object?> data) {
    final Map<String, Object?> copy = Map<String, Object?>.from(data)
      ..remove('updatedAt');
    return copy;
  }

  static String _dayKey(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  // ------------------------------------------------------------ outbox

  List<Map<String, Object?>> _outboxEntries(String? collection) {
    if (collection == null) return _outbox;
    return <Map<String, Object?>>[
      for (final Map<String, Object?> item in _outbox)
        if (item['collection'] == collection) item,
    ];
  }

  int _outboxLength(String uid) => _outbox.length;

  bool _hasOutboxEntry(String collection, String id) {
    return _outbox.any(
      (Map<String, Object?> item) =>
          item['collection'] == collection && item['id'] == id,
    );
  }

  /// Marks one document dirty. Repeated edits of the same document coalesce
  /// into one queued write with the newest version and data.
  bool _enqueueDirty(
    String collection,
    String id,
    Map<String, Object?> data,
  ) {
    final String? uid = _uid;
    if (uid == null) return false;
    final int index = _outbox.indexWhere(
      (Map<String, Object?> item) =>
          item['collection'] == collection && item['id'] == id,
    );
    if (index >= 0) {
      final Map<String, Object?> existing = _outbox[index];
      final Object? oldData = existing['data'];
      if (oldData is Map &&
          canonical(oldData) == canonical(data)) {
        return false;
      }
      _outbox.removeAt(index);
    }
    _localVersion++;
    _outbox.add(<String, Object?>{
      'collection': collection,
      'id': id,
      'version': _localVersion,
      'data': data,
    });
    while (_outbox.length > 800) {
      _outbox.removeAt(0);
    }
    unawaited(
      _preferences.setInt(
        preferencesKey('sync.version', uid),
        _localVersion,
      ),
    );
    unawaited(_saveOutbox());
    return true;
  }

  bool _removeOutboxEntry(
    String collection,
    String id, {
    int? version,
  }) {
    final int index = _outbox.indexWhere(
      (Map<String, Object?> item) =>
          item['collection'] == collection && item['id'] == id,
    );
    if (index < 0) return false;
    if (version != null) {
      final int? current = (_outbox[index]['version'] as num?)?.toInt();
      if (current != null && current > version) return false;
    }
    _outbox.removeAt(index);
    return true;
  }

  /// Drops a queued active edit when the local value is back to the last
  /// synced signature.
  void _clearOutboxIfBackToSynced(String collection, String id) {
    final int index = _outbox.indexWhere(
      (Map<String, Object?> item) =>
          item['collection'] == collection && item['id'] == id,
    );
    if (index < 0) return;
    final Object? data = _outbox[index]['data'];
    if (data is Map && data['deleted'] == true) return;
    _outbox.removeAt(index);
    unawaited(_saveOutbox());
  }

  // ------------------------------------------------------ local listeners

  void _startLocalListeners(String uid, int generation) {
    _localLibrarySub = _library.watchAll().listen((List<LibraryEntry> entries) {
      if (generation != _generation || !_ready || _applyingRemote) return;
      final bool changed = _markLibraryFromLocal(entries);
      if (!changed) return;
      _onLocalLibraryChanged(uid, generation);
    });
    _localProgressSub = _progress.watchAll().listen((
      List<WatchProgress> items,
    ) {
      if (generation != _generation || !_ready || _applyingRemote) return;
      final _ProgressMark mark = _markProgressFromLocal(items);
      if (!mark.changed) return;
      _onLocalProgressChanged(uid, generation, mark);
    });
    final WatchStatsRepository? stats = _stats;
    if (stats != null) {
      _localStatsSub = stats.watchDaily().listen((
        List<DailyWatchStats> days,
      ) {
        if (generation != _generation || !_ready || _applyingRemote) return;
        final bool changed = _markStatsFromLocal(days);
        if (!changed) return;
        _onLocalStatsChanged(uid, generation);
      });
    }
  }

  bool _markLibraryFromLocal(List<LibraryEntry> entries) {
    bool changed = false;
    final Set<String> currentIds = <String>{};
    for (final LibraryEntry entry in entries) {
      final String id = entry.animeRef.opaque;
      currentIds.add(id);
      _knownLibrary[id] = entry.animeRef;
      final String signature = _librarySignature(entry);
      if (_sentLibrary[id] == signature) {
        _clearOutboxIfBackToSynced('library', id);
        continue;
      }
      final Map<String, Object?> data = <String, Object?>{
        ..._withoutUpdatedAt(entry.toJson()),
        'schemaVersion': kSyncSchemaVersion,
      };
      if (_enqueueDirty('library', id, data)) changed = true;
    }
    for (final String id in _knownLibrary.keys.toList()) {
      if (currentIds.contains(id)) continue;
      final AnimeRef? ref = _knownLibrary[id];
      if (ref == null) continue;
      final Map<String, Object?> data = <String, Object?>{
        'deleted': true,
        'animeRef': ref.toJson(),
        'schemaVersion': kSyncSchemaVersion,
      };
      if (_enqueueDirty('library', id, data)) changed = true;
    }
    return changed;
  }

  _ProgressMark _markProgressFromLocal(List<WatchProgress> items) {
    bool changed = false;
    bool urgent = false;
    final Set<String> currentIds = <String>{};
    final Map<String, WatchProgress> nextLocal = <String, WatchProgress>{};
    for (final WatchProgress item in items) {
      final String id = item.episodeRef.opaque;
      currentIds.add(id);
      nextLocal[id] = item;
      _knownProgress[id] = item.episodeRef;
      final String signature = _progressSignature(item);
      final WatchProgress? old = _lastLocalProgress[id];
      if (_sentProgress[id] == signature) {
        _clearOutboxIfBackToSynced('progress', id);
        continue;
      }
      if (item.isWatched && (old == null || !old.isWatched)) urgent = true;
      final Map<String, Object?> data = <String, Object?>{
        ..._withoutUpdatedAt(item.toJson()),
        'schemaVersion': kSyncSchemaVersion,
      };
      if (_enqueueDirty('progress', id, data)) changed = true;
    }
    for (final String id in _knownProgress.keys.toList()) {
      if (currentIds.contains(id)) continue;
      final EpisodeRef? ref = _knownProgress[id];
      if (ref == null) continue;
      final Map<String, Object?> data = <String, Object?>{
        'deleted': true,
        'episodeRef': ref.toJson(),
        'schemaVersion': kSyncSchemaVersion,
      };
      if (_enqueueDirty('progress', id, data)) {
        changed = true;
        urgent = true;
      }
    }
    _lastLocalProgress
      ..clear()
      ..addAll(nextLocal);
    return _ProgressMark(changed: changed, urgent: urgent);
  }

  bool _markStatsFromLocal(List<DailyWatchStats> days) {
    bool changed = false;
    for (final DailyWatchStats day in days) {
      final String key = _dayKey(day.date);
      final String signature = _statsSignature(day);
      final DailyWatchStats? baseline = _statsBaseline[key];
      if (baseline != null) {
        if (_statsSignature(baseline) == signature) {
          _sentStats[key] ??= signature;
          _clearOutboxIfBackToSynced('stats', key);
          continue;
        }
      } else if (_sentStats[key] == signature && !_hasOutboxEntry('stats', key)) {
        continue;
      }
      final Map<String, Object?> data = <String, Object?>{
        ..._withoutUpdatedAt(day.toJson()),
        'schemaVersion': kSyncSchemaVersion,
      };
      if (_enqueueDirty('stats', key, data)) changed = true;
    }
    return changed;
  }

  Future<void> _markAllLocalDirty(String uid, int generation) async {
    try {
      final List<LibraryEntry> library = await _library.watchAll().first;
      if (generation == _generation) _markLibraryFromLocal(library);
      final List<WatchProgress> progress = await _progress.watchAll().first;
      if (generation == _generation) _markProgressFromLocal(progress);
      final WatchStatsRepository? stats = _stats;
      if (stats != null) {
        final List<DailyWatchStats> days = await stats.watchDaily().first;
        if (generation == _generation) _markStatsFromLocal(days);
      }
    } catch (_) {}
  }

  void _onLocalLibraryChanged(String uid, int generation) {
    unawaited(_refreshPending(uid, generation));
    if (!_mode.isInstant) return;
    _libraryTimer?.cancel();
    _libraryTimer = Timer(_stretch(kLibraryDebounce), () {
      if (generation == _generation && _ready) {
        unawaited(_pushCollectionDirty(uid, generation, 'library'));
      }
    });
  }

  void _onLocalProgressChanged(
    String uid,
    int generation,
    _ProgressMark mark,
  ) {
    unawaited(_refreshPending(uid, generation));
    if (!_mode.isInstant) return;
    if (mark.urgent) {
      _progressTimer?.cancel();
      _progressTimer = Timer(Duration.zero, () {
        if (generation == _generation && _ready) {
          unawaited(_pushProgressDirty(uid, generation, force: true));
        }
      });
      return;
    }
    final Duration interval = _stretch(kProgressMinInterval);
    final DateTime now = _clock().toUtc();
    final DateTime? last = _lastProgressPush?.toUtc();
    final Duration wait;
    if (last == null) {
      wait = interval;
    } else {
      final DateTime due = last.add(interval);
      wait = due.isAfter(now) ? due.difference(now) : Duration.zero;
    }
    _progressTimer?.cancel();
    _progressTimer = Timer(
      wait + const Duration(milliseconds: 200),
      () {
        if (generation == _generation && _ready) {
          unawaited(_pushProgressDirty(uid, generation, force: false));
        }
      },
    );
  }

  void _onLocalStatsChanged(String uid, int generation) {
    unawaited(_refreshPending(uid, generation));
    if (!_mode.isInstant) return;
    final Duration interval = _stretch(kStatsMinInterval);
    final DateTime now = _clock().toUtc();
    final DateTime? last = _lastStatsPush?.toUtc();
    Duration wait = interval;
    if (last != null) {
      final DateTime due = last.add(interval);
      wait = due.isAfter(now) ? due.difference(now) : Duration.zero;
    }
    _statsTimer?.cancel();
    _statsTimer = Timer(wait + const Duration(milliseconds: 200), () {
      if (generation == _generation && _ready) {
        unawaited(_pushStatsDirty(uid, generation));
      }
    });
  }

  Future<bool> _pushProgressDirty(
    String uid,
    int generation, {
    required bool force,
  }) async {
    if (!_ready || _uid != uid) return false;
    final List<Map<String, Object?>> entries = _outboxEntries('progress');
    if (entries.isEmpty) return true;
    if (!force) {
      bool meaningful = false;
      for (final Map<String, Object?> entry in entries) {
        final Object? rawData = entry['data'];
        if (rawData is! Map) continue;
        if (rawData['deleted'] == true) {
          meaningful = true;
          break;
        }
        final String id = entry['id'] as String? ?? '';
        final int position = (rawData['positionMs'] as num?)?.toInt() ?? 0;
        final bool watched = rawData['isWatched'] == true;
        final int? lastPos = _lastPushedProgressPos[id];
        final bool lastWatched = _lastPushedProgressWatched[id] ?? false;
        if (watched && !lastWatched) {
          meaningful = true;
          break;
        }
        if (lastPos == null
            ? position > 0
            : (position - lastPos).abs() >= kProgressMeaningfulDeltaMs) {
          meaningful = true;
          break;
        }
      }
      if (!meaningful) return true;
    }
    final bool ok = await _serialized(
      uid,
      generation,
      () => _flushOutboxInternal(uid, generation, collections: {'progress'}),
    );
    if (ok) _lastProgressPush = _clock().toUtc();
    return ok;
  }

  Future<bool> _pushStatsDirty(String uid, int generation) async {
    if (!_ready || _uid != uid) return false;
    final bool ok = await _serialized(
      uid,
      generation,
      () => _flushOutboxInternal(uid, generation, collections: {'stats'}),
    );
    if (ok) _lastStatsPush = _clock().toUtc();
    return ok;
  }

  Future<bool> _pushCollectionDirty(
    String uid,
    int generation,
    String collection,
  ) async {
    if (!_ready || _uid != uid) return false;
    return _serialized(
      uid,
      generation,
      () => _flushOutboxInternal(
        uid,
        generation,
        collections: <String>{collection},
      ),
    );
  }

  void _startSettingsCheck(String uid, int generation) {
    _settingsCheckTimer?.cancel();
    _settingsCheckTimer = Timer.periodic(kSettingsLocalCheckInterval, (_) {
      if (generation != _generation || !_ready) return;
      _checkLocalSettings(uid, generation);
    });
    _checkLocalSettings(uid, generation);
  }

  void _checkLocalSettings(String uid, int generation) {
    final Map<String, Object?> local = _localSettings();
    final Map<String, Object?> changed = changedSettings(
      local: local,
      baseline: _settingsBaseline,
    );
    if (changed.isEmpty) return;
    final bool queued = _enqueueDirty('settings', 'app', <String, Object?>{
      'values': local,
      'schemaVersion': kSyncSchemaVersion,
    });
    if (!queued) return;
    unawaited(_refreshPending(uid, generation));
    if (!_mode.isInstant) return;
    _settingsDebounceTimer?.cancel();
    _settingsDebounceTimer = Timer(_stretch(kSettingsDebounce), () {
      if (generation == _generation && _ready) {
        unawaited(_pushSettingsDirty(uid, generation));
      }
    });
  }

  Future<bool> _pushSettingsDirty(String uid, int generation) async {
    if (!_ready || _uid != uid) return false;
    return _serialized(
      uid,
      generation,
      () => _flushOutboxInternal(uid, generation, collections: {'settings'}),
    );
  }

  // ------------------------------------------------------ remote listeners

  Future<void> _attachRemoteListeners(String uid, int generation) async {
    if (_mode != SyncMode.instant || _throttled || !_ready) return;
    if (generation != _generation) return;
    await _detachRemoteListeners();
    if (_mode != SyncMode.instant ||
        _throttled ||
        !_ready ||
        generation != _generation) {
      return;
    }
    for (final String collection in <String>[
      'library',
      'progress',
      'stats',
    ]) {
      final _Cursor? cursor = _cursors[collection];
      if (cursor == null) continue;
      final DateTime since = cursor.at.subtract(kCursorOverlap);
      // ignore: cancel_subscriptions
      final StreamSubscription<QuerySnapshot<Map<String, dynamic>>> sub =
          _access.watchCollection(
            collection,
            since: since,
            onDocs: (List<RemoteDoc> docs) {
              if (generation != _generation ||
                  !_ready ||
                  _mode != SyncMode.instant ||
                  _throttled) {
                return;
              }
              unawaited(
                _onRemoteDocs(uid, generation, collection, docs),
              );
            },
            onError: (Object _) => _handleListenerError(uid, generation),
          );
      _attachedCollections.add(collection);
      switch (collection) {
        case 'library':
          _remoteLibrarySub = sub;
        case 'progress':
          _remoteProgressSub = sub;
        case 'stats':
          _remoteStatsSub = sub;
      }
    }
    _remoteSettingsSub = _access.watchDoc(
      'settings',
      'app',
      onDoc: (RemoteDoc? doc) {
        if (generation != _generation ||
            !_ready ||
            _mode != SyncMode.instant ||
            _throttled) {
          return;
        }
        if (doc == null) return;
        _attachedCollections.add('settings');
        unawaited(_onRemoteSettings(uid, generation, doc.data));
      },
      onError: (Object _) => _handleListenerError(uid, generation),
    );
    _attachedCollections.add('settings');
    _listenerRetryAttempt = 0;
  }

  Future<void> _detachRemoteListeners() async {
    await _remoteLibrarySub?.cancel();
    await _remoteProgressSub?.cancel();
    await _remoteStatsSub?.cancel();
    await _remoteSettingsSub?.cancel();
    _remoteLibrarySub = null;
    _remoteProgressSub = null;
    _remoteStatsSub = null;
    _remoteSettingsSub = null;
    _attachedCollections.clear();
  }

  void _handleListenerError(String uid, int generation) {
    if (generation != _generation || !_ready) return;
    unawaited(_detachRemoteListeners());
    _listenerRetryTimer?.cancel();
    _listenerRetryAttempt = math.min(_listenerRetryAttempt + 1, 6);
    final Duration delay = Duration(
      seconds: math.min(math.pow(2, _listenerRetryAttempt).toInt(), 60),
    );
    _listenerRetryTimer = Timer(delay, () {
      if (generation != _generation ||
          !_ready ||
          _mode != SyncMode.instant ||
          _throttled ||
          _backgroundListenersDetached) {
        return;
      }
      _listenerRetryTimer = null;
      unawaited(_attachRemoteListeners(uid, generation));
    });
  }

  Future<void> _onRemoteDocs(
    String uid,
    int generation,
    String collection,
    List<RemoteDoc> docs,
  ) async {
    if (generation != _generation || !_ready) return;
    while (_writingOutbox && generation == _generation && _ready) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    if (generation != _generation || !_ready) return;
    _applyingRemote = true;
    try {
      switch (collection) {
        case 'library':
          await _applyRemoteLibraryDocs(docs, fullReconcile: false);
        case 'progress':
          await _applyRemoteProgressDocs(docs, fullReconcile: false);
        case 'stats':
          await _applyRemoteStatsDocs(docs);
      }
      _advanceCursorFromDocs(collection, docs);
      _persistKnown();
      _persistSent();
      _persistStatsBaseline();
    } finally {
      _applyingRemote = false;
    }
    await _saveOutbox();
    await _refreshPending(uid, generation);
    if (_outboxEntries('stats').isNotEmpty) {
      _scheduleStatsFlushSoon(uid, generation);
    }
  }

  void _scheduleStatsFlushSoon(String uid, int generation) {
    if (!_mode.isInstant) return;
    _statsTimer?.cancel();
    _statsTimer = Timer(_stretch(kSettingsDebounce), () {
      if (generation == _generation && _ready) {
        unawaited(_pushStatsDirty(uid, generation));
      }
    });
  }

  // -------------------------------------------------------------- cursors

  void _advanceCursorFromDocs(String collection, List<RemoteDoc> docs) {
    DateTime? maxAt;
    for (final RemoteDoc doc in docs) {
      final DateTime? at = doc.updatedAt;
      if (at == null) continue;
      if (maxAt == null || at.isAfter(maxAt)) maxAt = at;
    }
    if (maxAt == null) {
      final _Cursor? current = _cursors[collection];
      if (current != null) {
        _cursors[collection] = _Cursor(
          at: current.at,
          lastSync: _clock().toUtc(),
        );
        _markCursorDirty();
      }
      return;
    }
    final _Cursor? current = _cursors[collection];
    final DateTime at = (current != null && current.at.isAfter(maxAt))
        ? current.at
        : maxAt;
    _cursors[collection] = _Cursor(at: at, lastSync: _clock().toUtc());
    _markCursorDirty();
  }

  void _setCursor(String collection, DateTime at) {
    _cursors[collection] = _Cursor(
      at: at.toUtc(),
      lastSync: _clock().toUtc(),
    );
    _markCursorDirty();
  }

  // ------------------------------------------------------------ main sync

  Future<bool> _serialized(
    String uid,
    int generation,
    Future<bool> Function() action,
  ) {
    final Future<bool>? pending = _syncFuture;
    if (pending != null) {
      return pending.then((_) {
        if (generation != _generation && _uid != uid) return false;
        return _serializedNow(uid, generation, action);
      });
    }
    return _serializedNow(uid, generation, action);
  }

  Future<bool> _serializedNow(
    String uid,
    int generation,
    Future<bool> Function() action,
  ) {
    final Future<bool> future = action();
    _syncFuture = future;
    return future.whenComplete(() {
      if (identical(_syncFuture, future)) _syncFuture = null;
    });
  }

  Future<bool> _syncOnce(
    String uid,
    int generation, {
    required bool manual,
  }) {
    if (generation != _generation || _uid != uid) return Future<bool>.value(false);
    return _serialized(
      uid,
      generation,
      () => _runSync(uid, generation, manual: manual),
    );
  }

  Future<void> _startConnectivity(String uid, int generation) async {
    await _connectivitySub?.cancel();
    try {
      _connectivitySub = Connectivity().onConnectivityChanged.listen((
        List<ConnectivityResult> results,
      ) {
        if (generation != _generation || !_ready) return;
        _weakConnection =
            results.isNotEmpty &&
            !results.contains(ConnectivityResult.wifi) &&
            !results.contains(ConnectivityResult.ethernet);
        if (results.any(
          (ConnectivityResult result) => result != ConnectivityResult.none,
        )) {
          _onConnectivityRestored(uid, generation);
        }
      });
    } on Object {
      _connectivitySub = null;
    }
  }

  void _onConnectivityRestored(String uid, int generation) {
    if (!_ready || generation != _generation) return;
    if (_mode.isInstant) {
      unawaited(
        _serialized(
          uid,
          generation,
          () => _flushOutboxInternal(uid, generation),
        ),
      );
    } else if (_mode.isScheduled && _due(uid, _mode)) {
      unawaited(_syncOnce(uid, generation, manual: false));
    }
  }

  void _startHeartbeat(String uid, int generation) {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (generation != _generation || !_ready) return;
      unawaited(tick());
    });
  }

  Future<bool> _runSync(
    String uid,
    int generation, {
    required bool manual,
  }) async {
    if (generation != _generation || _uid != uid || !_ready) return false;
    _usage.refreshDay();
    if (_throttled != _usage.throttled) {
      await _syncThrottleState(uid, generation);
    }
    _writeFailed = false;
    final SyncState before = syncState.value;
    _setState(
      before.copyWith(
        status: _throttled ? SyncStatus.throttled : SyncStatus.syncing,
        mode: _mode,
        lastSyncedAt: _lastSynced(uid),
        clearMessage: true,
      ),
    );
    try {
      final bool integrityDue = await _integrityCheckDue();
      for (final String collection in <String>[
        'library',
        'progress',
        'stats',
      ]) {
        if (generation != _generation || _uid != uid) return false;
        await _pullCollection(
          collection,
          manual: manual,
          integrityDue: integrityDue,
        );
      }
      if (generation != _generation || _uid != uid) return false;
      await _pullSettings();
      if (generation != _generation || _uid != uid) return false;
      await _markAllLocalDirty(uid, generation);
      await _flushOutboxInternal(uid, generation);
      _persistKnown();
      _persistSent();
      _persistSettingsBaseline();
      _persistStatsBaseline();
      _persistTombstones();
      await _saveOutbox();
      await _persistCursors(force: true);
      await _refreshPending(uid, generation);
      if (_writeFailed || _outbox.isNotEmpty) {
        if (_uid == uid && generation == _generation) {
          _setState(
            syncState.value.copyWith(
              status: _throttled
                  ? SyncStatus.throttled
                  : (_writeFailed ? SyncStatus.error : syncState.value.status),
            ),
          );
        }
        return false;
      }
      await _markSynced(uid);
      _outboxAttempts = 0;
      return true;
    } on Object catch (error) {
      if (generation == _generation || _uid == uid) {
        final bool network = _isNetworkError(error);
        _setState(
          syncState.value.copyWith(
            status: network ? SyncStatus.offline : SyncStatus.error,
            message: error.runtimeType.toString(),
          ),
        );
        await _refreshPending(uid, generation);
        if (network) _scheduleOutboxRetry(uid, generation);
      }
      return false;
    }
  }

  bool _isNetworkError(Object error) {
    if (error is FirebaseException) {
      return error.code == 'unavailable' ||
          error.code == 'deadline-exceeded' ||
          error.code == 'network-request-failed' ||
          error.code == 'cancelled';
    }
    return true;
  }

  // --------------------------------------------------------- pull policy

  Future<bool> _isOnWifi() async {
    if (_onWifi != null) {
      try {
        return await _onWifi();
      } on Object {
        return false;
      }
    }
    try {
      final List<ConnectivityResult> results = await Connectivity()
          .checkConnectivity();
      return results.contains(ConnectivityResult.wifi) ||
          results.contains(ConnectivityResult.ethernet);
    } on Object {
      return false;
    }
  }

  Future<bool> _integrityCheckDue() async {
    final DateTime? last = _lastIntegrityAt;
    if (last == null) return false;
    final DateTime now = _clock().toUtc();
    if (now.difference(last) < kIntegrityCheckInterval) return false;
    return _isOnWifi();
  }

  Future<void> _recordFullRead(String reason) async {
    _lastFullReadReason = reason;
    final String? uid = _uid;
    if (uid != null) {
      unawaited(
        _preferences.setString(
          preferencesKey('sync.lastFullRead', uid),
          reason,
        ),
      );
    }
    _lastIntegrityAt = _clock().toUtc();
    if (uid != null) {
      unawaited(
        _preferences.setString(
          preferencesKey('sync.lastIntegrity', uid),
          _lastIntegrityAt!.toIso8601String(),
        ),
      );
    }
  }

  Future<void> _pullCollection(
    String collection, {
    required bool manual,
    required bool integrityDue,
  }) async {
    final _Cursor? cursor = _cursors[collection];
    final DateTime now = _clock().toUtc();
    final bool expired =
        cursor != null && now.difference(cursor.lastSync) > kTombstoneTtl;
    final bool full = cursor == null || expired || integrityDue;
    final String reason = cursor == null
        ? 'cursorMissing'
        : (expired
              ? 'cursorExpired'
              : (integrityDue ? 'scheduledIntegrity' : 'cursor'));
    if (full) {
      final List<RemoteDoc> docs = await _access.fetchCollection(collection);
      await _recordFullRead(reason);
      await _applyDocs(collection, docs, fullReconcile: cursor != null);
      _setCursor(collection, _maxDocTime(docs) ?? now);
      return;
    }
    try {
      final List<RemoteDoc> docs = await _access.fetchSince(
        collection,
        cursor.at.subtract(kCursorOverlap),
      );
      await _applyDocs(collection, docs, fullReconcile: false);
      _advanceCursorFromDocs(collection, docs);
    } on Object {
      if (!manual) rethrow;
      // Manual «مزامنة الآن»: an integrity check failure recovers with one
      // full reconciliation read.
      final List<RemoteDoc> docs = await _access.fetchCollection(collection);
      await _recordFullRead('integrityRecovery');
      await _applyDocs(collection, docs, fullReconcile: true);
      _setCursor(collection, _maxDocTime(docs) ?? now);
    }
  }

  DateTime? _maxDocTime(List<RemoteDoc> docs) {
    DateTime? max;
    for (final RemoteDoc doc in docs) {
      final DateTime? at = doc.updatedAt;
      if (at == null) continue;
      if (max == null || at.isAfter(max)) max = at;
    }
    return max;
  }

  Future<void> _applyDocs(
    String collection,
    List<RemoteDoc> docs, {
    required bool fullReconcile,
  }) async {
    _applyingRemote = true;
    try {
      switch (collection) {
        case 'library':
          await _applyRemoteLibraryDocs(docs, fullReconcile: fullReconcile);
        case 'progress':
          await _applyRemoteProgressDocs(docs, fullReconcile: fullReconcile);
        case 'stats':
          await _applyRemoteStatsFull(docs);
      }
    } finally {
      _applyingRemote = false;
    }
    _persistKnown();
    _persistSent();
    _persistStatsBaseline();
  }

  // ------------------------------------------------------------- library

  Future<void> _applyRemoteLibraryDocs(
    List<RemoteDoc> docs, {
    required bool fullReconcile,
  }) async {
    final Set<String> remoteIds = <String>{};
    for (final RemoteDoc doc in docs) {
      remoteIds.add(doc.id);
      final Map<String, Object?> raw = doc.data;
      final DateTime? at = doc.updatedAt;
      final AnimeRef? parsed = AnimeRef.parse(doc.id);
      final LibraryEntry? localById = parsed == null
          ? null
          : _library.entry(parsed);
      if (isTombstone(raw)) {
        final AnimeRef? ref =
            localById?.animeRef ??
            _knownLibrary[doc.id] ??
            (raw['animeRef'] is Map
                ? AnimeRef.fromJson(
                    (raw['animeRef']! as Map).cast<String, Object?>(),
                  )
                : null);
        if (ref != null && ref.key.isNotEmpty) {
          final LibraryEntry? existing = _library.entry(ref);
          if (existing != null &&
              (at == null || !existing.updatedAt.isAfter(at))) {
            await _library.remove(ref);
          }
        }
        _recordTombstoneSeen('library', doc.id, at ?? _clock().toUtc());
        if (localById == null ||
            at == null ||
            !localById.updatedAt.isAfter(at)) {
          _knownLibrary.remove(doc.id);
          _sentLibrary.remove(doc.id);
        }
        continue;
      }
      final LibraryEntry remoteEntry;
      try {
        remoteEntry = LibraryEntry.fromJson(raw);
      } catch (_) {
        continue;
      }
      final LibraryEntry? existing = _library.entry(remoteEntry.animeRef);
      if (existing == null && _knownLibrary.containsKey(doc.id)) {
        // A local deletion is waiting for its tombstone.
        continue;
      }
      if (existing == null ||
          (at != null && at.isAfter(existing.updatedAt))) {
        await _library.importRemote(remoteEntry);
        _knownLibrary[doc.id] = remoteEntry.animeRef;
        _sentLibrary[doc.id] = _signature(<String, Object?>{
          ...remoteEntry.toJson(),
          'schemaVersion': kSyncSchemaVersion,
        });
      } else if (_librarySignature(existing) == _signature(raw)) {
        // Remote echo of this device's own write, or identical data.
        _sentLibrary[doc.id] = _librarySignature(existing);
        _knownLibrary[doc.id] = existing.animeRef;
      } else {
        _knownLibrary[doc.id] = existing.animeRef;
      }
    }
    if (fullReconcile) {
      final List<LibraryEntry> localEntries = await _library.watchAll().first;
      for (final LibraryEntry entry in localEntries) {
        final String id = entry.animeRef.opaque;
        if (remoteIds.contains(id)) continue;
        if (_sentLibrary[id] == _librarySignature(entry) &&
            !_hasOutboxEntry('library', id)) {
          // Clean locally and absent remotely: the tombstone expired and was
          // cleaned up. Remove it instead of resurrecting it.
          await _library.remove(entry.animeRef);
          _knownLibrary.remove(id);
          _sentLibrary.remove(id);
        }
      }
    }
  }

  // ------------------------------------------------------------ progress

  Future<void> _applyRemoteProgressDocs(
    List<RemoteDoc> docs, {
    required bool fullReconcile,
  }) async {
    final Set<String> remoteIds = <String>{};
    for (final RemoteDoc doc in docs) {
      remoteIds.add(doc.id);
      final Map<String, Object?> data = doc.data;
      final DateTime? at = doc.updatedAt;
      if (isTombstone(data)) {
        final EpisodeRef? ref = data['episodeRef'] is Map
            ? EpisodeRef.fromJson(
                (data['episodeRef']! as Map).cast<String, Object?>(),
              )
            : _knownProgress[doc.id];
        if (ref != null) {
          final WatchProgress? existing = _progress.progress(ref);
          if (existing != null &&
              (at == null || !existing.updatedAt.isAfter(at))) {
            await _progress.remove(ref);
          }
        }
        _recordTombstoneSeen('progress', doc.id, at ?? _clock().toUtc());
        _knownProgress.remove(doc.id);
        _sentProgress.remove(doc.id);
        continue;
      }
      final WatchProgress remote;
      try {
        remote = WatchProgress.fromJson(data);
      } catch (_) {
        continue;
      }
      final WatchProgress? local = _progress.progress(remote.episodeRef);
      if (local == null) {
        if (_knownProgress.containsKey(doc.id)) continue;
        await _progress.importRemote(remote);
        _knownProgress[doc.id] = remote.episodeRef;
        _sentProgress[doc.id] = _signature(<String, Object?>{
          ...remote.toJson(),
          'schemaVersion': kSyncSchemaVersion,
        });
        continue;
      }
      final WatchProgress merged = mergeProgress(local, remote);
      final bool localChanged =
          merged.positionMs != local.positionMs ||
          merged.isWatched != local.isWatched ||
          merged.updatedAt.isAfter(local.updatedAt);
      if (localChanged) {
        await _progress.importRemote(merged);
      }
      if (_progressSignature(merged) == _signature(data)) {
        _sentProgress[doc.id] = _progressSignature(merged);
      }
      _knownProgress[doc.id] = merged.episodeRef;
    }
    if (fullReconcile) {
      final List<WatchProgress> localItems = await _progress.watchAll().first;
      for (final WatchProgress item in localItems) {
        final String id = item.episodeRef.opaque;
        if (remoteIds.contains(id)) continue;
        if (_sentProgress[id] == _progressSignature(item) &&
            !_hasOutboxEntry('progress', id)) {
          await _progress.remove(item.episodeRef);
          _knownProgress.remove(id);
          _sentProgress.remove(id);
        }
      }
    }
    try {
      _lastLocalProgress
        ..clear()
        ..addEntries(<MapEntry<String, WatchProgress>>[
          for (final WatchProgress item in await _progress.watchAll().first)
            MapEntry<String, WatchProgress>(item.episodeRef.opaque, item),
        ]);
    } catch (_) {}
  }

  // --------------------------------------------------------------- stats

  Future<void> _applyRemoteStatsDocs(List<RemoteDoc> docs) async {
    final WatchStatsRepository? stats = _stats;
    if (stats == null) return;
    final Map<String, DailyWatchStats> local = <String, DailyWatchStats>{
      for (final DailyWatchStats day in await stats.watchDaily().first)
        _dayKey(day.date): day,
    };
    for (final RemoteDoc doc in docs) {
      final Map<String, Object?> raw = doc.data;
      if (raw['deleted'] == true) continue;
      final DailyWatchStats remote;
      try {
        remote = DailyWatchStats.fromJson(raw);
      } catch (_) {
        continue;
      }
      final String key = doc.id.isNotEmpty ? doc.id : _dayKey(remote.date);
      final DailyWatchStats? localDay = local[key];
      final DailyWatchStats localForMerge =
          localDay ??
          DailyWatchStats(date: remote.date, hourSeconds: List<int>.filled(24, 0));
      final DailyWatchStats merged = mergeDailyStats(
        local: localForMerge,
        baseline: _statsBaseline[key],
        remote: remote,
      );
      final String mergedSignature = _statsSignature(merged);
      if (localDay == null || _statsSignature(localDay) != mergedSignature) {
        await stats.importRemote(merged);
        local[key] = merged;
      }
      if (_signature(raw) == mergedSignature) {
        _sentStats[key] = mergedSignature;
        _statsBaseline[key] = merged;
      } else {
        // Cloud holds remote; local now holds remote + local delta.
        _statsBaseline[key] = remote;
        final DailyWatchStats target = local[key] ?? merged;
        _sentStats.remove(key);
        _enqueueDirty('stats', key, <String, Object?>{
          ..._withoutUpdatedAt(target.toJson()),
          'schemaVersion': kSyncSchemaVersion,
        });
      }
    }
  }

  Future<void> _applyRemoteStatsFull(List<RemoteDoc> docs) async {
    final WatchStatsRepository? stats = _stats;
    if (stats == null) return;
    final Map<String, DailyWatchStats> local = <String, DailyWatchStats>{
      for (final DailyWatchStats day in await stats.watchDaily().first)
        _dayKey(day.date): day,
    };
    final Map<String, Map<String, Object?>> remoteRawByKey =
        <String, Map<String, Object?>>{};
    for (final RemoteDoc doc in docs) {
      try {
        final Map<String, Object?> raw = doc.data;
        if (raw['deleted'] == true) continue;
        final DailyWatchStats remote = DailyWatchStats.fromJson(raw);
        final String key = _dayKey(remote.date);
        remoteRawByKey[key] = raw;
      } catch (_) {
        // Skip a malformed day.
      }
    }
    final Set<String> days = <String>{
      ...local.keys,
      ..._statsBaseline.keys,
      ...remoteRawByKey.keys,
    };
    for (final String key in days) {
      final DailyWatchStats? localDay = local[key];
      final Map<String, Object?>? remoteRaw = remoteRawByKey[key];
      final DailyWatchStats? remote = remoteRaw == null
          ? null
          : DailyWatchStats.fromJson(remoteRaw);
      if (localDay == null && remote == null) continue;
      final DateTime date =
          localDay?.date ??
          remote?.date ??
          DateTime.tryParse(key) ??
          _clock();
      final DailyWatchStats localForMerge =
          localDay ?? DailyWatchStats(date: date, hourSeconds: List<int>.filled(24, 0));
      final DailyWatchStats merged = mergeDailyStats(
        local: localForMerge,
        baseline: _statsBaseline[key],
        remote: remote,
      );
      final String mergedSignature = _statsSignature(merged);
      if (localDay == null || _statsSignature(localDay) != mergedSignature) {
        await stats.importRemote(merged);
        local[key] = merged;
      }
      if (remoteRaw == null || _signature(remoteRaw) != mergedSignature) {
        if (remote != null) {
          _statsBaseline[key] = remote;
        } else {
          _statsBaseline.remove(key);
        }
        final DailyWatchStats target = local[key] ?? merged;
        _sentStats.remove(key);
        _enqueueDirty('stats', key, <String, Object?>{
          ..._withoutUpdatedAt(target.toJson()),
          'schemaVersion': kSyncSchemaVersion,
        });
      } else {
        _sentStats[key] = mergedSignature;
        _statsBaseline[key] = merged;
      }
    }
    _sentStats.removeWhere((String id, _) => !days.contains(id));
  }

  // ------------------------------------------------------------ settings

  Map<String, Object?> _localSettings() {
    final Map<String, Object?> values = <String, Object?>{};
    for (final String key in _preferences.getKeys()) {
      if (!isSyncedSettingKey(key)) continue;
      final Object? value = _preferences.get(key);
      if (value != null) {
        values[key] = value is List ? List<Object?>.from(value) : value;
      }
    }
    return values;
  }

  Map<String, Object?> _remoteSettings(Map<String, Object?> data) {
    final Map<String, Object?> remote = <String, Object?>{};
    final Object? values = data['values'];
    if (values is! Map) return remote;
    for (final MapEntry<Object?, Object?> entry in values.entries) {
      final String key = entry.key.toString();
      if (!isSyncedSettingKey(key)) continue;
      remote[key] = _plainValue(entry.value);
    }
    return remote;
  }

  Future<void> _pullSettings() async {
    final RemoteDoc? doc = await _access.fetchDoc('settings', 'app');
    final Map<String, Object?> remote = doc == null
        ? <String, Object?>{}
        : _remoteSettings(doc.data);
    _lastRemoteSettings = remote;
    _settingsRemoteKnown = true;
    await _mergeSettingsAndApply(remote);
  }

  Future<void> _mergeSettingsAndApply(Map<String, Object?> remote) async {
    final Map<String, Object?> local = _localSettings();
    final bool firstMerge = _settingsBaseline.isEmpty && remote.isNotEmpty;
    final Map<String, Object?> merged = firstMerge
        ? <String, Object?>{
            ...remote,
            for (final MapEntry<String, Object?> entry in local.entries)
              if (!remote.containsKey(entry.key)) entry.key: entry.value,
          }
        : mergeSettings(
            local: local,
            baseline: _settingsBaseline,
            remote: remote,
          );
    await _applySettingsToPreferences(local: local, merged: merged);
    if (merged.isNotEmpty && canonical(merged) != canonical(remote)) {
      _enqueueDirty('settings', 'app', <String, Object?>{
        'values': merged,
        'schemaVersion': kSyncSchemaVersion,
      });
    } else {
      _settingsBaseline = merged;
      _persistSettingsBaseline();
    }
  }

  Future<void> _onRemoteSettings(
    String uid,
    int generation,
    Map<String, Object?> data,
  ) async {
    if (!_ready || generation != _generation) return;
    while (_writingOutbox && generation == _generation && _ready) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    if (!_ready || generation != _generation) return;
    final Map<String, Object?> remote = _remoteSettings(data);
    if (remote.isEmpty) return;
    _applyingRemote = true;
    try {
      _lastRemoteSettings = remote;
      _settingsRemoteKnown = true;
      await _mergeSettingsAndApply(remote);
    } finally {
      _applyingRemote = false;
    }
    await _saveOutbox();
    await _refreshPending(uid, generation);
    if (_outboxEntries('settings').isNotEmpty && _mode.isInstant) {
      _settingsDebounceTimer?.cancel();
      _settingsDebounceTimer = Timer(_stretch(kSettingsDebounce), () {
        if (generation == _generation && _ready) {
          unawaited(_pushSettingsDirty(uid, generation));
        }
      });
    }
  }

  Future<void> _applySettingsToPreferences({
    required Map<String, Object?> local,
    required Map<String, Object?> merged,
  }) async {
    bool changed = false;
    for (final MapEntry<String, Object?> entry in merged.entries) {
      if (canonical(local[entry.key]) == canonical(entry.value)) continue;
      await _writePreference(entry.key, entry.value);
      changed = true;
    }
    for (final String key in local.keys) {
      if (merged.containsKey(key)) continue;
      await _preferences.remove(key);
      changed = true;
    }
    if (changed) _onSettingsApplied?.call();
  }

  Future<void> _writePreference(String key, Object? value) async {
    try {
      if (value is bool) {
        await _preferences.setBool(key, value);
      } else if (value is int) {
        await _preferences.setInt(key, value);
      } else if (value is double) {
        await _preferences.setDouble(key, value);
      } else if (value is String) {
        await _preferences.setString(key, value);
      } else if (value is List) {
        await _preferences.setStringList(
          key,
          value.map((Object? item) => item.toString()).toList(),
        );
      }
    } catch (_) {}
  }

  // --------------------------------------------------------------- writes

  Future<bool> _flushOutboxInternal(
    String uid,
    int generation, {
    Set<String>? collections,
  }) async {
    if (generation != _generation || _uid != uid) return false;
    _writingOutbox = true;
    bool ok = true;
    try {
      if (collections == null || collections.contains('library')) {
        if (!await _flushLibrary()) ok = false;
      }
      if (collections == null || collections.contains('progress')) {
        if (!await _flushProgress()) ok = false;
      }
      if (collections == null || collections.contains('stats')) {
        if (!await _flushStats()) ok = false;
      }
      if (collections == null || collections.contains('settings')) {
        if (!await _flushSettings()) ok = false;
      }
      await _saveOutbox();
      await _refreshPending(uid, generation);
    } finally {
      _writingOutbox = false;
    }
    if (ok && _outbox.isEmpty) {
      _outboxAttempts = 0;
      if (_mode.isInstant || _mode.isScheduled) {
        await _markSynced(uid);
      }
    } else if (!ok) {
      _scheduleOutboxRetry(uid, generation);
    }
    return ok;
  }

  Future<bool> _flushLibrary() async {
    final List<Map<String, Object?>> entries = _outboxEntries('library');
    if (entries.isEmpty) return true;
    final Map<String, Map<String, Object?>> docs =
        <String, Map<String, Object?>>{};
    final Map<String, int> versions = <String, int>{};
    for (final Map<String, Object?> entry in entries) {
      final String? id = entry['id'] as String?;
      final Object? data = entry['data'];
      if (id == null || data is! Map) continue;
      docs[id] = _stringKeyMap(data.cast<Object?, Object?>());
      versions[id] = (entry['version'] as num?)?.toInt() ?? 0;
    }
    if (docs.isEmpty) return true;
    final bool ok = await _access.setDocs('library', docs);
    if (!ok) {
      _writeFailed = true;
      return false;
    }
    documentsWritten += docs.length;
    final DateTime now = _clock().toUtc();
    for (final MapEntry<String, Map<String, Object?>> pair in docs.entries) {
      final String id = pair.key;
      final Map<String, Object?> data = pair.value;
      if (data['deleted'] == true) {
        _knownLibrary.remove(id);
        _sentLibrary.remove(id);
        _recordTombstoneSeen('library', id, now);
      } else {
        _sentLibrary[id] = _signature(data);
        if (data['animeRef'] is Map) {
          final AnimeRef ref = AnimeRef.fromJson(
            (data['animeRef']! as Map).cast<String, Object?>(),
          );
          if (ref.key.isNotEmpty) _knownLibrary[id] = ref;
        }
      }
      _removeOutboxEntry('library', id, version: versions[id]);
    }
    _persistKnown();
    _persistSent();
    _persistTombstones();
    return true;
  }

  Future<bool> _flushProgress() async {
    final List<Map<String, Object?>> entries = _outboxEntries('progress');
    if (entries.isEmpty) return true;
    final Map<String, Map<String, Object?>> docs =
        <String, Map<String, Object?>>{};
    final Map<String, int> versions = <String, int>{};
    for (final Map<String, Object?> entry in entries) {
      final String? id = entry['id'] as String?;
      final Object? data = entry['data'];
      if (id == null || data is! Map) continue;
      docs[id] = _stringKeyMap(data.cast<Object?, Object?>());
      versions[id] = (entry['version'] as num?)?.toInt() ?? 0;
    }
    if (docs.isEmpty) return true;
    final bool ok = await _access.setDocs('progress', docs);
    if (!ok) {
      _writeFailed = true;
      return false;
    }
    documentsWritten += docs.length;
    final DateTime now = _clock().toUtc();
    for (final MapEntry<String, Map<String, Object?>> pair in docs.entries) {
      final String id = pair.key;
      final Map<String, Object?> data = pair.value;
      if (data['deleted'] == true) {
        _knownProgress.remove(id);
        _sentProgress.remove(id);
        _recordTombstoneSeen('progress', id, now);
      } else {
        _sentProgress[id] = _signature(data);
        final int position = (data['positionMs'] as num?)?.toInt() ?? 0;
        _lastPushedProgressPos[id] = position;
        _lastPushedProgressWatched[id] = data['isWatched'] == true;
        if (data['episodeRef'] is Map) {
          final EpisodeRef ref = EpisodeRef.fromJson(
            (data['episodeRef']! as Map).cast<String, Object?>(),
          );
          _knownProgress[id] = ref;
        }
      }
      _removeOutboxEntry('progress', id, version: versions[id]);
    }
    _persistKnown();
    _persistSent();
    _persistTombstones();
    return true;
  }

  Future<bool> _flushStats() async {
    final List<Map<String, Object?>> entries = _outboxEntries('stats');
    if (entries.isEmpty) return true;
    bool allOk = true;
    final Map<String, Map<String, Object?>> writes =
        <String, Map<String, Object?>>{};
    final Map<String, DailyWatchStats> mergedByDay = <String, DailyWatchStats>{};
    final Map<String, int> versions = <String, int>{};
    final Map<String, DailyWatchStats?> remoteByDay =
        <String, DailyWatchStats?>{};
    for (final Map<String, Object?> entry in entries) {
      final String? id = entry['id'] as String?;
      final Object? rawData = entry['data'];
      if (id == null || rawData is! Map) continue;
      final DailyWatchStats local;
      try {
        local = DailyWatchStats.fromJson(
          _stringKeyMap(rawData.cast<Object?, Object?>()),
        );
      } catch (_) {
        continue;
      }
      DailyWatchStats? remote;
      Map<String, Object?>? remoteRaw;
      try {
        final RemoteDoc? doc = await _access.fetchDoc('stats', id);
        remoteRaw = doc?.data;
        if (remoteRaw != null) {
          remote = DailyWatchStats.fromJson(remoteRaw);
        }
      } on Object {
        allOk = false;
        continue;
      }
      final DailyWatchStats merged = mergeDailyStats(
        local: local,
        baseline: _statsBaseline[id],
        remote: remote,
      );
      final String mergedSignature = _statsSignature(merged);
      remoteByDay[id] = remote;
      final int version = (entry['version'] as num?)?.toInt() ?? 0;
      if (remoteRaw == null || _signature(remoteRaw) != mergedSignature) {
        writes[id] = <String, Object?>{
          ..._withoutUpdatedAt(merged.toJson()),
          'schemaVersion': kSyncSchemaVersion,
        };
        mergedByDay[id] = merged;
        versions[id] = version;
      } else {
        _statsBaseline[id] = merged;
        _sentStats[id] = mergedSignature;
        _removeOutboxEntry('stats', id, version: version);
      }
    }
    if (writes.isNotEmpty) {
      final bool ok = await _access.setDocs('stats', writes);
      if (ok) {
        documentsWritten += writes.length;
        for (final String id in writes.keys) {
          _statsBaseline[id] = mergedByDay[id]!;
          _sentStats[id] = _statsSignature(mergedByDay[id]!);
          _removeOutboxEntry('stats', id, version: versions[id]);
        }
      } else {
        allOk = false;
        _writeFailed = true;
        for (final String id in writes.keys) {
          final DailyWatchStats? remote = remoteByDay[id];
          if (remote != null) {
            _statsBaseline[id] = remote;
          } else {
            _statsBaseline[id] = DailyWatchStats(
              date: DateTime.tryParse(id) ?? _clock(),
              hourSeconds: List<int>.filled(24, 0),
            );
          }
          _sentStats.remove(id);
        }
      }
    }
    _persistStatsBaseline();
    _persistSent();
    return allOk;
  }

  Future<bool> _flushSettings() async {
    final List<Map<String, Object?>> entries = _outboxEntries('settings');
    if (entries.isEmpty) return true;
    Map<String, Object?> remote;
    if (_settingsRemoteKnown) {
      remote = _lastRemoteSettings;
    } else {
      try {
        final RemoteDoc? doc = await _access.fetchDoc('settings', 'app');
        remote = doc == null
            ? <String, Object?>{}
            : _remoteSettings(doc.data);
        _lastRemoteSettings = remote;
        _settingsRemoteKnown = true;
      } on Object {
        _writeFailed = true;
        return false;
      }
    }
    final Map<String, Object?> local = _localSettings();
    final bool firstMerge = _settingsBaseline.isEmpty && remote.isNotEmpty;
    final Map<String, Object?> merged = firstMerge
        ? <String, Object?>{
            ...remote,
            for (final MapEntry<String, Object?> entry in local.entries)
              if (!remote.containsKey(entry.key)) entry.key: entry.value,
          }
        : mergeSettings(
            local: local,
            baseline: _settingsBaseline,
            remote: remote,
          );
    if (merged.isEmpty || canonical(merged) == canonical(remote)) {
      _settingsBaseline = merged;
      _persistSettingsBaseline();
      for (final Map<String, Object?> entry in entries) {
        _removeOutboxEntry(
          'settings',
          entry['id'] as String? ?? 'app',
          version: (entry['version'] as num?)?.toInt(),
        );
      }
      return true;
    }
    final bool ok = await _access.setDocs('settings', <String, Map<String, Object?>>{
      'app': <String, Object?>{
        'values': merged,
        'schemaVersion': kSyncSchemaVersion,
      },
    });
    if (!ok) {
      _writeFailed = true;
      return false;
    }
    documentsWritten += 1;
    _settingsBaseline = merged;
    _lastRemoteSettings = merged;
    _persistSettingsBaseline();
    for (final Map<String, Object?> entry in entries) {
      _removeOutboxEntry(
        'settings',
        entry['id'] as String? ?? 'app',
        version: (entry['version'] as num?)?.toInt(),
      );
    }
    return true;
  }

  void _scheduleOutboxRetry(String uid, int generation) {
    if (!_ready || generation != _generation || !_mode.isInstant) return;
    _outboxTimer?.cancel();
    _outboxAttempts = math.min(_outboxAttempts + 1, 8);
    final int seconds = math.min(
      math.pow(2, _outboxAttempts).toInt(),
      kOutboxRetryMax.inSeconds,
    );
    _outboxTimer = Timer(Duration(seconds: seconds), () {
      if (generation == _generation && _ready) {
        unawaited(
          _serialized(
            uid,
            generation,
            () => _flushOutboxInternal(uid, generation),
          ),
        );
      }
    });
  }

  Future<void> _refreshPending(String uid, int generation) async {
    if (_uid != uid || generation != _generation) return;
    _setState(syncState.value.copyWith(pendingChanges: _outbox.length));
  }

  // -------------------------------------------------- safety valve

  void _onThrottleTriggered() {
    final String? uid = _uid;
    if (uid == null) return;
    final int generation = _generation;
    unawaited(Future<void>.microtask(() => _syncThrottleState(uid, generation)));
  }

  Future<void> _syncThrottleState(String uid, int generation) async {
    final bool next = _usage.throttled;
    if (_throttled == next) return;
    _throttled = next;
    if (generation != _generation || _uid != uid || !_ready) return;
    if (_throttled) {
      await _detachRemoteListeners();
      _listenerRetryTimer?.cancel();
      _listenerRetryTimer = null;
      _backgroundListenersDetached = false;
      if (_mode.isInstant) _startThrottledTimer(uid, generation);
      _setState(
        syncState.value.copyWith(
          status: SyncStatus.throttled,
          clearMessage: true,
        ),
      );
    } else {
      _throttledTimer?.cancel();
      _throttledTimer = null;
      if (_mode.isInstant && !_backgroundListenersDetached) {
        unawaited(_attachRemoteListeners(uid, generation));
      }
      _setState(
        syncState.value.copyWith(
          status: SyncStatus.synced,
          clearMessage: true,
        ),
      );
    }
  }

  void _startThrottledTimer(String uid, int generation) {
    _throttledTimer?.cancel();
    _throttledTimer = Timer.periodic(_stretch(kThrottledPullInterval), (_) {
      if (generation != _generation || !_ready || !_throttled) return;
      unawaited(_syncOnce(uid, generation, manual: false));
    });
  }

  // -------------------------------------------------------- tombstones

  void _recordTombstoneSeen(String collection, String id, DateTime at) {
    final Map<String, DateTime>? map = _seenTombstones[collection];
    if (map == null) return;
    final DateTime? existing = map[id];
    if (existing == null || at.isAfter(existing)) map[id] = at.toUtc();
  }

  /// Deletes known tombstones older than the retention by document id. It
  /// never queries the collection. Runs at most once per day, on Wi-Fi, in
  /// the background and only when idle; at most [kTombstoneCleanupBatch]
  /// documents per collection per run.
  Future<int> runTombstoneCleanup({
    required bool onWifi,
    bool background = true,
  }) async {
    final String? uid = _uid;
    if (uid == null || !_ready) return 0;
    return _cleanupTombstones(
      uid,
      onWifi: onWifi,
      background: background,
    );
  }

  Future<int> _maybeCleanupTombstones(String uid) async {
    if (!_inBackground) return 0;
    final bool wifi = await _isOnWifi();
    if (!wifi) return 0;
    return _cleanupTombstones(uid, onWifi: true, background: true);
  }

  Future<int> _cleanupTombstones(
    String uid, {
    required bool onWifi,
    required bool background,
  }) async {
    if (!onWifi || !background || !_ready || _uid != uid) return 0;
    if (_outbox.isNotEmpty || _syncFuture != null) return 0;
    final DateTime now = _clock().toUtc();
    final String today =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    if (_lastCleanupDay == today) return 0;
    _lastCleanupDay = today;
    unawaited(
      _preferences.setString(
        preferencesKey('sync.lastCleanup', uid),
        today,
      ),
    );
    final DateTime cutoff = now.subtract(kTombstoneTtl);
    int deletedTotal = 0;
    for (final String collection in <String>['library', 'progress']) {
      final Map<String, DateTime> seen = _seenTombstones[collection]!;
      final List<String> expired = <String>[
        for (final MapEntry<String, DateTime> entry in seen.entries)
          if (entry.value.isBefore(cutoff)) entry.key,
      ];
      if (expired.isEmpty) continue;
      final List<String> limited = expired.take(kTombstoneCleanupBatch).toList();
      final int deleted = await _access.deleteDocs(collection, limited);
      if (deleted > 0) {
        documentsWritten += deleted;
        for (final String id in limited.take(deleted)) {
          seen.remove(id);
        }
        deletedTotal += deleted;
      }
    }
    if (deletedTotal > 0) _persistTombstones();
    return deletedTotal;
  }

  // ------------------------------------------------- functional push APIs

  /// Immediate dirty push on pause, exit and background. It writes only the
  /// dirty progress documents from the outbox; it never pulls.
  Future<void> flushProgress() async {
    final String? uid = _uid;
    if (uid == null || !_ready || _mode.isOff) return;
    final int generation = _generation;
    _progressTimer?.cancel();
    try {
      final bool ok = await _serialized(uid, generation, () async {
        await _markAllLocalDirty(uid, generation);
        return _flushOutboxInternal(uid, generation, collections: {'progress'});
      });
      if (ok) _lastProgressPush = _clock().toUtc();
    } catch (_) {}
  }

  /// Immediate dirty push for statistics (background, exit, account switch).
  Future<void> flushStats() async {
    final String? uid = _uid;
    if (uid == null || !_ready || _mode.isOff) return;
    final int generation = _generation;
    _statsTimer?.cancel();
    try {
      final bool ok = await _serialized(uid, generation, () async {
        await _markAllLocalDirty(uid, generation);
        return _flushOutboxInternal(uid, generation, collections: {'stats'});
      });
      if (ok) _lastStatsPush = _clock().toUtc();
    } catch (_) {}
  }

  /// Flushes every queued document (used on connectivity return, resume and
  /// explicit callers). Never pulls.
  Future<void> flushOutbox() async {
    final String? uid = _uid;
    if (uid == null || !_ready || _mode.isOff) return;
    final int generation = _generation;
    try {
      await _serialized(
        uid,
        generation,
        () => _flushOutboxInternal(uid, generation),
      );
    } catch (_) {}
  }

  // ------------------------------------------------- diagnostics

  SyncDiagnostics diagnostics() {
    final SyncUsageSnapshot usage = _usage.snapshot();
    final List<String> names = <String>{
      ...usage.collections.keys,
      'library',
      'progress',
      'stats',
      'settings',
    }.toList()..sort();
    final DateTime now = _clock().toUtc();
    return SyncDiagnostics(
      dayKey: usage.dayKey,
      readsToday: usage.readsToday,
      writesToday: usage.writesToday,
      collections: <SyncCollectionDiagnostics>[
        for (final String name in names)
          SyncCollectionDiagnostics(
            name: name,
            readsSinceStart: usage.collections[name]?.readsSinceStart ?? 0,
            writesSinceStart: usage.collections[name]?.writesSinceStart ?? 0,
            readsToday: usage.collections[name]?.readsToday ?? 0,
            writesToday: usage.collections[name]?.writesToday ?? 0,
          ),
      ],
      cursors: <SyncCursorDiagnostics>[
        for (final String collection in <String>[
          'library',
          'progress',
          'stats',
        ])
          SyncCursorDiagnostics(
            collection: collection,
            at: _cursors[collection]?.at,
            lastSyncedAt: _cursors[collection]?.lastSync,
            age: _cursors[collection] == null
                ? null
                : now.difference(_cursors[collection]!.lastSync),
          ),
      ],
      outboxSize: _outbox.length,
      attachedListeners: _attachedCollections.toList()..sort(),
      lastFullReadReason: _lastFullReadReason,
      safetyValveTriggers: usage.triggerCount,
      throttled: _throttled,
    );
  }
}
