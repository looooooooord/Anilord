import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/library_repository.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/sync/domain/sync_rules.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_models.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_repository.dart';

/// The live state shown under the sync switch.
enum SyncStatus { off, syncing, synced, offline, error }

/// What one synced collection is doing right now. The hidden diagnostics
/// export prints one line per collection so a silent failure is impossible.
class SyncCollectionInfo {
  const SyncCollectionInfo({
    this.lastPushAt,
    this.lastPullAt,
    this.outboxSize = 0,
    this.deadLetters = 0,
    this.lastError,
    this.listener = 'detached',
  });

  final DateTime? lastPushAt;
  final DateTime? lastPullAt;
  final int outboxSize;
  final int deadLetters;

  /// The last failure with its Firestore code and the exact document path.
  final String? lastError;
  final String listener;
}

/// One document write, kept together with the operation kind so a failed write
/// can wait in the outbox and be retried later.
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
    return _DocWrite(
      id,
      data.map<String, Object?>(
        (Object? key, Object? value) =>
            MapEntry<String, Object?>(key.toString(), value),
      ),
    );
  }
}

/// The live bookkeeping of one collection: what the inspector prints.
class _CollectionState {
  DateTime? lastPushAt;
  DateTime? lastPullAt;
  String? lastError;
  String listener = 'detached';
}

