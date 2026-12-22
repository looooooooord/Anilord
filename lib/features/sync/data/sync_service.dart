import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/library_repository.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/sync/domain/sync_mode.dart';
import 'package:anilord/features/sync/domain/sync_rules.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_models.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'package:anilord/features/sync/domain/sync_mode.dart'
    show SyncMode, SyncModeX, SyncStatus, SyncState;

/// One document write waiting for the network. The server timestamp is added
/// when the write is committed, never stored in the queue.
class _DocWrite {
  const _DocWrite(this.id, this.data);

  final String id;
  final Map<String, Object?> data;

  Map<String, Object?> toJson() => <String, Object?>{'id': id, 'data': data};

  static _DocWrite? fromJson(Object? value) {
    if (value is! Map) return null;
    final Object? id = value['id'];
    final Object? data = value['data'];
    if (id is! String || data is! Map) return null;
    return _DocWrite(id, <String, Object?>{
      for (final MapEntry<Object?, Object?> entry in data.entries)
        entry.key.toString(): entry.value,
    });
  }
}

/// Keeps the local library, progress, statistics and settings in step with
/// Firestore for a verified, complete account.
///
/// The local Hive stores are the source of truth for the UI; this service is
/// the only place that reads or writes the account's cloud documents. Every
/// user document carries a server `updatedAt`; deletions travel as tombstones;
/// writes are batched, throttled, retried with backoff and kept in an outbox
/// scoped to the account so an old account can never write into a new one.
class SyncService {
  SyncService({
    required this._firestore,
    required this._library,
    required this._progress,
    required this._preferences,
    this._stats,
    this._onSettingsApplied,
  }) {
    _budget = SyncWriteBudget(
      read: (String key) => _preferences.getInt(key) ?? 0,
      write: (String key, int value) {
        unawaited(_preferences.setInt(key, value));
      },
    );
  }

  final FirebaseFirestore _firestore;
  final LibraryRepository _library;
  final WatchProgressRepository _progress;
  final SharedPreferences _preferences;
  final WatchStatsRepository? _stats;
  final void Function()? _onSettingsApplied;
  late final SyncWriteBudget _budget;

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
  int _generation = 0;
  bool _applyingRemote = false;
  bool _syncInFlight = false;
  Future<bool>? _syncFuture;
  bool _writeFailed = false;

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
  Timer? _settingsPoll;
  Timer? _outboxTimer;
  Timer? _dueTimer;
  DateTime? _lastProgressPush;
  DateTime? _lastStatsPush;
  int _outboxAttempts = 0;

  final Map<String, String> _sentLibrary = <String, String>{};
  final Map<String, String> _sentProgress = <String, String>{};
  final Map<String, String> _sentStats = <String, String>{};
  Map<String, Object?> _settingsBaseline = <String, Object?>{};

  /// Previously known local/remote ids, persisted per account so a local
  /// deletion that happened while the app was closed still leaves a tombstone.
  final Map<String, AnimeRef> _knownLibrary = <String, AnimeRef>{};
  final Map<String, EpisodeRef> _knownProgress = <String, EpisodeRef>{};