/// Keeps the local library, progress, statistics and settings in step with
/// Firestore for a verified, complete account.
///
/// Writes are coalesced and batched, paced by a local daily budget, and kept
/// in a persistent outbox when the network is unavailable. Removals travel as
/// tombstones; conflicts resolve per document (furthest progress, OR-ed
/// watched, per-setting merge, per-day stats) and remote applications never
/// echo back.
class SyncService {
  SyncService({
    required this._firestore,
    required this._library,
    required this._progress,
    required this._preferences,
    this._stats,
    this._onSettingsApplied,
    Future<void> Function()? tokenReady,
  })  // A named parameter cannot be private.
      // ignore: prefer_initializing_formals
      : _tokenReady = tokenReady {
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

  /// Waits for a usable auth token before listeners are attached, so the first
  /// snapshot is not refused with `permission-denied`.
  final Future<void> Function()? _tokenReady;
  late final SyncWriteBudget _budget;

  static const String _outboxKey = 'sync_outbox';
  static const int _outboxLimit = 800;

  /// The live status of this service, read by the profile screen.
  final ValueNotifier<SyncStatus> status =
      ValueNotifier<SyncStatus>(SyncStatus.off);

  /// The last moment the account was fully in step with the server.
  final ValueNotifier<DateTime?> lastSyncedAt = ValueNotifier<DateTime?>(null);

  /// The last failure, shown with its document path in the sync status.
  final ValueNotifier<String?> lastError = ValueNotifier<String?>(null);

  static const List<String> _inspectorCollections = <String>[
    'library',
    'progress',
    'stats',
    'settings',
    'searches',
    'profile',
    'devices',
  ];

  final Map<String, _CollectionState> _collections =
      <String, _CollectionState>{};

  _CollectionState _state(String collection) =>
      _collections.putIfAbsent(collection, _CollectionState.new);

  /// How many documents this service has actually committed. A launch that
  /// finds nothing new must not move this number.
  @visibleForTesting
  int documentsWritten = 0;

  String? _uid;
  bool _enabled = false;
  bool _applyingRemote = false;

  /// The attach in flight, so the two places that ask for it (the session
  /// listener and the sign-in call) share one run instead of tearing each
  /// other's listeners down.
  Future<void>? _attaching;
  String? _attachingUid;

  StreamSubscription<List<LibraryEntry>>? _localLibrarySub;
  StreamSubscription<List<WatchProgress>>? _localProgressSub;
  StreamSubscription<List<DailyWatchStats>>? _localStatsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _remoteLibrarySub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _remoteProgressSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _remoteStatsSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _remoteSettingsSub;
  StreamSubscription<InternetStatus>? _connectivitySub;

  Timer? _libraryTimer;
  Timer? _progressTimer;
  Timer? _statsTimer;
  Timer? _settingsTimer;
  Timer? _outboxTimer;
  DateTime? _lastProgressPush;
  DateTime? _lastStatsPush;
  int _outboxAttempts = 0;

  /// The ids last written, so a missing id becomes a tombstone.
  final Map<String, AnimeRef> _knownLibrary = <String, AnimeRef>{};

  /// The exact document payload last written or imported, per id.
  ///
  /// A local stream fires on every write — including the ones this service
  /// just made and the ones a remote snapshot applied — so the payload is
  /// compared before anything is sent. Nothing changed, nothing is written.
  final Map<String, String> _sentLibrary = <String, String>{};
  final Map<String, String> _sentProgress = <String, String>{};
  final Map<String, String> _sentStats = <String, String>{};

  /// The settings as they were after the last pull/push, for the per-key
  /// merge.
  final Map<String, Object?> _settingsBaseline = <String, Object?>{};

  bool get _ready => _enabled && _uid != null;

  /// How many writes still wait in the outbox.
  int get pendingWriteCount => _readOutbox()
      .where((Map<String, Object?> item) => item['dead'] != true)
      .length;

  /// Whether writes are still waiting in the outbox. The sign-out warning asks
  /// this before the account's local data is removed.
  bool get hasPendingWrites => pendingWriteCount > 0;

  /// The full state of every collection, for the hidden diagnostics export.
  Map<String, SyncCollectionInfo> inspectorSnapshot() {
    final List<Map<String, Object?>> outbox = _readOutbox();
    int outboxFor(String collection) => outbox
        .where(
          (Map<String, Object?> item) =>
              item['collection'] == collection && item['dead'] != true,
        )
        .length;
    int deadFor(String collection) => outbox
        .where(
          (Map<String, Object?> item) =>
              item['collection'] == collection && item['dead'] == true,
        )
        .length;
    return <String, SyncCollectionInfo>{
      for (final String name in _inspectorCollections)
        name: SyncCollectionInfo(
          lastPushAt: _state(name).lastPushAt,
          lastPullAt: _state(name).lastPullAt,
          outboxSize: outboxFor(name),
          deadLetters: deadFor(name),
          lastError: _state(name).lastError,
          listener: _ready ? _state(name).listener : 'detached',
        ),
    };
  }

  /// Whether sync is allowed at all: attached to a verified, complete account
  /// with the switch on. The inspector prints this alongside the rest.
  bool get isAllowed => _ready;

  /// One line per collection, written into the diagnostics log before the
  /// file is exported.
  Future<void> logInspector(String Function(DateTime? at) formatTime) async {
    final Map<String, SyncCollectionInfo> info = inspectorSnapshot();
    DiagnosticsLog.instance.event(
      'sync',
      'allowed=$isAllowed status=${status.value.name} '
      'outbox=${info.values.fold<int>(0, (int sum, SyncCollectionInfo c) => sum + c.outboxSize)} '
      'dead=${info.values.fold<int>(0, (int sum, SyncCollectionInfo c) => sum + c.deadLetters)}',
    );
    for (final MapEntry<String, SyncCollectionInfo> entry in info.entries) {
      final SyncCollectionInfo value = entry.value;
      DiagnosticsLog.instance.event(
        'sync',
        '${entry.key} push=${formatTime(value.lastPushAt)} '
        'pull=${formatTime(value.lastPullAt)} outbox=${value.outboxSize} '
        'dead=${value.deadLetters} listener=${value.listener} '
        'error=${value.lastError ?? 'none'}',
      );
    }
  }

  /// Local changes are ignored only while a remote document is being applied.
  /// The payload maps above already stop an imported document from being sent
  /// back, so a time window would only drop real changes made at that moment.
  bool get _localWritesAllowed => !_applyingRemote;

  /// Starts syncing for [uid]. A no-op when [enabled] is false.
  ///
  /// Calling it again for the account it is already attached to changes
  /// nothing: a profile update re-emits the session, and tearing the listeners
  /// down to rebuild them re-read every collection for no reason.
  Future<void> attach(String uid, {required bool enabled}) async {
    final Future<void>? running = _attaching;
    if (running != null) {
      // The same account is already attaching: share that run. A different
      // account waits for the old run, then attaches on its own.
      if (_attachingUid == uid) return running;
      try {
        await running;
      } on Object {
        // The previous attach failed; this one starts fresh.
      }
    }
    final Future<void> run = _attach(uid, enabled: enabled);
    _attaching = run;
    _attachingUid = uid;
    try {
      await run;
    } finally {
      if (identical(_attaching, run)) {
        _attaching = null;
        _attachingUid = null;
      }
    }
  }

  /// Whether every listener this account needs is attached.
  bool get isAttached =>
      _ready &&
      _remoteLibrarySub != null &&
      _remoteProgressSub != null &&
      _remoteStatsSub != null &&
      _remoteSettingsSub != null;

  /// Re-attaches after a start that was offline or unverified, so sync heals
  /// without waiting for the account to change.
  Future<void> ensureAttached() async {
    final String? uid = _uid;
    if (uid == null || !_enabled) return;
    // A listener the server refused (an expired token, a rule change) stops
    // for good. A resume must rebuild it instead of finding four non-null
    // subscriptions and reporting a sync that is not running.
    if (isAttached && !_hasListenerError) {
      unawaited(flushOutbox());
      return;
    }
    await attach(uid, enabled: true);
  }

  bool get _hasListenerError => _collections.values.any(
    (_CollectionState state) => state.listener == 'error',
  );

  Future<void> _attach(String uid, {required bool enabled}) async {
    if (_enabled && _uid == uid) {
      // A healthy attach is left alone. A previous attempt that never managed
      // to attach its listeners (an unverified token, an offline start) is
      // rebuilt instead of leaving the account silently unsynced forever.
      if (isAttached) {
        status.value = enabled ? SyncStatus.synced : SyncStatus.off;
        return;
      }
    }
    await detach();
    _uid = uid;
    _enabled = enabled;
    if (!enabled) {
      status.value = SyncStatus.off;
      return;
    }
    status.value = SyncStatus.syncing;

    // Listeners can receive a snapshot before the token that carries the
    // verified claim is in place; that first snapshot is then refused and the
    // collection looks empty. Wait for a token once, before attaching.
    try {
      await _tokenReady?.call();
    } on Object catch (error) {
      DiagnosticsLog.instance.error('sync', error);
    }
    // A sign-out may have finished while the token was refreshing.
    if (_uid != uid || !_enabled) return;

    final String base = 'users/$uid';

    _remoteLibrarySub = _firestore
        .collection('$base/library')
        .snapshots()
        .listen(
          _onRemoteLibrary,
          onError: (Object error) => _onListenerError('library', error),
        );
    _remoteProgressSub = _firestore
        .collection('$base/progress')
        .snapshots()
        .listen(
          _onRemoteProgress,
          onError: (Object error) => _onListenerError('progress', error),
        );
    _remoteStatsSub = _firestore
        .collection('$base/stats')
        .snapshots()
        .listen(
          _onRemoteStats,
          onError: (Object error) => _onListenerError('stats', error),
        );
    _remoteSettingsSub = _firestore
        .collection('$base/settings')
        .doc('app')
        .snapshots()
        .listen(
          _onRemoteSettings,
          onError: (Object error) => _onListenerError('settings', error),
        );
    for (final String name in <String>[
      'library',
      'progress',
      'stats',
      'settings',
    ]) {
      _state(name).listener = 'attached';
    }

    _localLibrarySub = _library.watchAll().listen((List<LibraryEntry> entries) {
      if (!_ready || !_localWritesAllowed) return;
      _libraryTimer?.cancel();
      // A removal is a tombstone the other devices are waiting for: send it
      // now instead of holding it for the burst debounce.
      final Set<String> current = entries
          .map((LibraryEntry entry) => entry.animeRef.opaque)
          .toSet();
      final bool removed =
          _knownLibrary.keys.any((String id) => !current.contains(id));
      if (removed) {
        unawaited(_pushLibraryNow());
        return;
      }
      _libraryTimer = Timer(kLibraryDebounce, () {
        unawaited(_pushLibraryNow());
      });
    });
    _localProgressSub = _progress.watchAll().listen(
      (List<WatchProgress> items) {
        if (!_ready || !_localWritesAllowed) return;
        // Over the daily budget is not a reason to lose a change: the push
        // still runs and parks the write in the outbox instead of sending it.
        final DateTime now = DateTime.now();
        final DateTime? last = _lastProgressPush;
        final Duration wait = last == null
            ? Duration.zero
            : kProgressMinInterval - now.difference(last);
        _progressTimer?.cancel();
        _progressTimer = Timer(
          wait.isNegative ? Duration.zero : wait,
          () => unawaited(_pushProgressNow()),
        );
      },
    );
    if (_stats != null) {
      _localStatsSub = _stats.watchDaily().listen(
        (List<DailyWatchStats> items) {
          if (!_ready || !_localWritesAllowed) return;
          final DateTime now = DateTime.now();
          final DateTime? last = _lastStatsPush;
          final Duration wait = last == null
              ? Duration.zero
              : kStatsMinInterval - now.difference(last);
          _statsTimer?.cancel();
          _statsTimer = Timer(
            wait.isNegative ? Duration.zero : wait,
            () => unawaited(_pushStatsNow()),
          );
        },
      );
    }

    // The outbox goes out when the internet actually answers again, not when
    // a link merely appears.
    _connectivitySub = InternetConnection().onStatusChange.listen((
      InternetStatus status,
    ) {
      if (status == InternetStatus.connected) {
        // A start that was offline never attached its listeners; rebuild them
        // before sending the outbox.
        unawaited(ensureAttached());
      }
    });

    // Settings: pull first, then poll the local store (there is no change
    // stream) and push only the keys that changed since the last exchange.
    await _pullSettings();
    // There is no change stream for the preference store, so the exported
    // keys are compared twice a second. The comparison is in memory; a
    // document is only written when a value really differs.
    _settingsTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(_pushSettingsIfChanged()),
    );

    // First attach: merge the whole local store into the account once, so
    // guest data becomes the account's data. Remote newer documents win.
    await _seedFromRemote(uid);
    await _pushSettingsIfChanged();
    await _pushLibraryNow();
    await _pushProgressNow();
    unawaited(_pushStatsNow());
    await flushOutbox();
    unawaited(_cleanupTombstones());
    if (_ready) _markSynced();
  }

  void _markSynced() {
    status.value = SyncStatus.synced;
    lastSyncedAt.value = DateTime.now();
    lastError.value = null;
  }

  void _onListenerError(String collection, Object error) {
    _state(collection)
      ..listener = 'error'
      ..lastError = _describeError(error, 'users/$_uid/$collection');
    lastError.value = _state(collection).lastError;
    status.value = _isNetworkError(error) ? SyncStatus.offline : SyncStatus.error;
    DiagnosticsLog.instance.error('sync-$collection', error);
  }

  /// A failure with its Firestore code and the exact path. Never silent.
  void _recordError(String collection, Object error, String path) {
    final String message = _describeError(error, path);
    _state(collection).lastError = message;
    lastError.value = message;
    DiagnosticsLog.instance.event('sync', 'write failed $message');
  }

  String _describeError(Object error, String path) {
    if (error is FirebaseException) {
      return '${error.code} $path';
    }
    return '${error.runtimeType} $path';
  }

  static bool _isNetworkError(Object error) {
    if (error is FirebaseException) {
      return error.code == 'unavailable' ||
          error.code == 'deadline-exceeded' ||
          error.code == 'network-request-failed';
    }
    return false;
  }

  Future<void> detach() async {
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
      _settingsTimer,
      _outboxTimer,
    ]) {
      timer?.cancel();
    }
    _libraryTimer = null;
    _progressTimer = null;
    _statsTimer = null;
    _settingsTimer = null;
    _outboxTimer = null;
    _localLibrarySub = null;
    _localProgressSub = null;
    _localStatsSub = null;
    _remoteLibrarySub = null;
    _remoteProgressSub = null;
    _remoteStatsSub = null;
    _remoteSettingsSub = null;
    _connectivitySub = null;
    _knownLibrary.clear();
    _sentLibrary.clear();
    _sentProgress.clear();
    _sentStats.clear();
    _settingsBaseline.clear();
    _lastProgressPush = null;
    _lastStatsPush = null;
    _collections.clear();
    lastError.value = null;
    _applyingRemote = false;
    _uid = null;
    _enabled = false;
    status.value = SyncStatus.off;
  }

  /// A stable encoding: the same values always produce the same string, so a
  /// document can be compared with what was already sent.
  static String canonical(Object? value) {
    if (value is Map) {
      final List<String> keys = value.keys
          .map((Object? key) => key.toString())
          .toList()
        ..sort();
      return '{${<String>[
        for (final String key in keys)
          '${jsonEncode(key)}:${canonical(value[key])}',
      ].join(',')}}';
    }
    if (value is List) {
      return '[${value.map<Object?>(canonical).join(',')}]';
    }
    return jsonEncode(value);
  }

  /// A live document's payload.
  ///
  /// `deleted: false` travels with every write: Firestore merges a write into
  /// the old document, so without it a title removed and then added again
  /// would keep the old tombstone. The other device would then delete it
  /// again, and so would this one on the next snapshot — the add was lost.
  static Map<String, Object?> livePayload(Map<String, Object?> json) =>
      <String, Object?>{
        ...json,
        'deleted': false,
        'schemaVersion': kSyncSchemaVersion,
      };

  /// Seeds the payloads that already match the account, so a launch does not
  /// rewrite documents that did not change.
  Future<void> _seedFromRemote(String uid) async {
    try {
      final QuerySnapshot<Map<String, dynamic>> library = await _firestore
          .collection('users/$uid/library')
          .get();
      final Map<String, LibraryEntry> local = <String, LibraryEntry>{
        for (final LibraryEntry entry in await _library.watchAll().first)
          entry.animeRef.opaque: entry,
      };
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in library.docs) {
        final Map<String, Object?> data = _plain(doc.data());
        if (isTombstone(data)) {
          _sentLibrary.remove(doc.id);
          continue;
        }
        final LibraryEntry? entry = local[doc.id];
        if (entry == null) continue;
        final String payload = canonical(livePayload(entry.toJson()));
        if (payload == canonical(livePayload(data))) {
          _sentLibrary[doc.id] = payload;
        }
      }
    } on Object catch (error) {
      // Offline: the first push simply reconciles everything. Any other
      // refusal (a rule mismatch, a refused token) is reported instead of
      // looking like an empty account.
      if (!_isNetworkError(error)) {
        _recordError('library', error, 'users/$uid/library');
      }
    }
    try {
      final QuerySnapshot<Map<String, dynamic>> progress = await _firestore
          .collection('users/$uid/progress')
          .get();
      final Map<String, WatchProgress> local = <String, WatchProgress>{
        for (final WatchProgress item in await _progress.watchAll().first)
          item.episodeRef.opaque: item,
      };
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in progress.docs) {
        final Map<String, Object?> data = _plain(doc.data());
        if (isTombstone(data)) continue;
        final WatchProgress? item = local[doc.id];
        if (item == null) continue;
        final String payload = canonical(livePayload(item.toJson()));
        if (payload == canonical(livePayload(data))) {
          _sentProgress[doc.id] = payload;
        }
      }
    } on Object catch (error) {
      if (!_isNetworkError(error)) {
        _recordError('progress', error, 'users/$uid/progress');
      }
    }
    final WatchStatsRepository? stats = _stats;
    if (stats == null) return;
    try {
      final QuerySnapshot<Map<String, dynamic>> remoteStats = await _firestore
          .collection('users/$uid/stats')
          .get();
      final Map<String, DailyWatchStats> local = <String, DailyWatchStats>{
        for (final DailyWatchStats day in await stats.watchDaily().first)
          day.date.toIso8601String().substring(0, 10): day,
      };
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in remoteStats.docs) {
        final DailyWatchStats? day = local[doc.id];
        if (day == null) continue;
        final String payload = canonical(<String, Object?>{
          ...day.toJson(),
          'schemaVersion': kSyncSchemaVersion,
        });
        if (payload == canonical(_plain(doc.data()))) {
          _sentStats[doc.id] = payload;
        }
      }
    } catch (_) {}
  }

  // ------------------------------------------------------------- library

  Future<void> _pushLibraryNow() async {
    final String? uid = _uid;
    if (uid == null || !_enabled) return;
    final List<LibraryEntry> entries = await _library.watchAll().first;
    final Set<String> current =
        entries.map((LibraryEntry entry) => entry.animeRef.opaque).toSet();
    final List<String> gone = removedIds(_knownLibrary.keys.toSet(), current);
    final DateTime now = DateTime.now();

    final List<_DocWrite> writes = <_DocWrite>[];
    for (final LibraryEntry entry in entries) {
      final Map<String, Object?> payload = livePayload(entry.toJson());
      if (_sentLibrary[entry.animeRef.opaque] == canonical(payload)) continue;
      writes.add(_DocWrite(entry.animeRef.opaque, payload));
    }
    writes.addAll(<_DocWrite>[
      for (final String id in gone)
        _DocWrite(id, <String, Object?>{
          ...tombstone(now),
          // Server time, not this device's clock: a wrong clock must never
          // outlive another device's newer value.
          'updatedAt': kServerTimestampMarker,
          'animeRef': _knownLibrary[id]!.toJson(),
        }),
    ]);
    _knownLibrary
      ..clear()
      ..addEntries(
        entries.map(
          (LibraryEntry entry) =>
              MapEntry<String, AnimeRef>(entry.animeRef.opaque, entry.animeRef),
        ),
      );
    if (writes.isEmpty) return;
    final Set<String> tombstoned = gone.toSet();
    final bool sent = await _writeAll(uid, 'library', writes);
    if (!sent) return;
    for (final _DocWrite write in writes) {
      if (tombstoned.contains(write.id)) {
        _sentLibrary.remove(write.id);
      } else {
        _sentLibrary[write.id] = canonical(write.data);
      }
    }
  }

  Future<void> _onRemoteLibrary(QuerySnapshot<Map<String, dynamic>> snap) async {
    if (!_ready) return;
    _state('library').lastPullAt = DateTime.now();
    _applyingRemote = true;
    try {
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
        final Map<String, Object?> data = _plain(doc.data());
        final bool deleted = isTombstone(data);
        final AnimeRef? ref = data['animeRef'] is Map
            ? AnimeRef.fromJson((data['animeRef']! as Map).cast<String, Object?>())
            : _knownLibrary[doc.id];
        if (ref == null) continue;
        final LibraryEntry? local = _library.entry(ref);
        final DateTime? remoteAt = _date(data['updatedAt']);
        if (deleted) {
          if (local != null &&
              (remoteAt == null || !remoteAt.isBefore(local.updatedAt))) {
            await _library.remove(ref);
            _knownLibrary.remove(doc.id);
            _sentLibrary.remove(doc.id);
          }
          continue;
        }
        final LibraryEntry remote = LibraryEntry.fromJson(data);
        if (local == null || remote.updatedAt.isAfter(local.updatedAt)) {
          await _library.importRemote(remote);
          _knownLibrary[remote.animeRef.opaque] = remote.animeRef;
          // The local stream will fire for this write; its payload is already
          // on the server, so it must not be pushed back.
          _sentLibrary[doc.id] = canonical(livePayload(data));
        }
      }
    } catch (_) {
      // A malformed document never breaks the merge.
    } finally {
      _applyingRemote = false;
    }
  }

  // ------------------------------------------------------------ progress

  Future<void> _pushProgressNow() async {
    final String? uid = _uid;
    if (uid == null || !_enabled) return;
    final List<WatchProgress> items = await _progress.watchAll().first;
    final List<_DocWrite> writes = <_DocWrite>[];
    for (final WatchProgress item in items) {
      final Map<String, Object?> payload = livePayload(item.toJson());
      if (_sentProgress[item.episodeRef.opaque] == canonical(payload)) continue;
      writes.add(_DocWrite(item.episodeRef.opaque, payload));
    }
    _lastProgressPush = DateTime.now();
    if (writes.isEmpty) return;
    if (!await _writeAll(uid, 'progress', writes)) return;
    for (final _DocWrite write in writes) {
      _sentProgress[write.id] = canonical(write.data);
    }
  }

  Future<void> _onRemoteProgress(
    QuerySnapshot<Map<String, dynamic>> snap,
  ) async {
    if (!_ready) return;
    _state('progress').lastPullAt = DateTime.now();
    _applyingRemote = true;
    try {
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
        final Map<String, Object?> data = _plain(doc.data());
        if (isTombstone(data)) continue;
        final WatchProgress remote = WatchProgress.fromJson(data);
        final WatchProgress? local = _progress.progress(remote.episodeRef);
        if (local == null) {
          await _progress.importRemote(remote);
        } else if (progressNeedsImport(local, remote)) {
          await _progress.importRemote(mergeProgress(local, remote));
        } else {
          continue;
        }
        // The document is already the account's: the local stream that follows
        // this write must not send it straight back. A merge that went further
        // than the remote still differs from this payload, so it still travels.
        _sentProgress[doc.id] = canonical(livePayload(data));
      }
    } catch (_) {
      // Best-effort.
    } finally {
      _applyingRemote = false;
    }
  }

  // --------------------------------------------------------------- stats

  Future<void> _pushStatsNow() async {
    final String? uid = _uid;
    final WatchStatsRepository? stats = _stats;
    if (uid == null || !_enabled || stats == null) return;
    final List<DailyWatchStats> items = await stats.watchDaily().first;
    final List<_DocWrite> writes = <_DocWrite>[
      for (final DailyWatchStats day in items)
        if (_sentStats[day.date.toIso8601String().substring(0, 10)] !=
            canonical(<String, Object?>{
              ...day.toJson(),
              'schemaVersion': kSyncSchemaVersion,
            }))
          _DocWrite(
            day.date.toIso8601String().substring(0, 10),
            <String, Object?>{
              ...day.toJson(),
              'schemaVersion': kSyncSchemaVersion,
            },
          ),
    ];
    _lastStatsPush = DateTime.now();
    if (writes.isEmpty) return;
    if (!await _writeAll(uid, 'stats', writes)) return;
    for (final _DocWrite write in writes) {
      _sentStats[write.id] = canonical(write.data);
    }
  }

  Future<void> _onRemoteStats(QuerySnapshot<Map<String, dynamic>> snap) async {
    final WatchStatsRepository? stats = _stats;
    if (!_ready || stats == null) return;
    _state('stats').lastPullAt = DateTime.now();
    _applyingRemote = true;
    try {
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
        try {
          final Map<String, Object?> data = _plain(doc.data());
          // A day this device already has, exactly as the account has it,
          // needs no write: importing it again only made the UI redraw.
          if (_sentStats[doc.id] == canonical(data)) continue;
          await stats.importRemote(DailyWatchStats.fromJson(data));
          _sentStats[doc.id] = canonical(data);
        } catch (_) {
          // Skip a malformed day.
        }
      }
    } finally {
      _applyingRemote = false;
    }
  }

  // ------------------------------------------------------------ settings

  Map<String, Object?> _localSettings() {
    final Map<String, Object?> values = <String, Object?>{};
    for (final String key in _preferences.getKeys()) {
      if (!isSyncedSettingKey(key)) continue;
      final Object? value = _preferences.get(key);
      if (value != null) values[key] = value;
    }
    return values;
  }

  /// The synced settings carried by one settings document.
  Map<String, Object?> _remoteSettings(Map<String, dynamic>? data) {
    final Object? values = data?['values'];
    if (values is! Map) return <String, Object?>{};
    final Map<String, Object?> remote = <String, Object?>{};
    for (final MapEntry<dynamic, dynamic> entry in values.entries) {
      final String key = entry.key.toString();
      if (!isSyncedSettingKey(key)) continue;
      remote[key] = _plainValue(entry.value);
    }
    return remote;
  }

  Future<void> _pullSettings() async {
    final String? uid = _uid;
    if (uid == null) return;
    try {
      final DocumentSnapshot<Map<String, dynamic>> snap = await _firestore
          .collection('users/$uid/settings')
          .doc('app')
          .get();
      final Map<String, Object?> remote = _remoteSettings(snap.data());
      // The first exchange: the account's values win over the local defaults,
      // so a fresh device never overwrites the cloud with its own setup.
      await _applySettings(remote, preferRemote: true);
      // The baseline is what the account now holds. Anything local that still
      // differs (a value that never uploaded) is pushed right after this.
      _settingsBaseline
        ..clear()
        ..addAll(remote);
    } on Object catch (error) {
      // Offline: the local settings stay and upload when the link returns.
      _settingsBaseline.clear();
      if (!_isNetworkError(error)) {
        _recordError('settings', error, 'users/$uid/settings/app');
      }
    }
  }

  Future<void> _onRemoteSettings(
    DocumentSnapshot<Map<String, dynamic>> snap,
  ) async {
    if (!_ready) return;
    _state('settings').lastPullAt = DateTime.now();
    final Map<String, Object?> remote = _remoteSettings(snap.data());
    if (remote.isEmpty) return;
    await _applySettings(remote);
    // What the account has now is the new common state; a local value that
    // lost the per-key merge travels on the next poll.
    _settingsBaseline.addAll(remote);
  }

  Future<void> _applySettings(
    Map<String, Object?> remote, {
    bool preferRemote = false,
  }) async {
    if (remote.isEmpty) return;
    final Map<String, Object?> merged = preferRemote
        ? remote
        : mergeSettings(
            local: _localSettings(),
            baseline: _settingsBaseline,
            remote: remote,
          );
    bool changed = false;
    for (final MapEntry<String, Object?> entry in merged.entries) {
      final Object? current = _preferences.get(entry.key);
      if (canonical(current) == canonical(entry.value)) continue;
      await _writePreference(entry.key, entry.value);
      changed = true;
    }
    // Only a real change may rebuild the settings-backed providers; calling
    // this on every snapshot was one of the sources of UI flutter.
    if (changed) _onSettingsApplied?.call();
  }

  Future<void> _pushSettingsIfChanged() async {
    final String? uid = _uid;
    if (uid == null || !_enabled) return;
    // The whole synced set travels, not only the keys that changed: a merge
    // write replaces the `values` map as a unit, so sending a subset used to
    // erase every other setting on the account.
    final Map<String, Object?> local = _localSettings();
    final Map<String, Object?> changed = changedSettings(
      local: local,
      baseline: _settingsBaseline,
    );
    if (changed.isEmpty) return;
    try {
      status.value = SyncStatus.syncing;
      await _firestore.collection('users/$uid/settings').doc('app').set(
        <String, Object?>{
          'values': local,
          'schemaVersion': kSyncSchemaVersion,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      _budget.record();
      _settingsBaseline
        ..clear()
        ..addAll(local);
      _state('settings').lastPushAt = DateTime.now();
      _markSynced();
    } catch (error) {
      _recordError('settings', error, 'users/$uid/settings/app');
      status.value =
          _isNetworkError(error) ? SyncStatus.offline : SyncStatus.error;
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

  Future<bool> _writeAll(
    String uid,
    String collection,
    List<_DocWrite> writes, {
    bool fromOutbox = false,
  }) async {
    if (writes.isEmpty) return true;
    if (!_budget.canWrite(cost: writes.length)) {
      // Over the day's budget: keep the writes for the pause/exit flush
      // instead of spending the quota on a burst.
      for (final _DocWrite write in writes) {
        _enqueue(collection, write);
      }
      return false;
    }
    bool failed = false;
    for (final List<_DocWrite> chunk in chunked(writes)) {
      try {
        status.value = SyncStatus.syncing;
        final WriteBatch batch = _firestore.batch();
        for (final _DocWrite write in chunk) {
          batch.set(
            _firestore.collection('users/$uid/$collection').doc(write.id),
            _docPayload(write.data),
            SetOptions(merge: true),
          );
        }
        await batch.commit();
        documentsWritten += chunk.length;
        _budget.record(cost: chunk.length);
        _state(collection).lastPushAt = DateTime.now();
      } catch (error) {
        failed = true;
        final String path =
            'users/$uid/$collection/${chunk.first.id}';
        _recordError(collection, error, path);
        status.value =
            _isNetworkError(error) ? SyncStatus.offline : SyncStatus.error;
        if (!fromOutbox) {
          for (final _DocWrite write in chunk) {
            _enqueue(collection, write);
          }
          // A parked write waits for a retry, not for the next launch: a
          // warm phone on a failing link would otherwise keep it for hours.
          _scheduleOutboxRetry();
        }
      }
    }
    if (!failed) _markSynced();
    return !failed;
  }

  void _enqueue(String collection, _DocWrite write) {
    final List<Map<String, Object?>> queue = _readOutbox();
    // One waiting write per document: a retry of the same document replaces
    // the older payload instead of growing the outbox.
    queue.removeWhere(
      (Map<String, Object?> item) =>
          item['collection'] == collection &&
          item['id'] == write.id &&
          item['dead'] != true,
    );
    queue.add(<String, Object?>{
      'collection': collection,
      ...write.toJson(),
    });
    while (queue.length > _outboxLimit) {
      queue.removeAt(0);
    }
    unawaited(_preferences.setString(_outboxKey, jsonEncode(queue)));
  }

  List<Map<String, Object?>> _readOutbox() {
    final String? raw = _preferences.getString(_outboxKey);
    if (raw == null) return <Map<String, Object?>>[];
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is List) {
        return <Map<String, Object?>>[
          for (final Object? item in decoded)
            if (item is Map)
              item.map<String, Object?>(
                (Object? key, Object? value) =>
                    MapEntry<String, Object?>(key.toString(), value),
              ),
        ];
      }
    } catch (_) {}
    return <Map<String, Object?>>[];
  }

  /// A write that keeps failing (a rules mismatch, a deleted owner) stops
  /// blocking the rest: after this many attempts it is parked as a dead
  /// letter, visible in the status and retryable on demand.
  static const int _deadLetterThreshold = 5;

  /// Retries the outbox with exponential backoff; called on start and on
  /// reconnect, and again on its own timer while it still has work.
  Future<void> flushOutbox() async {
    final String? uid = _uid;
    if (uid == null || !_enabled) return;
    final List<Map<String, Object?>> queue = _readOutbox();
    if (queue.isEmpty) {
      _outboxAttempts = 0;
      return;
    }
    final Map<String, List<int>> byCollection = <String, List<int>>{};
    for (int i = 0; i < queue.length; i++) {
      final Map<String, Object?> item = queue[i];
      final Object? collection = item['collection'];
      if (item['dead'] == true || collection is! String) continue;
      if (_DocWrite.fromJson(item) == null) continue;
      byCollection.putIfAbsent(collection, () => <int>[]).add(i);
    }
    final Set<String> done = <String>{};
    final Set<int> failed = <int>{};
    for (final MapEntry<String, List<int>> entry in byCollection.entries) {
      for (final List<int> chunk in chunked(entry.value)) {
        try {
          final WriteBatch batch = _firestore.batch();
          for (final int index in chunk) {
            final _DocWrite? write = _DocWrite.fromJson(queue[index]);
            if (write == null) continue;
            batch.set(
              _firestore.collection('users/$uid/${entry.key}').doc(write.id),
              _docPayload(write.data),
              SetOptions(merge: true),
            );
          }
          await batch.commit();
          _budget.record(cost: chunk.length);
          _state(entry.key).lastPushAt = DateTime.now();
          for (final int index in chunk) {
            done.add('${entry.key}/${queue[index]['id']}');
          }
        } catch (error) {
          failed.addAll(chunk);
          final Object? firstId = queue[chunk.first]['id'];
          _recordError(
            entry.key,
            error,
            'users/$uid/${entry.key}/$firstId',
          );
          status.value =
              _isNetworkError(error) ? SyncStatus.offline : SyncStatus.error;
        }
      }
    }
    final List<Map<String, Object?>> remaining = <Map<String, Object?>>[];
    bool retryableLeft = false;
    int deadCount = 0;
    for (int i = 0; i < queue.length; i++) {
      final Map<String, Object?> item = queue[i];
      if (done.contains('${item['collection']}/${item['id']}')) continue;
      if (item['dead'] == true) {
        remaining.add(item);
        deadCount++;
        continue;
      }
      if (failed.contains(i)) {
        final int attempts = ((item['attempts'] as num?)?.toInt() ?? 0) + 1;
        final bool dead = attempts >= _deadLetterThreshold;
        if (dead) {
          deadCount++;
        } else {
          retryableLeft = true;
        }
        remaining.add(<String, Object?>{
          ...item,
          'attempts': attempts,
          if (dead) 'dead': true,
        });
      } else {
        remaining.add(item);
      }
    }
    await _preferences.setString(_outboxKey, jsonEncode(remaining));
    if (remaining.isEmpty) {
      _outboxAttempts = 0;
      _markSynced();
    } else if (retryableLeft) {
      _scheduleOutboxRetry();
    } else if (deadCount > 0) {
      status.value = SyncStatus.error;
      lastError.value = '$deadCount dead-lettered';
    }
  }

  /// Puts every dead letter back in line; the status action calls this.
  Future<void> retryDeadLetters() async {
    final List<Map<String, Object?>> queue = _readOutbox();
    if (!queue.any((Map<String, Object?> item) => item['dead'] == true)) {
      await flushOutbox();
      return;
    }
    final List<Map<String, Object?>> reset = <Map<String, Object?>>[
      for (final Map<String, Object?> item in queue)
        if (item['dead'] == true)
          <String, Object?>{...item}
            ..remove('dead')
            ..remove('attempts')
        else
          item,
    ];
    await _preferences.setString(_outboxKey, jsonEncode(reset));
    _outboxAttempts = 0;
    await flushOutbox();
  }

  /// A full reconcile: drop the listeners and re-read everything this account
  /// keeps, which is what the «sync now» action promises.
  Future<void> reconcile() async {
    final String? uid = _uid;
    if (uid == null || !_enabled) return;
    await detach();
    await attach(uid, enabled: true);
  }

  void _scheduleOutboxRetry() {
    if (!_ready) return;
    _outboxTimer?.cancel();
    _outboxAttempts = math.min(_outboxAttempts + 1, 8);
    final Duration delay = Duration(
      seconds: math.min(math.pow(2, _outboxAttempts).toInt(), 300),
    );
    _outboxTimer = Timer(delay, () => unawaited(flushOutbox()));
  }

  /// Tombstones older than 30 days are removed; every device has seen them.
  Future<void> _cleanupTombstones() async {
    final String? uid = _uid;
    if (uid == null || !_enabled) return;
    final DateTime cutoff = DateTime.now().subtract(kTombstoneTtl);
    // One equality filter only, so no composite index is required; the age
    // is checked here.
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
        // Cleaning up is not important enough to retry.
      }
    }
  }

  // -------------------------------------------------------------- flushes

  /// Immediate progress push (pause, episode change, exit, background),
  /// bypassing the 60-second pacing.
  Future<void> flushProgress() async {
    if (!_ready) return;
    _progressTimer?.cancel();
    try {
      await _pushProgressNow();
    } catch (_) {}
    await flushOutbox();
  }

  /// Immediate statistics push (background), bypassing the five-minute pace.
  Future<void> flushStats() async {
    if (!_ready) return;
    _statsTimer?.cancel();
    try {
      await _pushStatsNow();
    } catch (_) {}
  }

  // -------------------------------------------------------------- helpers

  static DateTime? _date(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value);
    if (value is Map) {
      final int? seconds = (value['seconds'] as num?)?.toInt();
      if (seconds != null) {
        return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
      }
    }
    return null;
  }

  /// Turns the outbox's plain-JSON server-time marker into a real sentinel.
  static Map<String, Object?> _docPayload(Map<String, Object?> data) {
    final Object? updatedAt = data['updatedAt'];
    if (updatedAt is Map && updatedAt['__serverTimestamp'] == true) {
      return <String, Object?>{
        ...data,
        'updatedAt': FieldValue.serverTimestamp(),
      };
    }
    return data;
  }

  static Map<String, Object?> _plain(Map<String, dynamic> data) =>
      data.map<String, Object?>(
        (String key, dynamic value) =>
            MapEntry<String, Object?>(key, _plainValue(value)),
      );

  static Object? _plainValue(Object? value) {
    if (value is Timestamp) return value.toDate().toIso8601String();
    if (value is Map) {
      return value.map<String, Object?>(
        (Object? key, Object? item) =>
            MapEntry<String, Object?>(key.toString(), _plainValue(item)),
      );
    }
    if (value is List) {
      return value.map<Object?>(_plainValue).toList(growable: false);
    }
    return value;
  }
}