  bool get _ready => _enabled && _uid != null && !_mode.isOff;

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
  }) async {
    final SyncMode resolved =
        mode ?? (enabled ? SyncMode.instant : SyncMode.off);
    await detach();
    _uid = uid;
    _mode = resolved;
    _enabled = !resolved.isOff;
    final int generation = ++_generation;
    await _loadAccountState(uid);
    _setState(
      SyncState(
        status: resolved.isOff ? SyncStatus.off : SyncStatus.idle,
        mode: resolved,
        lastSyncedAt: _lastSynced(uid),
      ),
    );
    if (resolved.isOff) return;

    _startLocalListeners(uid, generation);
    _connectivitySub = Connectivity().onConnectivityChanged.listen((_) {
      if (generation != _generation || !_ready) return;
      if (_mode.isInstant) {
        unawaited(flushOutbox());
      } else if (_due(uid, _mode)) {
        unawaited(_syncOnce(uid, generation));
      }
    });

    bool shouldSyncNow;
    if (_mode.isInstant) {
      shouldSyncNow = true;
    } else {
      final Duration interval = _mode.interval!;
      shouldSyncNow = syncIntervalElapsed(
        lastSyncedAt: _lastSynced(uid),
        interval: interval,
      );
    }

    if (shouldSyncNow) {
      await _syncOnce(uid, generation);
    } else {
      await _refreshPending(uid, generation);
    }

    if (generation != _generation || !_ready) return;

    if (_mode.isInstant) {
      _attachRemoteListeners(uid, generation);
      _settingsPoll = Timer.periodic(const Duration(seconds: 2), (_) {
        if (generation == _generation) unawaited(_pushSettingsNow(uid));
      });
    } else {
      _dueTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (generation != _generation || !_ready) return;
        if (_due(uid, _mode)) {
          unawaited(_syncOnce(uid, generation));
        }
      });
    }
  }

  /// Forces a merge/push/pull in any mode. In Off mode it runs one safe
  /// synchronisation without leaving listeners behind.
  Future<bool> syncNow({String? uid}) async {
    final bool wasOff = _uid == null || _mode.isOff;
    final String? target = uid ?? _uid;
    if (target == null || target.isEmpty) return false;
    final int generation = _generation;
    if (wasOff) {
      _uid = target;
      _mode = SyncMode.instant;
      _enabled = true;
      await _loadAccountState(target);
    }
    final bool ok = await _syncOnce(target, generation);
    if (wasOff) {
      final DateTime? last = _lastSynced(target);
      final int pending = _outboxLength(target);
      await detach();
      // Off keeps the last successful time visible and stops all listeners.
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

  Future<void> detach() async {
    _generation++;
    await _localLibrarySub?.cancel();
    await _localProgressSub?.cancel();
    await _localStatsSub?.cancel();
    await _remoteLibrarySub?.cancel();
    await _remoteProgressSub?.cancel();
    await _remoteStatsSub?.cancel();
    await _remoteSettingsSub?.cancel();
    await _connectivitySub?.cancel();
    for (final Timer? timer in <Timer?>[
      _libraryTimer,
      _progressTimer,
      _statsTimer,
      _settingsPoll,
      _outboxTimer,
      _dueTimer,
    ]) {
      timer?.cancel();
    }
    _libraryTimer = null;
    _progressTimer = null;
    _statsTimer = null;
    _settingsPoll = null;
    _outboxTimer = null;
    _dueTimer = null;
    _localLibrarySub = null;
    _localProgressSub = null;
    _localStatsSub = null;
    _remoteLibrarySub = null;
    _remoteProgressSub = null;
    _remoteStatsSub = null;
    _remoteSettingsSub = null;
    _connectivitySub = null;
    _knownLibrary.clear();
    _knownProgress.clear();
    _sentLibrary.clear();
    _sentProgress.clear();
    _sentStats.clear();
    _settingsBaseline = <String, Object?>{};
    _lastProgressPush = null;
    _lastStatsPush = null;
    _applyingRemote = false;
    _syncInFlight = false;
    _syncFuture = null;
    _uid = null;
    _mode = SyncMode.off;
    _enabled = false;
    _setState(const SyncState());
  }

  void _setState(SyncState state) {
    syncState.value = state;
    status.value = state.status;
  }

  void _setStatus(SyncStatus value) {
    _setState(syncState.value.copyWith(status: value, clearMessage: true));
  }

  // ----------------------------------------------------------- persistence

  Future<void> _loadAccountState(String uid) async {
    _knownLibrary.clear();
    _knownProgress.clear();
    _sentLibrary.clear();
    _sentProgress.clear();
    _sentStats.clear();
    _settingsBaseline = <String, Object?>{};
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
  }

  String preferencesKey(String prefix, String uid) => '$prefix.$uid';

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
      _preferences.setString(preferencesKey(prefix, uid), jsonEncode(value)),
    );
  }

  void _persistKnown() {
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

  DateTime? _lastSynced(String uid) {
    final String? raw = _preferences.getString('sync.lastSynced.$uid');
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }

  Future<void> _markSynced(String uid) async {
    final DateTime now = DateTime.now().toUtc();
    await _preferences.setString('sync.lastSynced.$uid', now.toIso8601String());
    if (_uid == uid) {
      _setState(
        syncState.value.copyWith(
          status: SyncStatus.synced,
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
    );
  }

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

  static Map<String, Object?> _plain(Map<String, dynamic> data) =>
      data.map<String, Object?>(
        (String key, dynamic value) =>
            MapEntry<String, Object?>(key, _plainValue(value)),
      );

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

  static DateTime? _date(Object? value) {
    if (value is Timestamp) return value.toDate().toUtc();
    if (value is String) return DateTime.tryParse(value)?.toUtc();
    if (value is Map) {
      final int? seconds = (value['seconds'] as num?)?.toInt();
      if (seconds != null) {
        return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
      }
    }
    return null;
  }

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

  // ------------------------------------------------------ local listeners

  void _startLocalListeners(String uid, int generation) {
    _localLibrarySub = _library.watchAll().listen((_) {
      if (generation != _generation || !_ready) return;
      _libraryTimer?.cancel();
      if (_mode.isInstant) {
        _libraryTimer = Timer(kLibraryDebounce, () {
          if (generation == _generation && _ready) {
            unawaited(_syncOnce(uid, generation));
          }
        });
      } else {
        unawaited(_refreshPending(uid, generation));
      }
    });
    _localProgressSub = _progress.watchAll().listen((_) {
      if (generation != _generation || !_ready) return;
      if (_applyingRemote) return;
      if (!_mode.isInstant) {
        unawaited(_refreshPending(uid, generation));
        return;
      }
      if (_budgetExceeded) return;
      final DateTime now = DateTime.now();
      final DateTime? last = _lastProgressPush;
      final Duration wait = last == null
          ? Duration.zero
          : kProgressMinInterval - now.difference(last);
      _progressTimer?.cancel();
      _progressTimer = Timer(
        wait.isNegative ? Duration.zero : wait + const Duration(seconds: 1),
        () {
          if (generation == _generation && _ready) {
            unawaited(_pushProgressNow(uid));
          }
        },
      );
    });
    if (_stats != null) {
      _localStatsSub = _stats.watchDaily().listen((_) {
        if (generation != _generation || !_ready) return;
        if (_applyingRemote) return;
        if (!_mode.isInstant) {
          unawaited(_refreshPending(uid, generation));
          return;
        }
        if (_budgetExceeded) return;
        final DateTime now = DateTime.now();
        final DateTime? last = _lastStatsPush;
        final Duration spacing = _mode.isInstant
            ? kStatsInstantInterval
            : kStatsMinInterval;
        final Duration wait = last == null
            ? Duration.zero
            : spacing - now.difference(last);
        _statsTimer?.cancel();
        _statsTimer = Timer(
          wait.isNegative ? Duration.zero : wait + const Duration(seconds: 1),
          () {
            if (generation == _generation && _ready) {
              unawaited(_pushStatsNow(uid));
            }
          },
        );
      });
    }
  }

  // ------------------------------------------------------ remote helpers

  void _attachRemoteListeners(String uid, int generation) {
    _remoteLibrarySub = _firestore
        .collection('users/$uid/library')
        .snapshots()
        .listen((QuerySnapshot<Map<String, dynamic>> snap) {
          if (generation != _generation || !_ready || !_mode.isInstant) {
            return;
          }
          unawaited(_onRemoteLibrary(uid, snap, generation));
        }, onError: (_) {});
    _remoteProgressSub = _firestore
        .collection('users/$uid/progress')
        .snapshots()
        .listen((QuerySnapshot<Map<String, dynamic>> snap) {
          if (generation != _generation || !_ready || !_mode.isInstant) {
            return;
          }
          unawaited(_onRemoteProgress(uid, snap, generation));
        }, onError: (_) {});
    _remoteStatsSub = _firestore
        .collection('users/$uid/stats')
        .snapshots()
        .listen((QuerySnapshot<Map<String, dynamic>> snap) {
          if (generation != _generation || !_ready || !_mode.isInstant) {
            return;
          }
          unawaited(_onRemoteStats(uid, snap, generation));
        }, onError: (_) {});
    _remoteSettingsSub = _firestore
        .collection('users/$uid/settings')
        .doc('app')
        .snapshots()
        .listen((DocumentSnapshot<Map<String, dynamic>> snap) {
          if (generation != _generation || !_ready || !_mode.isInstant) {
            return;
          }
          unawaited(_onRemoteSettings(uid, snap, generation));
        }, onError: (_) {});
  }

  // ------------------------------------------------------------ main sync

  Future<bool> _syncOnce(String uid, int generation) {
    final Future<bool>? pending = _syncFuture;
    if (pending != null && _syncInFlight) return pending;
    final Future<bool> future = _runSyncOnce(uid, generation);
    _syncFuture = future;
    return future.whenComplete(() {
      if (identical(_syncFuture, future)) {
        _syncFuture = null;
        _syncInFlight = false;
      }
    });
  }

  Future<bool> _runSyncOnce(String uid, int generation) async {
    if (generation != _generation && _uid != uid) return false;
    _syncInFlight = true;
    _writeFailed = false;
    final SyncState before = syncState.value;
    _setState(
      before.copyWith(
        status: SyncStatus.syncing,
        mode: _mode,
        lastSyncedAt: _lastSynced(uid),
        clearMessage: true,
      ),
    );
    try {
      await _syncLibrary(uid, generation);
      if (generation != _generation && _uid != uid) return false;
      await _syncProgress(uid, generation);
      if (generation != _generation && _uid != uid) return false;
      await _syncStats(uid, generation);
      if (generation != _generation && _uid != uid) return false;
      await _syncSettings(uid, generation);
      if (generation != _generation && _uid != uid) return false;
      await _flushOutboxInternal(uid, generation);
      _persistKnown();
      _persistSent();
      _persistSettingsBaseline();
      await _refreshPending(uid, generation);
      if (_writeFailed || _outboxLength(uid) > 0) {
        if (_uid == uid && generation == _generation) {
          _setState(
            syncState.value.copyWith(
              status: syncState.value.status == SyncStatus.syncing
                  ? SyncStatus.error
                  : syncState.value.status,
            ),
          );
        }
        return false;
      }
      await _markSynced(uid);
      _outboxAttempts = 0;
      unawaited(_cleanupTombstones(uid));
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

  // ------------------------------------------------------------- library

  Future<void> _syncLibrary(String uid, int generation) async {
    final List<LibraryEntry> localEntries = await _library.watchAll().first;
    final Map<String, LibraryEntry> local = <String, LibraryEntry>{
      for (final LibraryEntry entry in localEntries)
        entry.animeRef.opaque: entry,
    };
    final QuerySnapshot<Map<String, dynamic>> remoteSnap = await _firestore
        .collection('users/$uid/library')
        .get();
    final Map<String, Map<String, Object?>> remoteData =
        <String, Map<String, Object?>>{};
    final Map<String, DateTime?> remoteAt = <String, DateTime?>{};
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in remoteSnap.docs) {
      final Map<String, Object?> data = _plain(doc.data());
      remoteData[doc.id] = data;
      remoteAt[doc.id] = _date(doc.data()['updatedAt']);
    }

    // Apply remote newer documents and tombstones before pushing local ones.
    for (final MapEntry<String, Map<String, Object?>> entry
        in remoteData.entries) {
      final String id = entry.key;
      final Map<String, Object?> data = entry.value;
      if (isTombstone(data)) {
        final LibraryEntry? localEntry = local[id];
        final DateTime? at = remoteAt[id];
        if (localEntry != null &&
            (at == null || !localEntry.updatedAt.isAfter(at))) {
          await _library.remove(localEntry.animeRef);
          local.remove(id);
        }
        if (localEntry == null ||
            at == null ||
            !localEntry.updatedAt.isAfter(at)) {
          _knownLibrary.remove(id);
          _sentLibrary.remove(id);
        }
        continue;
      }
      final LibraryEntry remoteEntry;
      try {
        remoteEntry = LibraryEntry.fromJson(data);
      } catch (_) {
        continue;
      }
      final LibraryEntry? localEntry = local[id];
      final DateTime? at = remoteAt[id];
      // A local deletion that is waiting for its tombstone must not be
      // resurrected by the old live document still on the server.
      if (localEntry == null && _knownLibrary.containsKey(id)) {
        continue;
      }
      final bool remoteNewer =
          at != null &&
          (localEntry == null || at.isAfter(localEntry.updatedAt));
      if (localEntry == null || remoteNewer) {
        await _library.importRemote(remoteEntry);
        local[id] = remoteEntry;
        _knownLibrary[id] = remoteEntry.animeRef;
        _sentLibrary[id] = _signature(<String, Object?>{
          ...remoteEntry.toJson(),
          'schemaVersion': kSyncSchemaVersion,
        });
      } else if (_librarySignature(localEntry) == _signature(data)) {
        _sentLibrary[id] = _librarySignature(localEntry);
      }
      _knownLibrary[id] = remoteEntry.animeRef;
    }

    // Every local entry that exists now is known.
    for (final MapEntry<String, LibraryEntry> entry in local.entries) {
      _knownLibrary[entry.key] = entry.value.animeRef;
    }

    final List<_DocWrite> writes = <_DocWrite>[];
    for (final MapEntry<String, LibraryEntry> entry in local.entries) {
      final String signature = _librarySignature(entry.value);
      if (_sentLibrary[entry.key] == signature) continue;
      writes.add(
        _DocWrite(entry.key, <String, Object?>{
          ..._withoutUpdatedAt(entry.value.toJson()),
          'schemaVersion': kSyncSchemaVersion,
        }),
      );
    }
    // Local entries that disappeared since the last sync become tombstones.
    final List<String> removed = <String>[
      for (final String id in _knownLibrary.keys.toList())
        if (!local.containsKey(id)) id,
    ];
    for (final String id in removed) {
      final AnimeRef? ref = _knownLibrary[id];
      if (ref == null) continue;
      writes.add(
        _DocWrite(id, <String, Object?>{
          'deleted': true,
          'animeRef': ref.toJson(),
          'schemaVersion': kSyncSchemaVersion,
        }),
      );
    }
    if (writes.isEmpty) return;
    final bool sent = await _writeAll(uid, 'library', writes);
    if (!sent) return;
    for (final _DocWrite write in writes) {
      if (write.data['deleted'] == true) {
        _knownLibrary.remove(write.id);
        _sentLibrary.remove(write.id);
      } else {
        final LibraryEntry? entry = local[write.id];
        if (entry != null) {
          _knownLibrary[write.id] = entry.animeRef;
          _sentLibrary[write.id] = _librarySignature(entry);
        }
      }
    }
    _persistKnown();
    _persistSent();
    if (generation != 0) await _refreshPending(uid, generation);
  }

  Future<void> _onRemoteLibrary(
    String uid,
    QuerySnapshot<Map<String, dynamic>> snap,
    int generation,
  ) async {
    if (!_ready || generation != _generation) return;
    _applyingRemote = true;
    try {
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
        final Map<String, Object?> rawData = _plain(doc.data());
        final LibraryEntry? local = _library.entry(
          AnimeRef.parse(doc.id) ??
              (_knownLibrary[doc.id] ?? const AnimeRef(sourceId: '', key: '')),
        );
        final DateTime? at = _date(doc.data()['updatedAt']);
        if (isTombstone(rawData)) {
          final AnimeRef? ref =
              local?.animeRef ??
              _knownLibrary[doc.id] ??
              (rawData['animeRef'] is Map
                  ? AnimeRef.fromJson(
                      (rawData['animeRef']! as Map).cast<String, Object?>(),
                    )
                  : null);
          if (ref != null && ref.key.isNotEmpty) {
            final LibraryEntry? existing = _library.entry(ref);
            if (existing != null &&
                (at == null || !existing.updatedAt.isAfter(at))) {
              await _library.remove(ref);
            }
          }
          if (local == null || at == null || !local.updatedAt.isAfter(at)) {
            _knownLibrary.remove(doc.id);
          }
          _sentLibrary.remove(doc.id);
          continue;
        }
        final LibraryEntry remoteEntry;
        try {
          remoteEntry = LibraryEntry.fromJson(rawData);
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
        } else if (_librarySignature(existing) == _signature(rawData)) {
          _sentLibrary[doc.id] = _librarySignature(existing);
          _knownLibrary[doc.id] = existing.animeRef;
        }
      }
      _persistKnown();
      _persistSent();
    } finally {
      _applyingRemote = false;
    }
    await _refreshPending(uid, generation);
  }

  // ------------------------------------------------------------ progress

  Future<void> _syncProgress(String uid, int generation) async {
    final List<WatchProgress> localList = await _progress.watchAll().first;
    final Map<String, WatchProgress> local = <String, WatchProgress>{
      for (final WatchProgress item in localList) item.episodeRef.opaque: item,
    };
    final QuerySnapshot<Map<String, dynamic>> remoteSnap = await _firestore
        .collection('users/$uid/progress')
        .get();
    final Map<String, Map<String, Object?>> remoteData =
        <String, Map<String, Object?>>{};
    final Map<String, DateTime?> remoteAt = <String, DateTime?>{};
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in remoteSnap.docs) {
      remoteData[doc.id] = _plain(doc.data());
      remoteAt[doc.id] = _date(doc.data()['updatedAt']);
    }

    for (final MapEntry<String, Map<String, Object?>> entry
        in remoteData.entries) {
      final String id = entry.key;
      final Map<String, Object?> data = entry.value;
      final DateTime? at = remoteAt[id];
      if (isTombstone(data)) {
        final WatchProgress? localItem = local[id];
        if (localItem != null &&
            (at == null || !localItem.updatedAt.isAfter(at))) {
          await _progress.remove(localItem.episodeRef);
          local.remove(id);
        }
        if (localItem == null ||
            at == null ||
            !localItem.updatedAt.isAfter(at)) {
          _knownProgress.remove(id);
          _sentProgress.remove(id);
        }
        continue;
      }
      final WatchProgress remote;
      try {
        remote = WatchProgress.fromJson(data);
      } catch (_) {
        continue;
      }
      final WatchProgress? localItem = local[id];
      if (localItem == null && _knownProgress.containsKey(id)) {
        continue;
      }
      if (localItem == null) {
        await _progress.importRemote(remote);
        local[id] = remote;
        _knownProgress[id] = remote.episodeRef;
        _sentProgress[id] = _signature(<String, Object?>{
          ...remote.toJson(),
          'schemaVersion': kSyncSchemaVersion,
        });
        continue;
      }
      _knownProgress[id] = localItem.episodeRef;
      final WatchProgress merged = mergeProgress(localItem, remote);
      if (progressNeedsImport(localItem, remote) ||
          merged.positionMs != localItem.positionMs ||
          merged.isWatched != localItem.isWatched ||
          merged.updatedAt.isAfter(localItem.updatedAt)) {
        await _progress.importRemote(merged);
        local[id] = merged;
      }
      if (_progressSignature(merged) == _signature(data)) {
        _sentProgress[id] = _progressSignature(merged);
      }
    }
    for (final MapEntry<String, WatchProgress> entry in local.entries) {
      _knownProgress[entry.key] = entry.value.episodeRef;
    }

    final List<_DocWrite> writes = <_DocWrite>[];
    for (final MapEntry<String, WatchProgress> entry in local.entries) {
      final String signature = _progressSignature(entry.value);
      if (_sentProgress[entry.key] == signature) continue;
      writes.add(
        _DocWrite(entry.key, <String, Object?>{
          ..._withoutUpdatedAt(entry.value.toJson()),
          'schemaVersion': kSyncSchemaVersion,
        }),
      );
    }
    final List<String> removed = <String>[
      for (final String id in _knownProgress.keys.toList())
        if (!local.containsKey(id)) id,
    ];
    for (final String id in removed) {
      final EpisodeRef? ref = _knownProgress[id];
      if (ref == null) continue;
      writes.add(
        _DocWrite(id, <String, Object?>{
          'deleted': true,
          'episodeRef': ref.toJson(),
          'schemaVersion': kSyncSchemaVersion,
        }),
      );
    }
    if (writes.isEmpty) return;
    final bool sent = await _writeAll(uid, 'progress', writes);
    _lastProgressPush = DateTime.now();
    if (!sent) return;
    for (final _DocWrite write in writes) {
      if (write.data['deleted'] == true) {
        _knownProgress.remove(write.id);
        _sentProgress.remove(write.id);
      } else {
        final WatchProgress? item = local[write.id];
        if (item != null) {
          _knownProgress[write.id] = item.episodeRef;
          _sentProgress[write.id] = _progressSignature(item);
        }
      }
    }
    _persistKnown();
    _persistSent();
    if (generation != 0) await _refreshPending(uid, generation);
  }

  Future<void> _onRemoteProgress(
    String uid,
    QuerySnapshot<Map<String, dynamic>> snap,
    int generation,
  ) async {
    if (!_ready || generation != _generation) return;
    _applyingRemote = true;
    try {
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
        final Map<String, Object?> data = _plain(doc.data());
        final DateTime? at = _date(doc.data()['updatedAt']);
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
          await _progress.importRemote(remote);
          _knownProgress[doc.id] = remote.episodeRef;
          _sentProgress[doc.id] = _signature(<String, Object?>{
            ...remote.toJson(),
            'schemaVersion': kSyncSchemaVersion,
          });
        } else {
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
      }
      _persistKnown();
      _persistSent();
    } finally {
      _applyingRemote = false;
    }
    await _refreshPending(uid, generation);
  }

  // --------------------------------------------------------------- stats

  Future<Map<String, DailyWatchStats>> _loadStatsBaseline(String uid) async {
    final Map<String, DailyWatchStats> baseline = <String, DailyWatchStats>{};
    final Object? raw = _readJson('sync.statsBaseline.$uid');
    if (raw is Map) {
      for (final MapEntry<Object?, Object?> entry in raw.entries) {
        if (entry.value is Map) {
          baseline[entry.key.toString()] = DailyWatchStats.fromJson(
            (entry.value! as Map).cast<String, Object?>(),
          );
        }
      }
    }
    return baseline;
  }

  Future<void> _persistStatsBaseline(
    String uid,
    Map<String, DailyWatchStats> baseline,
  ) async {
    await _preferences.setString(
      'sync.statsBaseline.$uid',
      jsonEncode(<String, Object?>{
        for (final MapEntry<String, DailyWatchStats> entry in baseline.entries)
          entry.key: entry.value.toJson(),
      }),
    );
  }

  Future<void> _syncStats(String uid, int generation) async {
    final WatchStatsRepository? stats = _stats;
    if (stats == null) return;
    final Map<String, DailyWatchStats> local = <String, DailyWatchStats>{
      for (final DailyWatchStats day in await stats.watchDaily().first)
        _dayKey(day.date): day,
    };
    final Map<String, DailyWatchStats> baseline = await _loadStatsBaseline(uid);
    final QuerySnapshot<Map<String, dynamic>> remoteSnap = await _firestore
        .collection('users/$uid/stats')
        .get();
    final Map<String, Map<String, Object?>> remoteData =
        <String, Map<String, Object?>>{};
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in remoteSnap.docs) {
      remoteData[doc.id] = _plain(doc.data());
    }
    final Set<String> days = <String>{
      ...local.keys,
      ...baseline.keys,
      ...remoteData.keys,
    };
    final Map<String, DailyWatchStats> nextBaseline =
        <String, DailyWatchStats>{};
    final Map<String, DailyWatchStats> pendingMerged =
        <String, DailyWatchStats>{};
    final List<_DocWrite> writes = <_DocWrite>[];
    // The import writes back into the repository, which emits; without this
    // flag that emit would schedule another push for the same merge.
    _applyingRemote = true;
    try {
      for (final String dayKey in days) {
        final DailyWatchStats? localDay = local[dayKey];
        final Map<String, Object?>? remoteRaw = remoteData[dayKey];
        final DailyWatchStats? remote = remoteRaw == null
            ? null
            : DailyWatchStats.fromJson(remoteRaw);
        if (localDay == null && remote == null) continue;
        final DateTime date =
            localDay?.date ??
            remote?.date ??
            DateTime.tryParse(dayKey) ??
            DateTime.now();
        // A device with no local record of this day has no delta to add. The
        // remote copy is used as it is; using the remote copy as the local
        // side would add the whole day a second time on every new device.
        final DailyWatchStats localForMerge =
            localDay ??
            DailyWatchStats(date: date, hourSeconds: List<int>.filled(24, 0));
        final DailyWatchStats merged = mergeDailyStats(
          local: localForMerge,
          baseline: baseline[dayKey],
          remote: remote,
        );
        nextBaseline[dayKey] = merged;
        if (localDay == null ||
            _statsSignature(localDay) != _statsSignature(merged)) {
          await stats.importRemote(merged);
        }
        final String mergedSignature = _statsSignature(merged);
        if (remoteRaw == null || _signature(remoteRaw) != mergedSignature) {
          writes.add(
            _DocWrite(dayKey, <String, Object?>{
              ..._withoutUpdatedAt(merged.toJson()),
              'schemaVersion': kSyncSchemaVersion,
            }),
          );
          pendingMerged[dayKey] = merged;
        } else {
          _sentStats[dayKey] = mergedSignature;
        }
      }
    } finally {
      _applyingRemote = false;
    }
    _sentStats.removeWhere((String id, _) => !days.contains(id));
    if (writes.isNotEmpty) {
      final bool sent = await _writeAll(uid, 'stats', writes);
      for (final _DocWrite write in writes) {
        final DailyWatchStats? merged = pendingMerged[write.id];
        if (merged == null) continue;
        if (sent) {
          nextBaseline[write.id] = merged;
          _sentStats[write.id] = _statsSignature(merged);
        } else {
          // Local now holds remote + delta while the cloud still holds the old
          // remote value, so the old remote copy is the baseline to retry from.
          final Map<String, Object?>? remoteRaw = remoteData[write.id];
          final DailyWatchStats? remote = remoteRaw == null
              ? null
              : DailyWatchStats.fromJson(remoteRaw);
          nextBaseline[write.id] =
              remote ??
              DailyWatchStats(
                date: DateTime.tryParse(write.id) ?? DateTime.now(),
                hourSeconds: List<int>.filled(24, 0),
              );
          _sentStats.remove(write.id);
        }
      }
    }
    await _persistStatsBaseline(uid, nextBaseline);
    _lastStatsPush = DateTime.now();
    _persistSent();
    if (generation != 0) await _refreshPending(uid, generation);
  }

  Future<void> _onRemoteStats(
    String uid,
    QuerySnapshot<Map<String, dynamic>> snap,
    int generation,
  ) async {
    final WatchStatsRepository? stats = _stats;
    if (!_ready || stats == null || generation != _generation) return;
    _applyingRemote = true;
    try {
      final Map<String, DailyWatchStats> local = <String, DailyWatchStats>{
        for (final DailyWatchStats day in await stats.watchDaily().first)
          _dayKey(day.date): day,
      };
      final Map<String, DailyWatchStats> baseline = await _loadStatsBaseline(
        uid,
      );
      final Map<String, DailyWatchStats> nextBaseline =
          Map<String, DailyWatchStats>.from(baseline);
      final Map<String, Map<String, Object?>> remoteRawByKey =
          <String, Map<String, Object?>>{};
      final Map<String, DailyWatchStats> mergedDays =
          <String, DailyWatchStats>{};
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
        try {
          final Map<String, Object?> raw = _plain(doc.data());
          if (raw['deleted'] == true) continue;
          final DailyWatchStats remote = DailyWatchStats.fromJson(raw);
          final String key = _dayKey(remote.date);
          remoteRawByKey[key] = raw;
          // No local record means no local delta; import the remote day as is.
          final DailyWatchStats localForMerge =
              local[key] ??
              DailyWatchStats(
                date: remote.date,
                hourSeconds: List<int>.filled(24, 0),
              );
          final DailyWatchStats merged = mergeDailyStats(
            local: localForMerge,
            baseline: baseline[key],
            remote: remote,
          );
          final String mergedSignature = _statsSignature(merged);
          if (local[key] == null ||
              _statsSignature(local[key]!) != mergedSignature) {
            await stats.importRemote(merged);
            local[key] = merged;
          }
          if (_signature(raw) == mergedSignature) {
            _sentStats[key] = mergedSignature;
            nextBaseline[key] = merged;
          } else {
            mergedDays[key] = merged;
          }
        } catch (_) {
          // Skip a malformed day.
        }
      }
      // A local-only delta found during this pull is pushed with the pull, so
      // the merged day is not lost until the next manual sync.
      if (mergedDays.isNotEmpty) {
        final List<_DocWrite> writes = <_DocWrite>[
          for (final MapEntry<String, DailyWatchStats> entry
              in mergedDays.entries)
            _DocWrite(entry.key, <String, Object?>{
              ..._withoutUpdatedAt(entry.value.toJson()),
              'schemaVersion': kSyncSchemaVersion,
            }),
        ];
        final bool sent = await _writeAll(uid, 'stats', writes);
        for (final MapEntry<String, DailyWatchStats> entry
            in mergedDays.entries) {
          if (sent) {
            nextBaseline[entry.key] = entry.value;
            _sentStats[entry.key] = _statsSignature(entry.value);
          } else {
            final Map<String, Object?>? raw = remoteRawByKey[entry.key];
            final DailyWatchStats? remote = raw == null
                ? null
                : DailyWatchStats.fromJson(raw);
            nextBaseline[entry.key] =
                remote ??
                DailyWatchStats(
                  date: entry.value.date,
                  hourSeconds: List<int>.filled(24, 0),
                );
            _sentStats.remove(entry.key);
          }
        }
      }
      await _persistStatsBaseline(uid, nextBaseline);
      _persistSent();
    } finally {
      _applyingRemote = false;
    }
    await _refreshPending(uid, generation);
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

  Future<void> _syncSettings(String uid, int generation) async {
    final DocumentSnapshot<Map<String, dynamic>> snap = await _firestore
        .collection('users/$uid/settings')
        .doc('app')
        .get();
    final Map<String, Object?> local = _localSettings();
    final Map<String, Object?> remote = snap.data() == null
        ? <String, Object?>{}
        : _remoteSettings(_plain(snap.data()!));
    final bool firstMerge = _settingsBaseline.isEmpty && remote.isNotEmpty;
    Map<String, Object?> merged;
    if (firstMerge) {
      // Safe first merge: remote wins shared keys, local-only keys are kept.
      merged = <String, Object?>{
        ...remote,
        for (final MapEntry<String, Object?> entry in local.entries)
          if (!remote.containsKey(entry.key)) entry.key: entry.value,
      };
    } else {
      merged = mergeSettings(
        local: local,
        baseline: _settingsBaseline,
        remote: remote,
      );
    }
    await _applySettingsToPreferences(local: local, merged: merged);
    if (merged.isNotEmpty && canonical(merged) != canonical(remote)) {
      final List<_DocWrite> writes = <_DocWrite>[
        _DocWrite('app', <String, Object?>{
          'values': merged,
          'schemaVersion': kSyncSchemaVersion,
        }),
      ];
      final bool sent = await _writeAll(uid, 'settings', writes);
      // The baseline only moves after the write reached the cloud; if it
      // failed the merged values are retried instead of being reverted.
      if (!sent) return;
    }
    _settingsBaseline = merged;
    _persistSettingsBaseline();
    if (generation != 0) await _refreshPending(uid, generation);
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
    // Keys removed on another device leave this device too.
    for (final String key in local.keys) {
      if (merged.containsKey(key)) continue;
      await _preferences.remove(key);
      changed = true;
    }
    if (changed) _onSettingsApplied?.call();
  }

  Future<void> _onRemoteSettings(
    String uid,
    DocumentSnapshot<Map<String, dynamic>> snap,
    int generation,
  ) async {
    if (!_ready || generation != _generation) return;
    final Map<String, dynamic>? data = snap.data();
    if (data == null) return;
    final Map<String, Object?> remote = _remoteSettings(_plain(data));
    if (remote.isEmpty) return;
    _applyingRemote = true;
    try {
      final Map<String, Object?> local = _localSettings();
      final Map<String, Object?> merged;
      if (_settingsBaseline.isEmpty) {
        // First pull on this device: the account's settings win shared keys.
        merged = <String, Object?>{
          ...remote,
          for (final MapEntry<String, Object?> entry in local.entries)
            if (!remote.containsKey(entry.key)) entry.key: entry.value,
        };
      } else {
        merged = mergeSettings(
          local: local,
          baseline: _settingsBaseline,
          remote: remote,
        );
      }
      await _applySettingsToPreferences(local: local, merged: merged);
      _settingsBaseline = merged;
      _persistSettingsBaseline();
    } finally {
      _applyingRemote = false;
    }
    await _refreshPending(uid, generation);
  }

  Future<void> _pushSettingsNow(String uid) async {
    if (!_ready) return;
    final Map<String, Object?> local = _localSettings();
    final Map<String, Object?> changed = changedSettings(
      local: local,
      baseline: _settingsBaseline,
    );
    if (changed.isEmpty) return;
    if (_mode.isInstant) {
      await _syncOnce(uid, _generation);
    } else {
      await _refreshPending(uid, _generation);
    }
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

  bool get _budgetExceeded => !_budget.canWrite();

  Future<bool> _writeAll(
    String uid,
    String collection,
    List<_DocWrite> writes, {
    bool fromOutbox = false,
  }) async {
    if (writes.isEmpty) return true;
    if (!_budget.canWrite(cost: writes.length)) {
      _writeFailed = true;
      if (!fromOutbox) {
        for (final _DocWrite write in writes) {
          _enqueue(uid, collection, write);
        }
      }
      _setState(syncState.value.copyWith(status: SyncStatus.idle));
      return false;
    }
    bool failed = false;
    for (final List<_DocWrite> chunk in chunked(writes)) {
      try {
        _setStatus(SyncStatus.syncing);
        final WriteBatch batch = _firestore.batch();
        for (final _DocWrite write in chunk) {
          batch.set(
            _firestore.collection('users/$uid/$collection').doc(write.id),
            <String, Object?>{
              ...write.data,
              'updatedAt': FieldValue.serverTimestamp(),
            },
          );
        }
        await batch.commit();
        documentsWritten += chunk.length;
        _budget.record(cost: chunk.length);
      } catch (error) {
        failed = true;
        _writeFailed = true;
        if (!fromOutbox) {
          for (final _DocWrite write in chunk) {
            _enqueue(uid, collection, write);
          }
        }
        if (_uid == uid) {
          _setState(
            syncState.value.copyWith(
              status: _isNetworkError(error)
                  ? SyncStatus.offline
                  : SyncStatus.error,
              message: error.runtimeType.toString(),
            ),
          );
        }
      }
    }
    return !failed;
  }

  String _outboxKey(String uid) => 'sync.outbox.$uid';

  void _enqueue(String uid, String collection, _DocWrite write) {
    final List<Map<String, Object?>> queue = _readOutbox(uid);
    queue.removeWhere(
      (Map<String, Object?> item) =>
          item['collection'] == collection && item['id'] == write.id,
    );
    queue.add(<String, Object?>{'collection': collection, ...write.toJson()});
    while (queue.length > 800) {
      queue.removeAt(0);
    }
    final String encoded = jsonEncode(queue);
    if (_preferences.getString(_outboxKey(uid)) == encoded) return;
    unawaited(_preferences.setString(_outboxKey(uid), encoded));
  }

  List<Map<String, Object?>> _readOutbox(String uid) {
    final String? raw = _preferences.getString(_outboxKey(uid));
    if (raw == null || raw.isEmpty) return <Map<String, Object?>>[];
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is List) {
        return <Map<String, Object?>>[
          for (final Object? item in decoded)
            if (item is Map)
              <String, Object?>{
                for (final MapEntry<Object?, Object?> entry in item.entries)
                  entry.key.toString(): _plainValue(entry.value),
              },
        ];
      }
    } catch (_) {}
    return <Map<String, Object?>>[];
  }

  int _outboxLength(String uid) => _readOutbox(uid).length;

  Future<void> flushOutbox() async {
    final String? uid = _uid;
    if (uid == null || !_enabled || _mode.isOff) return;
    await _flushOutboxInternal(uid, _generation);
  }

  Future<void> _flushOutboxInternal(String uid, int generation) async {
    final List<Map<String, Object?>> queue = _readOutbox(uid);
    if (queue.isEmpty) {
      _outboxAttempts = 0;
      return;
    }
    final List<Map<String, Object?>> remaining = <Map<String, Object?>>[];
    bool failed = false;
    final List<Map<String, Object?>> working = List<Map<String, Object?>>.from(
      queue,
    );
    // Coalesce entries made for the same document while offline.
    final Map<String, Map<String, Object?>> latest =
        <String, Map<String, Object?>>{};
    final List<String> order = <String>[];
    for (final Map<String, Object?> item in working) {
      final String? collection = item['collection'] as String?;
      final String? id = item['id'] as String?;
      if (collection == null || id == null) continue;
      final String key = '$collection/$id';
      if (!latest.containsKey(key)) order.add(key);
      latest[key] = item;
    }
    final Map<String, List<_DocWrite>> byCollection =
        <String, List<_DocWrite>>{};
    for (final String key in order) {
      final Map<String, Object?> item = latest[key]!;
      final _DocWrite? write = _DocWrite.fromJson(item);
      if (write == null) continue;
      byCollection
          .putIfAbsent(item['collection']! as String, () => <_DocWrite>[])
          .add(write);
    }
    final Set<String> done = <String>{};
    for (final MapEntry<String, List<_DocWrite>> entry
        in byCollection.entries) {
      for (final List<_DocWrite> chunk in chunked(entry.value)) {
        try {
          final WriteBatch batch = _firestore.batch();
          for (final _DocWrite write in chunk) {
            batch.set(
              _firestore.collection('users/$uid/${entry.key}').doc(write.id),
              <String, Object?>{
                ...write.data,
                'updatedAt': FieldValue.serverTimestamp(),
              },
            );
          }
          await batch.commit();
          documentsWritten += chunk.length;
          _budget.record(cost: chunk.length);
          for (final _DocWrite write in chunk) {
            done.add('${entry.key}/${write.id}');
          }
        } catch (error) {
          failed = true;
          if (generation == _generation && _uid == uid) {
            _setState(
              syncState.value.copyWith(
                status: _isNetworkError(error)
                    ? SyncStatus.offline
                    : SyncStatus.error,
                message: error.runtimeType.toString(),
              ),
            );
          }
        }
      }
    }
    for (final Map<String, Object?> item in queue) {
      if (!done.contains('${item['collection']}/${item['id']}')) {
        remaining.add(item);
      }
    }
    await _preferences.setString(_outboxKey(uid), jsonEncode(remaining));
    if (generation == _generation && _uid == uid) {
      await _refreshPending(uid, generation);
    }
    if (remaining.isEmpty) {
      _outboxAttempts = 0;
      if (generation == _generation && _uid == uid && _mode.isInstant) {
        _setStatus(SyncStatus.synced);
        await _markSynced(uid);
      }
    } else if (failed) {
      _scheduleOutboxRetry(uid, generation);
    }
  }

  void _scheduleOutboxRetry(String uid, int generation) {
    if (!_ready || generation != _generation) return;
    _outboxTimer?.cancel();
    _outboxAttempts = math.min(_outboxAttempts + 1, 8);
    final Duration delay = Duration(
      seconds: math.min(math.pow(2, _outboxAttempts).toInt(), 300),
    );
    _outboxTimer = Timer(delay, () {
      if (generation == _generation && _ready) {
        unawaited(_syncOnce(uid, generation));
      }
    });
  }

  Future<void> _refreshPending(String uid, int generation) async {
    if (_uid != uid || generation != _generation) return;
    int pending = _outboxLength(uid);
    try {
      final List<LibraryEntry> entries = await _library.watchAll().first;
      final Set<String> ids = <String>{};
      for (final LibraryEntry entry in entries) {
        ids.add(entry.animeRef.opaque);
        if (_sentLibrary[entry.animeRef.opaque] != _librarySignature(entry)) {
          pending++;
        }
      }
      for (final String id in _knownLibrary.keys) {
        if (!ids.contains(id)) pending++;
      }
      final List<WatchProgress> progress = await _progress.watchAll().first;
      final Set<String> progressIds = <String>{};
      for (final WatchProgress item in progress) {
        progressIds.add(item.episodeRef.opaque);
        if (_sentProgress[item.episodeRef.opaque] != _progressSignature(item)) {
          pending++;
        }
      }
      for (final String id in _knownProgress.keys) {
        if (!progressIds.contains(id)) pending++;
      }
      if (_stats != null) {
        final Map<String, DailyWatchStats> baseline = await _loadStatsBaseline(
          uid,
        );
        for (final DailyWatchStats day in await _stats.watchDaily().first) {
          final String key = _dayKey(day.date);
          if (_sentStats[key] != _statsSignature(day) &&
              baseline[key] == null) {
            pending++;
          } else if (baseline[key] != null &&
              _statsSignature(baseline[key]!) != _statsSignature(day)) {
            pending++;
          }
        }
      }
      if (changedSettings(
        local: _localSettings(),
        baseline: _settingsBaseline,
      ).isNotEmpty) {
        pending++;
      }
    } catch (_) {}
    if (_uid != uid || generation != _generation) return;
    _setState(syncState.value.copyWith(pendingChanges: pending));
  }

  Future<void> _cleanupTombstones(String uid) async {
    if (_uid != uid || !_enabled) return;
    final DateTime cutoff = DateTime.now().toUtc().subtract(kTombstoneTtl);
    for (final String collection in <String>['library', 'progress']) {
      try {
        final QuerySnapshot<Map<String, dynamic>> old = await _firestore
            .collection('users/$uid/$collection')
            .where('deleted', isEqualTo: true)
            .get();
        for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
            in old.docs) {
          final DateTime? at = _date(doc.data()['updatedAt']);
          if (at == null || !at.isBefore(cutoff)) continue;
          await doc.reference.delete();
        }
      } catch (_) {
        // Best-effort cleanup.
      }
    }
  }

  // ------------------------------------------------- functional push APIs

  Future<void> _pushProgressNow(String uid) async {
    if (!_ready || _uid != uid) return;
    _lastProgressPush = DateTime.now();
    await _syncOnce(uid, _generation);
  }

  Future<void> _pushStatsNow(String uid) async {
    if (!_ready || _uid != uid) return;
    _lastStatsPush = DateTime.now();
    await _syncOnce(uid, _generation);
  }

  /// Immediate progress push (pause, episode change, exit, background).
  ///
  /// It runs in every active mode, not only in «فوري», so a scheduled device
  /// still saves the last episode when the app leaves the foreground.
  Future<void> flushProgress() async {
    final String? uid = _uid;
    if (uid == null || !_ready || _mode.isOff) return;
    _progressTimer?.cancel();
    try {
      await _syncOnce(uid, _generation);
    } catch (_) {}
    await flushOutbox();
  }

  /// Immediate statistics push (background).
  Future<void> flushStats() async {
    final String? uid = _uid;
    if (uid == null || !_ready || _mode.isOff) return;
    _statsTimer?.cancel();
    try {
      await _syncOnce(uid, _generation);
    } catch (_) {}
  }
}
