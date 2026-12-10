import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:disk_space_plus/disk_space_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/sources/server_health.dart';
import 'package:anilord/core/sources/stream_resolver.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/features/downloads/data/download_notifications.dart';
import 'package:anilord/features/downloads/data/download_resume.dart';
import 'package:anilord/features/downloads/data/download_store.dart';
import 'package:anilord/features/downloads/data/hls_playlist.dart';
import 'package:anilord/features/downloads/data/media_library.dart';
import 'package:anilord/features/downloads/data/rate_limiter.dart';
import 'package:anilord/features/downloads/data/retry_policy.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';
import 'package:anilord/features/downloads/domain/download_conditions.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/downloads/domain/download_preferences.dart';
import 'package:anilord/features/downloads/domain/download_queue.dart';

/// What happened when a download was requested.
enum DownloadStart { started, exists, insufficientSpace, failed }

/// The downloader the interface talks to.
abstract class DownloadService {
  List<DownloadItem> get items;

  Stream<List<DownloadItem>> watch();

  /// Reloads persisted work and resumes whatever was interrupted.
  Future<void> restore();

  Future<DownloadStart> start({
    required AnimeSummary anime,
    required Episode episode,
    DownloadQuality? quality,
    String? fileName,
  });

  Future<void> startMany({
    required AnimeSummary anime,
    required List<Episode> episodes,
    DownloadQuality? quality,
    Map<String, String>? fileNames,
  });

  Future<void> pause(String id);

  Future<void> resume(String id);

  /// Moves a waiting item in front of the queue.
  Future<void> moveToFront(String id);

  Future<void> cancel(String id);

  Future<void> delete(String id);

  Future<void> deleteGroup(AnimeRef anime);

  Future<void> deleteEverything();

  Future<void> pauseAll();

  Future<void> resumeAll();

  /// Retries every failed item, in queue order.
  Future<void> retryAll();

  /// Deletes the download of a watched episode when the user asked for it.
  Future<void> onEpisodeWatched(EpisodeRef episode);

  DownloadItem? completedFor(EpisodeRef episode);

  Future<int> usedBytes();

  void applyPreferences(DownloadPreferences preferences);

  /// Called once by the providers to mirror connectivity into the engine.
  Future<void> begin();

  void dispose();
}

class _Cancelled implements Exception {}

class _Unsupported implements Exception {}

/// A signed address is no longer valid. The episode is resolved again and the
/// transfer continues from the bytes it already has.
class _Expired implements Exception {}

/// The device cannot run the transfer right now; it is a condition, not a
/// failure, and the scheduler resumes it by itself.
class _Waiting implements Exception {
  _Waiting(this.gate);

  final DownloadGate gate;
}

/// The device state the scheduler reads. A fake drives the tests.
abstract class DownloadEnvironment {
  Future<DownloadConditions> read(DownloadPreferences preferences);

  /// Network changes that should be re-read at once; empty for a fake.
  Stream<void> get changes => const Stream<void>.empty();
}

class DeviceDownloadEnvironment implements DownloadEnvironment {
  DeviceDownloadEnvironment({Battery? battery, Connectivity? connectivity})
    : _battery = battery ?? Battery(),
      _connectivity = connectivity ?? Connectivity();

  final Battery _battery;

  /// Link type only (Wi-Fi or mobile); whether the internet answers is asked
  /// of the checker below.
  final Connectivity _connectivity;

  @override
  Stream<void> get changes {
    final StreamController<void> controller = StreamController<void>.broadcast();
    StreamSubscription<List<ConnectivityResult>>? link;
    StreamSubscription<InternetStatus>? internet;
    controller.onListen = () {
      try {
        link = _connectivity.onConnectivityChanged.listen((_) {
          controller.add(null);
        });
      } on Object {
        link = null;
      }
      try {
        internet = InternetConnection().onStatusChange.listen((_) {
          controller.add(null);
        });
      } on Object {
        internet = null;
      }
    };
    controller.onCancel = () async {
      await link?.cancel();
      await internet?.cancel();
      await controller.close();
    };
    return controller.stream;
  }

  @override
  Future<DownloadConditions> read(DownloadPreferences preferences) async {
    bool online = true;
    bool wifi = true;
    try {
      // A link is not an internet: the checker answers with a real request,
      // so a connected Wi-Fi without a route does not start a download.
      online = await InternetConnection().hasInternetAccess;
    } on Object {
      // The last known answer stays in place.
    }
    try {
      final List<ConnectivityResult> results = await _connectivity
          .checkConnectivity();
      wifi =
          results.contains(ConnectivityResult.wifi) ||
          results.contains(ConnectivityResult.ethernet);
    } on Object {
      // The last known answer stays in place.
    }

    bool charging = false;
    int level = 100;
    try {
      final BatteryState state = await _battery.batteryState;
      charging =
          state == BatteryState.charging || state == BatteryState.full;
      level = await _battery.batteryLevel;
    } on Object {
      // Without the battery the rule simply stays out of the way.
    }

    int free = 1 << 40;
    try {
      final double? space = await DiskSpacePlus().getFreeDiskSpace;
      if (space != null) free = (space * 1024 * 1024).round();
    } on Object {
      // An unknown disk does not block a download.
    }

    return DownloadConditions(
      online: online,
      onWifi: wifi,
      wifiOnly: preferences.wifiOnly,
      chargingOnly: preferences.chargingOnly,
      charging: charging,
      batteryPercent: level,
      pauseOnLowBattery: preferences.pauseOnLowBattery,
      freeBytes: free,
      reserveBytes: downloadStorageReserveBytes,
    );
  }
}

/// Downloads MP4 files and HLS episodes through the same verified streams the
/// player uses.
///
/// One scheduler decides what runs: it honours the concurrency setting live,
/// the Wi-Fi, charger, battery and storage rules, and the queue order. MP4
/// transfers keep one file per byte range, so a pause, a kill or a reboot
/// resumes the missing ranges; HLS keeps a per-episode segment manifest, so a
/// resumed episode only fetches the segments it does not have. Weak or lost
/// connectivity is a waiting state, never a failure, and expired links are
/// resolved again from the same offset.
class HttpDownloadService implements DownloadService {
  HttpDownloadService({
    required DownloadStore store,
    required AnimeRepository Function() repository,
    required DownloadPreferences Function() preferences,
    required AppLocalizations Function() localize,
    DownloadEnvironment? environment,
    ServerHealth? health,
    bool Function()? smartServer,
    void Function()? onHealthChanged,
    Future<List<ResolvedServer>> Function(EpisodeRef ref, {bool refresh})?
    resolver,
    bool Function()? dataSaverActive,
    DownloadNotifications notifications = const DownloadNotifications(),
    MediaLibrary mediaLibrary = const MediaLibrary(),
  }) : _store = store, // ignore: prefer_initializing_formals
       _repository = repository, // ignore: prefer_initializing_formals
       _readPreferences = preferences,
       _localize = localize, // ignore: prefer_initializing_formals
       _environment = environment ?? DeviceDownloadEnvironment(),
       _health = health, // ignore: prefer_initializing_formals
       _smartServer = smartServer ?? _alwaysOn,
       _onHealthChanged = onHealthChanged, // ignore: prefer_initializing_formals
       _resolver = resolver, // ignore: prefer_initializing_formals
       _dataSaverActive = dataSaverActive ?? _alwaysOff,
       _notifications = notifications, // ignore: prefer_initializing_formals
       _mediaLibrary = mediaLibrary; // ignore: prefer_initializing_formals

  final DownloadStore _store;

  /// Read on every resolve, so a refreshed source list is picked up without
  /// recreating the downloader and killing its running transfers.
  final AnimeRepository Function() _repository;
  final DownloadPreferences Function() _readPreferences;
  final AppLocalizations Function() _localize;
  final DownloadEnvironment _environment;

  /// What this device learned about the servers; shared with the player.
  final ServerHealth? _health;
  final bool Function() _smartServer;
  final void Function()? _onHealthChanged;

  /// An injected resolver, used by the engine tests; production reads the
  /// shared stream resolver through the repository.
  final Future<List<ResolvedServer>> Function(EpisodeRef ref, {bool refresh})?
  _resolver;
  final bool Function() _dataSaverActive;
  final DownloadNotifications _notifications;
  final MediaLibrary _mediaLibrary;

  static const int _segmentWorkers = 6;
  static const int _mp4Workers = 4;
  static const int _parallelThreshold = 4 * 1024 * 1024;
  static const Duration _progressInterval = Duration(milliseconds: 400);
  static const Duration _stallTimeout = Duration(seconds: 20);
  static const Duration _notifyInterval = Duration(milliseconds: 1200);
  static const Duration _persistInterval = Duration(seconds: 3);
  static const Duration _conditionInterval = Duration(seconds: 30);
  static const Duration _storageInterval = Duration(seconds: 15);

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(minutes: 5),
      followRedirects: true,
      maxRedirects: 5,
    ),
  );

  final Map<String, CancelToken> _tokens = <String, CancelToken>{};
  /// Items the scheduler is stopping to free a slot; they are not restarted
  /// until their transfer has actually unwound.
  final Set<String> _stopping = <String>{};
  StreamSubscription<void>? _connectivity;
  Timer? _conditionTimer;
  DateTime _lastPersist = DateTime.fromMillisecondsSinceEpoch(0);
  final Map<String, DateTime> _lastProgress = <String, DateTime>{};
  final Map<String, DateTime> _lastNotify = <String, DateTime>{};
  final Map<String, DateTime> _lastStorageCheck = <String, DateTime>{};
  DownloadConditions _conditions = const DownloadConditions();
  SharedRateLimiter _limiter = SharedRateLimiter(bytesPerSecond: 0);
  bool _disposed = false;
  bool _pumping = false;
  bool _pumpQueued = false;
  bool _conditionsReading = false;

  @override
  List<DownloadItem> get items => _store.items;

  @override
  Stream<List<DownloadItem>> watch() => _store.watch();

  DownloadPreferences get _prefs => _readPreferences();

  @override
  Future<void> begin() async {
    await _refreshPreferences();
    await _refreshConditions();
    try {
      _connectivity = _environment.changes.listen((_) {
        unawaited(_refreshConditions());
      });
    } on Object {
      _connectivity = null;
    }
    _conditionTimer?.cancel();
    _conditionTimer = Timer.periodic(_conditionInterval, (_) {
      if (_hasActiveWork) unawaited(_refreshConditions());
    });
    await restore();
  }

  bool get _hasActiveWork =>
      items.any((DownloadItem item) => item.status.isActive);

  /// Applies a new setting at once: the limit for the running transfers, and
  /// the gate for everything that waits.
  Future<void> _refreshPreferences() async {
    final DownloadPreferences prefs = _prefs;
    _limiter = SharedRateLimiter(bytesPerSecond: _bytesPerSecond(prefs));
    if (_disposed) return;
    await _refreshConditions();
  }

  @override
  Future<void> restore() async {
    final List<DownloadItem> resumed = <DownloadItem>[];
    final bool autoResume = _prefs.autoResume;
    for (final DownloadItem item in _store.items) {
      if (item.status.isRunning) {
        resumed.add(
          item.copyWith(
            status: autoResume ? DownloadStatus.queued : DownloadStatus.paused,
            speed: 0,
          ),
        );
        continue;
      }
      // A condition that no longer exists must not hold work back.
      if (item.status.isWaiting) {
        resumed.add(item.copyWith(status: DownloadStatus.queued, speed: 0));
        continue;
      }
      if (item.status == DownloadStatus.completed) {
        // A file deleted outside the app is reported instead of looking
        // playable and failing at the first frame.
        final bool missing = await _missingFile(item);
        if (missing) {
          resumed.add(
            item.copyWith(
              status: DownloadStatus.failed,
              speed: 0,
              failure: _localize().downloadRemoved,
            ),
          );
          continue;
        }
      }
      resumed.add(item);
    }
    if (resumed.isNotEmpty) _store.commit(resumed);
    DiagnosticsLog.instance.event('download', 'restore=${resumed.length}');
    scheduleMicrotask(_pump);
  }

  Future<bool> _missingFile(DownloadItem item) async {
    final String? path = item.localPath;
    if (path == null || path.isEmpty) return true;
    try {
      return !await File(path).exists();
    } on Object {
      return true;
    }
  }

  /// Reads the device once and moves the work between running and waiting.
  Future<void> _refreshConditions() async {
    if (_disposed || _conditionsReading) return;
    _conditionsReading = true;
    try {
      final DownloadPreferences prefs = _prefs;
      final DownloadConditions next = await _environment.read(prefs);
      _conditions = next;
      _limiter.bytesPerSecond = _bytesPerSecond(prefs);
      final DownloadGate gate = next.gate;
      if (gate.isBlocked) {
        await _blockEverything(gate);
        return;
      }
      await _releaseWaiting();
      unawaited(_pump());
    } finally {
      _conditionsReading = false;
    }
  }

  Future<void> _blockEverything(DownloadGate gate) async {
    final DownloadStatus? waiting = gate.waitingStatus;
    if (waiting == null) return;
    DiagnosticsLog.instance.event('download', 'gate=${gate.name}');
    for (final DownloadItem item in <DownloadItem>[...items]) {
      if (!item.status.isActive) continue;
      if (item.status == DownloadStatus.downloading ||
          item.status == DownloadStatus.preparing) {
        _stopping.add(item.id);
        _cancelToken(item.id);
      }
      await _store.put(item.copyWith(status: waiting, speed: 0));
      _notifyWaiting(item.copyWith(status: waiting), gate);
    }
  }

  /// A lifted condition puts back only what it held: a viewer's own pause is
  /// never undone.
  Future<void> _releaseWaiting() async {
    for (final DownloadItem item in <DownloadItem>[...items]) {
      if (!item.status.isWaiting) continue;
      if (_stopping.contains(item.id)) continue;
      await _store.put(item.copyWith(status: DownloadStatus.queued, speed: 0));
    }
  }

  // -------------------------------------------------------------- requests

  @override
  Future<DownloadStart> start({
    required AnimeSummary anime,
    required Episode episode,
    DownloadQuality? quality,
    String? fileName,
  }) async {
    final String id = downloadIdFor(episode.ref);
    final DownloadItem? existing = _find(id);
    if (existing != null &&
        existing.status != DownloadStatus.failed &&
        existing.status != DownloadStatus.paused) {
      return DownloadStart.exists;
    }
    if (existing == null && !await _hasStorage()) {
      return DownloadStart.insufficientSpace;
    }

    final DownloadQuality chosen =
        quality ??
        _prefs.cappedByDataSaver(_dataSaverActive());
    final String? name = (fileName ?? '').trim().isEmpty ? null : fileName!.trim();
    final DateTime now = DateTime.now();
    final DownloadItem item = existing != null
        ? existing.copyWith(
            quality: chosen.resolution,
            height: chosen.height,
            fileName: name,
            accountScope: _store.scope,
            enqueuedAt: now,
            batchStartedAt: now,
            orderIndex: 0,
            priority: 0,
          )
        : newDownloadItem(
            anime: anime,
            episode: episode,
            quality: chosen.resolution,
            height: chosen.height,
            fileName: name,
            accountScope: _store.scope,
            batchStartedAt: now,
          );
    final DownloadItem queued = item.copyWith(
      status: DownloadStatus.queued,
      speed: 0,
      failure: null,
      clearFailure: true,
    );
    await _store.put(queued);
    DiagnosticsLog.instance.event(
      'download',
      'queued ${queued.id} h=${queued.height} order=${queued.orderIndex}',
    );
    if (_prefs.notifications) {
      // Android 13+ drops everything until the user has said yes, and the
      // dialog can only be shown from the app. Ask now, then put the running
      // task in the shade, so it is there from the first moment.
      unawaited(
        NotificationService.instance.requestPermission().then((
          bool allowed,
        ) async {
          if (!allowed) {
            DiagnosticsLog.instance.event(
              'download',
              'notifications denied, queued ${queued.id} silently',
            );
            return;
          }
          final AppLocalizations l10n = _localize();
          await _notifications.progress(
            downloadId: queued.id,
            title: queued.anime.title,
            body: <String>[
              _episodeLabel(queued),
              l10n.downloadPreparing,
              '0%',
            ].join(' • '),
            percent: 0,
            coverUrl: queued.anime.coverUrl,
            pauseLabel: l10n.downloadPause,
            cancelLabel: l10n.downloadCancel,
          );
        }),
      );
    }
    unawaited(_pump());
    return DownloadStart.started;
  }

  @override
  Future<void> startMany({
    required AnimeSummary anime,
    required List<Episode> episodes,
    DownloadQuality? quality,
    Map<String, String>? fileNames,
  }) async {
    // One batch keeps the episode order the viewer chose: the first episode
    // starts first, whatever order the rows happened to be written in.
    final List<Episode> ordered = <Episode>[...episodes]
      ..sort((Episode a, Episode b) => a.number.compareTo(b.number));
    final DateTime batch = DateTime.now();
    for (int index = 0; index < ordered.length; index++) {
      final Episode episode = ordered[index];
      final String id = downloadIdFor(episode.ref);
      await start(
        anime: anime,
        episode: episode,
        quality: quality,
        fileName: fileNames?[episode.ref.opaque],
      );
      final DownloadItem? item = _find(id);
      if (item == null) continue;
      // Apply only the batch ordering fields; never clobber the live status
      // (queued/preparing/downloading) that start() and pump() just set.
      _mutate(
        id,
        (DownloadItem value) => value.copyWith(
          batchStartedAt: batch,
          enqueuedAt: batch,
          orderIndex: index,
        ),
      );
      await _persist(id, force: true);
    }
    unawaited(_pump());
  }

  Future<bool> _hasStorage() async {
    final DownloadConditions conditions = await _environment.read(_prefs);
    return conditions.hasStorage;
  }

  @override
  Future<void> pause(String id) async {
    final DownloadItem? item = _find(id);
    if (item == null) return;
    _cancelToken(id);
    final DownloadItem paused = item.copyWith(
      status: DownloadStatus.paused,
      speed: 0,
    );
    await _store.put(paused);
    DiagnosticsLog.instance.event(
      'download',
      'paused ${paused.id} at=${(paused.progress * 100).round()}%',
    );
    if (!_prefs.notifications) return;
    final AppLocalizations l10n = _localize();
    unawaited(
      _notifications.paused(
        downloadId: paused.id,
        title: paused.anime.title,
        body:
            '${l10n.downloadPausedNotification} • ${(paused.progress * 100).clamp(0, 100).round()}%',
        percent: (paused.progress * 100).clamp(0, 100).round(),
        coverUrl: paused.anime.coverUrl,
        resumeLabel: l10n.downloadResume,
        cancelLabel: l10n.downloadCancel,
      ),
    );
  }

  @override
  Future<void> resume(String id) async {
    final DownloadItem? item = _find(id);
    if (item == null || item.status == DownloadStatus.downloading) return;
    await _store.put(
      item.copyWith(
        status: DownloadStatus.queued,
        speed: 0,
        failure: null,
        clearFailure: true,
      ),
    );
    DiagnosticsLog.instance.event('download', 'resume ${item.id}');
    unawaited(_pump());
  }

  @override
  Future<void> moveToFront(String id) async {
    final DownloadItem? item = _find(id);
    if (item == null) return;
    final int priority = DownloadQueue.frontPriority(items);
    await _store.put(item.copyWith(priority: priority));
    DiagnosticsLog.instance.event('download', 'front ${item.id} p=$priority');
    unawaited(_pump());
  }

  @override
  Future<void> retryAll() async {
    for (final DownloadItem item in DownloadQueue.ordered(items)) {
      if (item.status != DownloadStatus.failed) continue;
      await _store.put(
        item.copyWith(
          status: DownloadStatus.queued,
          speed: 0,
          failure: null,
          clearFailure: true,
        ),
      );
    }
    unawaited(_pump());
  }

  @override
  Future<void> cancel(String id) async {
    DiagnosticsLog.instance.event('download', 'cancel $id');
    _cancelToken(id);
    _stopping.remove(id);
    await _removeShared(id);
    await _store.deleteFiles(id);
    await _store.remove(id);
    await _notifications.clear(id);
  }

  @override
  Future<void> delete(String id) async {
    DiagnosticsLog.instance.event('download', 'delete $id');
    _cancelToken(id);
    _stopping.remove(id);
    await _removeShared(id);
    await _store.deleteFiles(id);
    await _store.remove(id);
    await _notifications.clear(id);
  }

  /// Removes the copy that lives in the device library, when there is one.
  Future<void> _removeShared(String id) async {
    final DownloadItem? item = _find(id);
    final String? uri = item?.sharedUri;
    if (uri == null || uri.isEmpty) return;
    await _mediaLibrary.remove(uri);
  }

  @override
  Future<void> deleteGroup(AnimeRef anime) async {
    final List<DownloadItem> matches = <DownloadItem>[
      for (final DownloadItem item in items)
        if (item.episodeRef.anime == anime) item,
    ];
    for (final DownloadItem item in matches) {
      await delete(item.id);
    }
  }

  @override
  Future<void> deleteEverything() async {
    for (final DownloadItem item in <DownloadItem>[...items]) {
      await delete(item.id);
    }
  }

  @override
  Future<void> pauseAll() async {
    for (final DownloadItem item in <DownloadItem>[...items]) {
      if (item.status.isActive) await pause(item.id);
    }
  }

  @override
  Future<void> resumeAll() async {
    for (final DownloadItem item in <DownloadItem>[...items]) {
      if (item.status == DownloadStatus.paused) await resume(item.id);
    }
  }

  @override
  Future<void> onEpisodeWatched(EpisodeRef episode) async {
    if (!_prefs.deleteAfterWatch) return;
    final DownloadItem? item = completedFor(episode);
    if (item == null) return;
    await delete(item.id);
  }

  @override
  DownloadItem? completedFor(EpisodeRef episode) {
    for (final DownloadItem item in items) {
      if (item.status == DownloadStatus.completed &&
          item.episodeRef == episode &&
          item.localPath != null) {
        return item;
      }
    }
    return null;
  }

  @override
  Future<int> usedBytes() => _store.measureBytes();

  @override
  void applyPreferences(DownloadPreferences preferences) {
    if (_disposed) return;
    unawaited(_refreshPreferences());
  }

  // ---------------------------------------------------------------- engine

  void _cancelToken(String id) {
    _tokens[id]?.cancel();
    _tokens.remove(id);
  }

  DownloadItem? _find(String id) {
    for (final DownloadItem item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  void _mutate(String id, DownloadItem Function(DownloadItem) change) {
    final List<DownloadItem> next = <DownloadItem>[
      for (final DownloadItem item in items)
        if (item.id == id) change(item) else item,
    ];
    _store.commit(next);
  }

  /// Writes the durable row, throttled except when a resume point was earned.
  Future<void> _persist(String id, {bool force = false}) async {
    final DateTime now = DateTime.now();
    if (!force && now.difference(_lastPersist) < _persistInterval) return;
    _lastPersist = now;
    final DownloadItem? item = _find(id);
    if (item != null) await _store.put(item);
  }

  /// The scheduler step: stop the transfers above the limit, then start the
  /// first waiting items in queue order.
  Future<void> _pump() async {
    if (_disposed) return;
    if (_pumping) {
      // A completion that lands while this step is still starting items must
      // not be lost: run another step as soon as this one ends, so the freed
      // slot is refilled instead of the queue stalling.
      _pumpQueued = true;
      return;
    }
    _pumping = true;
    try {
      final DownloadGate gate = _conditions.gate;
      if (gate.isBlocked) {
        // A blocked device still shows every item with the reason it waits.
        await _blockEverything(gate);
        return;
      }
      final QueuePlan plan = DownloadQueue.plan(
        items: items,
        limit: _prefs.concurrentDownloads,
        canStart: (DownloadItem item) => !_stopping.contains(item.id),
      );
      for (final String id in plan.stop) {
        await _releaseSlot(id);
      }
      for (final String id in plan.start) {
        if (_disposed) return;
        final DownloadItem? item = _find(id);
        if (item == null || item.status != DownloadStatus.queued) continue;
        await _store.put(
          item.copyWith(status: DownloadStatus.preparing, speed: 0),
        );
        unawaited(_run(id));
      }
    } finally {
      _pumping = false;
      if (_pumpQueued) {
        _pumpQueued = false;
        unawaited(_pump());
      }
    }
  }

  /// Takes a transfer off the wire to honour a lower limit. Its bytes stay on
  /// disk and it goes back to the waiting queue.
  Future<void> _releaseSlot(String id) async {
    final DownloadItem? item = _find(id);
    if (item == null) return;
    _stopping.add(id);
    _cancelToken(id);
    await _store.put(item.copyWith(status: DownloadStatus.queued, speed: 0));
    DiagnosticsLog.instance.event('download', 'slot released ${item.id}');
  }

  Future<void> _run(String id) async {
    final DownloadItem? initial = _find(id);
    if (initial == null) {
      _stopping.remove(id);
      _pump();
      return;
    }
    // A second start of the same episode (for example, the batch ordering
    // update racing the first pump) must never share the transfer: both would
    // write the same part file and one would lose it to the other's rename.
    if (_tokens.containsKey(id)) return;
    final CancelToken token = CancelToken();
    _tokens[id] = token;
    final RetryPolicy retry = RetryPolicy();
    bool refreshed = false;

    try {
      while (true) {
        try {
          await _resolve(id, token, refresh: refreshed);
          return;
        } on _Cancelled {
          return;
        } on _Waiting catch (waiting) {
          await _enterWaiting(id, waiting.gate);
          return;
        } on _Expired {
          if (refreshed) throw _Unsupported();
          refreshed = true;
          DiagnosticsLog.instance.event('download', 'expired $id reresolve');
        } on _Unsupported {
          await _fail(id, _localize().downloadUnavailable);
          return;
        } on Object catch (error, stack) {
          if (token.isCancelled || _disposed) return;
          DiagnosticsLog.instance.error('download', error, stack);
          if (_isNetworkCondition(error)) {
            await _enterWaiting(id, DownloadGate.offline);
            return;
          }
          if (retry.exhausted) {
            await _fail(id, _localize().downloadFailed);
            return;
          }
          final Duration delay = retry.registerFailure();
          DiagnosticsLog.instance.event(
            'download',
            'retry $id attempt=${retry.attempts} in=${delay.inMilliseconds}ms',
          );
          await _sleep(delay, token);
          if (token.isCancelled || _disposed) return;
        }
      }
    } finally {
      _tokens.remove(id);
      _stopping.remove(id);
      if (!_disposed) unawaited(_pump());
    }
  }

  Future<void> _sleep(Duration delay, CancelToken token) async {
    final int step = 200;
    int waited = 0;
    while (waited < delay.inMilliseconds) {
      if (token.isCancelled) return;
      await Future<void>.delayed(Duration(milliseconds: step));
      waited += step;
    }
  }

  /// A lost or very weak connection: the transfer waits and keeps its bytes.
  Future<void> _enterWaiting(String id, DownloadGate gate) async {
    final DownloadItem? item = _find(id);
    if (item == null || item.status.isFinished) return;
    final DownloadStatus status =
        gate.waitingStatus ??
        (gate == DownloadGate.none
            ? DownloadStatus.waitingForNetwork
            : DownloadStatus.waitingForNetwork);
    final DownloadItem waiting = item.copyWith(status: status, speed: 0);
    await _store.put(waiting);
    DiagnosticsLog.instance.event(
      'download',
      'waiting ${item.id} reason=${gate.name}',
    );
    _notifyWaiting(waiting, gate);
  }

  Future<void> _fail(String id, String reason) async {
    final DownloadItem? item = _find(id);
    if (item == null) return;
    if (item.status.isFinished) return;
    final DownloadItem failed = item.copyWith(
      status: DownloadStatus.failed,
      speed: 0,
      failure: reason,
    );
    await _store.put(failed);
    DiagnosticsLog.instance.event('download', 'failed ${item.id}');
    _notifyFailed(reason, item: failed);
  }

  static bool _isNetworkCondition(Object error) {
    if (error is TimeoutException) return true;
    if (error is SocketException) return true;
    if (error is DioException) {
      final DioExceptionType type = error.type;
      if (type == DioExceptionType.connectionError ||
          type == DioExceptionType.connectionTimeout ||
          type == DioExceptionType.receiveTimeout ||
          type == DioExceptionType.sendTimeout) {
        return true;
      }
      final int status = error.response?.statusCode ?? 0;
      return status == 0;
    }
    return false;
  }

  static bool _isExpired(Object error) {
    if (error is! DioException) return false;
    final int status = error.response?.statusCode ?? 0;
    return status == 401 || status == 403 || status == 410;
  }

  static bool _alwaysOff() => false;

  /// Walks the verified servers in order and downloads the first stream that
  /// works.
  Future<void> _resolve(
    String id,
    CancelToken token, {
    required bool refresh,
  }) async {
    final DownloadItem? item = _find(id);
    if (item == null) throw _Cancelled();
    final List<ResolvedServer> servers = await _resolved(
      item.episodeRef,
      refresh: refresh,
    );
    if (servers.isEmpty) throw _Unsupported();

    final DownloadPreferences prefs = _prefs;
    // The quality picked for this episode wins over the default.
    final List<int> wanted = <int>[
      item.height > 0 ? item.height : prefs.quality.height,
      prefs.fallbackQuality.height,
    ];

    // A source usually publishes one rendition per mirror, so sorting inside a
    // mirror left the first mirror's 1080p as the only candidate whatever the
    // user picked. The renditions of every mirror are ranked together instead,
    // and equal ranks keep the published order.
    final List<({int position, ResolvedStream stream})> candidates =
        <({int position, ResolvedStream stream})>[];
    for (final ResolvedServer server in servers) {
      for (final ResolvedStream stream in server.streams) {
        candidates.add((position: candidates.length, stream: stream));
      }
    }
    candidates.sort((
      ({int position, ResolvedStream stream}) a,
      ({int position, ResolvedStream stream}) b,
    ) {
      final int byQuality = _distance(
        a.stream,
        wanted,
      ).compareTo(_distance(b.stream, wanted));
      return byQuality != 0 ? byQuality : a.position.compareTo(b.position);
    });

    _Expired? expired;
    for (final ({int position, ResolvedStream stream}) candidate
        in candidates) {
      final ResolvedStream stream = candidate.stream;
      if (token.isCancelled) throw _Cancelled();
      if (stream.url.isEmpty) continue;
      final bool hls = stream.isHls || stream.format == VideoFormat.hls;
      if (!hls && stream.format == VideoFormat.dash) continue;
      try {
        if (hls) {
          await _downloadHls(stream, item, token);
        } else {
          await _downloadMp4(stream, item, token);
        }
        _recordOutcome(_ownerOf(servers, stream), ok: true);
        return;
      } on _Cancelled {
        rethrow;
      } on _Waiting {
        rethrow;
      } on _Expired catch (error) {
        expired = error;
      } on DioException catch (error) {
        if (token.isCancelled) throw _Cancelled();
        if (_isExpired(error)) {
          expired = _Expired();
          continue;
        }
        if (_isNetworkCondition(error)) throw _Waiting(DownloadGate.offline);
        _log('stream', error);
        _recordOutcome(_ownerOf(servers, stream), ok: false);
      } on Object catch (error) {
        if (token.isCancelled) throw _Cancelled();
        if (_isNetworkCondition(error)) throw _Waiting(DownloadGate.offline);
        _log('stream', error);
        _recordOutcome(_ownerOf(servers, stream), ok: false);
        // This stream cannot be fetched; try the next one.
      }
    }
    if (expired != null) throw expired;
    throw _Unsupported();
  }

  /// The verified streams of an episode, with the raw mirrors as a fallback so
  /// a strict probe never blocks a download that would otherwise work.
  Future<List<ResolvedServer>> _resolved(
    EpisodeRef ref, {
    bool refresh = false,
  }) async {
    final Future<List<ResolvedServer>> Function(EpisodeRef, {bool refresh})?
    resolver = _resolver;
    if (resolver != null) return resolver(ref, refresh: refresh);
    try {
      final List<ResolvedServer> resolved = await _repository().resolvedServers(
        ref,
        refresh: refresh,
      );
      if (resolved.isNotEmpty) return _ranked(resolved, ref.sourceId);
    } on Object catch (error) {
      _log('resolve', error);
    }
    final List<VideoServer> raw = await _repository().servers(ref);
    final List<ResolvedServer> servers = <ResolvedServer>[
      for (final VideoServer server in raw)
        ResolvedServer(
          streams: <ResolvedStream>[
            for (final VideoStream stream in server.streams)
              ResolvedStream(
                url: stream.url,
                quality: stream.quality,
                format: stream.format,
                headers: stream.headers,
                subtitles: stream.subtitles,
              ),
          ],
        ),
    ];
    return _ranked(servers, ref.sourceId);
  }

  /// The mirror a rendition belongs to, for the health model.
  static ResolvedServer _ownerOf(
    List<ResolvedServer> servers,
    ResolvedStream stream,
  ) {
    for (final ResolvedServer server in servers) {
      if (server.streams.contains(stream)) return server;
    }
    return servers.first;
  }

  /// The smart-server order: the same ranking the player uses, learned from
  /// this device's own downloads, Wi-Fi and mobile kept apart.
  List<ResolvedServer> _ranked(List<ResolvedServer> servers, String sourceId) {
    final ServerHealth? health = _health;
    if (health == null || !_smartServer()) return servers;
    return health.rank<ResolvedServer>(
      servers: servers,
      sourceId: sourceId,
      network: NetworkKind.of(
        onWifi: _conditions.onWifi,
        online: _conditions.online,
      ),
      idOf: _serverIdOf,
    );
  }

  /// A neutral identity for a mirror: no host reaches the model.
  static String _serverIdOf(ResolvedServer server) {
    for (final ResolvedStream stream in server.streams) {
      final String host = Uri.tryParse(stream.url)?.host ?? '';
      if (host.isNotEmpty) return stableId(host);
    }
    return 'unknown';
  }

  void _recordOutcome(ResolvedServer server, {required bool ok}) {
    final ServerHealth? health = _health;
    if (health == null) return;
    final NetworkKind network = NetworkKind.of(
      onWifi: _conditions.onWifi,
      online: _conditions.online,
    );
    if (ok) {
      health.recordSuccess(
        sourceId: '',
        serverId: _serverIdOf(server),
        network: network,
      );
    } else {
      health.recordFailure(
        sourceId: '',
        serverId: _serverIdOf(server),
        network: network,
      );
    }
    _onHealthChanged?.call();
  }

  static bool _alwaysOn() => true;

  static int _distance(ResolvedStream stream, List<int> wanted) {
    final int rank = stream.qualityRank;
    if (rank == 0) return 100000;
    if (rank == wanted.first) return 0;
    if (rank == wanted.last) return 10;
    int best = 10000;
    for (final int target in wanted) {
      final int gap = (rank - target).abs();
      if (gap < best) best = gap;
    }
    return 100 + best;
  }

  // ------------------------------------------------------------------ mp4

  Future<void> _downloadMp4(
    ResolvedStream stream,
    DownloadItem item,
    CancelToken token,
  ) async {
    final Directory folder = _store.folderFor(item.id);
    await folder.create(recursive: true);
    final File target = File('${folder.path}/video.mp4');
    final int total = stream.length;

    if (stream.supportsRanges && total >= _parallelThreshold) {
      await _downloadChunks(stream, folder, target, item, token, total);
      return;
    }
    await _downloadSingle(stream, folder, target, item, token);
  }

  /// One file per byte range, so a pause or a kill never loses a finished
  /// range: the ranges that are not complete are the only ones fetched again.
  Future<void> _downloadChunks(
    ResolvedStream stream,
    Directory folder,
    File target,
    DownloadItem item,
    CancelToken token,
    int total,
  ) async {
    final List<ByteRange> ranges = planChunks(
      total: total,
      workers: _mp4Workers,
    );
    Mp4Resume? state = Mp4Resume.fromJson(item.resume);
    final bool reusable = state != null &&
        state.matches(
          length: total,
          chunkCount: ranges.length,
          etag: stream.etag,
          lastModified: stream.lastModified,
        );
    if (!reusable) {
      state = Mp4Resume(
        length: total,
        chunkCount: ranges.length,
        etag: stream.etag,
        lastModified: stream.lastModified,
      );
      await _clearFolder(folder);
      await _saveResume(item.id, state.toJson(), force: true);
    }
    final Mp4Resume plan = state;

    int downloaded = plan.doneBytes;
    final Stopwatch clock = Stopwatch()..start();
    Duration lastReport = Duration.zero;
    int windowBytes = 0;

    final Timer reporter = Timer.periodic(_progressInterval, (Timer _) {
      final Duration elapsed = clock.elapsed;
      final Duration delta = elapsed - lastReport;
      if (delta <= Duration.zero) return;
      final int speed = (windowBytes / (delta.inMilliseconds / 1000)).round();
      lastReport = elapsed;
      windowBytes = 0;
      _progress(
        item: item,
        fraction: total > 0 ? downloaded / total : 0,
        downloaded: downloaded,
        total: total,
        speed: speed,
        quality: stream.quality,
      );
    });

    try {
      final List<Future<void>> workers = <Future<void>>[];
      for (int index = 0; index < ranges.length; index++) {
        if (plan.done.contains(index)) continue;
        workers.add(
          _runChunk(
            stream: stream,
            folder: folder,
            index: index,
            range: ranges[index],
            token: token,
            onBytes: (int bytes) {
              downloaded += bytes;
              windowBytes += bytes;
            },
            onDone: () async {
              final Mp4Resume next = (_find(item.id)?.resume == null
                      ? plan
                      : Mp4Resume.fromJson(_find(item.id)!.resume)!)
                  .withChunk(index);
              await _saveResume(item.id, next.toJson(), force: true);
            },
          ),
        );
      }
      await Future.wait(workers, eagerError: true);
    } finally {
      reporter.cancel();
    }

    if (token.isCancelled) throw _Cancelled();
    // Integrity before the file is published: every range must have exactly
    // the bytes it was asked for, or only that range is fetched again.
    await _verifyChunks(ranges, folder, stream, item, token);
    await _concatChunks(folder, ranges, target);

    final int size = await target.length();
    if (size != total) throw _Unsupported();
    await _saveResume(item.id, null, clear: true, force: true);
    await _complete(item, target.path, size, size, stream.quality);
    _logSpeed('mp4-chunks', total, clock.elapsed, ranges.length);
  }

  Future<void> _runChunk({
    required ResolvedStream stream,
    required Directory folder,
    required int index,
    required ByteRange range,
    required CancelToken token,
    required void Function(int bytes) onBytes,
    required Future<void> Function() onDone,
  }) async {
    final File part = File(
      '${folder.path}/chunk_${index.toString().padLeft(3, '0')}.part',
    );
    int existing = 0;
    try {
      if (await part.exists()) existing = await part.length();
    } on Object {
      existing = 0;
    }
    final int expected = range.length;
    if (existing >= expected) {
      onBytes(expected);
      await onDone();
      return;
    }
    if (existing > expected) {
      await part.delete();
      existing = 0;
    }

    final int from = range.start + existing;
    final Map<String, String> headers = <String, String>{
      ...stream.headers,
      ...rangedHeaders(
        range: ByteRange(from, range.end),
        etag: stream.etag,
        lastModified: stream.lastModified,
      ),
    };

    final Response<ResponseBody> response = await _dio.get<ResponseBody>(
      stream.url,
      options: Options(
        responseType: ResponseType.stream,
        headers: headers,
        validateStatus: (int? status) => status != null && status < 500,
      ),
      cancelToken: token,
    );
    final int status = response.statusCode ?? 0;
    if (status >= 400) {
      if (status == 401 || status == 403 || status == 410) throw _Expired();
      throw _Unsupported();
    }

    // 206 appends exactly where the chunk stopped. A 200 means the host sent
    // the whole file: the chunk is rewritten from its first byte, so the bytes
    // before it are skipped here instead of being stored twice.
    final bool append = existing > 0 && status == 206;
    if (!append && existing > 0) {
      try {
        await part.delete();
      } on Object {
        // Replaced by the write below.
      }
      existing = 0;
    }
    final int skip = status == 200 ? range.start : 0;
    final IOSink sink = part.openWrite(
      mode: append ? FileMode.append : FileMode.write,
    );
    int written = existing;
    int seen = 0;
    try {
      await for (final List<int> chunk in response.data!.stream.timeout(
        _stallTimeout,
      )) {
        if (token.isCancelled) throw _Cancelled();
        List<int> bytes = chunk;
        if (skip > 0 && seen < skip) {
          final int drop = math.min(skip - seen, bytes.length);
          seen += drop;
          bytes = bytes.sublist(drop);
          if (bytes.isEmpty) continue;
        } else {
          seen += bytes.length;
        }
        final int room = expected - written;
        if (room <= 0) break;
        final List<int> take = bytes.length > room
            ? bytes.sublist(0, room)
            : bytes;
        sink.add(take);
        written += take.length;
        onBytes(take.length);
        await _limiter.account(take.length);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    onDone();
  }

  Future<void> _verifyChunks(
    List<ByteRange> ranges,
    Directory folder,
    ResolvedStream stream,
    DownloadItem item,
    CancelToken token,
  ) async {
    for (int index = 0; index < ranges.length; index++) {
      if (token.isCancelled) throw _Cancelled();
      final File part = File(
        '${folder.path}/chunk_${index.toString().padLeft(3, '0')}.part',
      );
      int size = 0;
      try {
        if (await part.exists()) size = await part.length();
      } on Object {
        size = 0;
      }
      if (size == ranges[index].length) continue;
      // A short or missing range is fetched again alone.
      DiagnosticsLog.instance.event(
        'download',
        'chunk repair ${item.id} i=$index size=$size',
      );
      try {
        if (await part.exists()) await part.delete();
      } on Object {
        // The ranged write replaces it.
      }
      await _runChunk(
        stream: stream,
        folder: folder,
        index: index,
        range: ranges[index],
        token: token,
        onBytes: (int _) {},
        onDone: () async {},
      );
    }
  }

  Future<void> _concatChunks(
    Directory folder,
    List<ByteRange> ranges,
    File target,
  ) async {
    final File temp = File('${target.path}.part');
    if (await temp.exists()) await temp.delete();
    final IOSink sink = temp.openWrite();
    try {
      for (int index = 0; index < ranges.length; index++) {
        final File part = File(
          '${folder.path}/chunk_${index.toString().padLeft(3, '0')}.part',
        );
        await for (final List<int> chunk in part.openRead()) {
          sink.add(chunk);
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    if (await target.exists()) await target.delete();
    await temp.rename(target.path);
    await _clearChunks(folder);
  }

  Future<void> _clearChunks(Directory folder) async {
    try {
      await for (final FileSystemEntity entity in folder.list()) {
        if (entity is File && entity.path.endsWith('.part')) {
          try {
            await entity.delete();
          } on Object {
            // A file still held by the platform is cleaned next time.
          }
        }
      }
    } on Object {
      // A missing folder has nothing to clean.
    }
  }

  Future<void> _clearFolder(Directory folder) async {
    try {
      await for (final FileSystemEntity entity in folder.list()) {
        try {
          await entity.delete(recursive: true);
        } on Object {
          // Ignore a file held by the previous attempt.
        }
      }
    } on Object {
      // A missing folder has nothing to clean.
    }
  }

  /// One connection, resuming where the previous attempt stopped, and only
  /// when the host still publishes the same file.
  Future<void> _downloadSingle(
    ResolvedStream stream,
    Directory folder,
    File target,
    DownloadItem item,
    CancelToken token,
  ) async {
    // A previous attempt, a cancel or a cleaner may have removed the folder;
    // the transfer recreates it instead of failing the episode.
    await folder.create(recursive: true);
    final File part = File('${folder.path}/video.part');
    final Map<String, Object?> resume = item.resume ?? const <String, Object?>{};
    final String? savedEtag = resume['etag'] as String?;
    final String? savedModified = resume['lastModified'] as String?;
    final bool validatorsChanged =
        (savedEtag != null && stream.etag != null && savedEtag != stream.etag) ||
        (savedModified != null &&
            stream.lastModified != null &&
            savedModified != stream.lastModified);

    int existing = 0;
    try {
      if (await part.exists()) existing = await part.length();
    } on Object {
      existing = 0;
    }
    if (validatorsChanged || (stream.length > 0 && existing > stream.length)) {
      try {
        await part.delete();
      } on Object {
        // Replaced by the write below.
      }
      existing = 0;
    }
    if (stream.length > 0 && existing == stream.length) {
      try {
        if (await target.exists()) await target.delete();
        await part.rename(target.path);
      } on Object {
        // The rename is retried by the next start.
      }
      final int size = await target.length();
      await _complete(item, target.path, size, size, stream.quality);
      return;
    }

    final Map<String, String> headers = <String, String>{
      ...stream.headers,
      if (existing > 0) 'Range': 'bytes=$existing-',
      if (existing > 0 && (stream.etag ?? stream.lastModified) != null)
        'If-Range': stream.etag ?? stream.lastModified!,
    };

    final Response<ResponseBody> response = await _dio.get<ResponseBody>(
      stream.url,
      options: Options(
        responseType: ResponseType.stream,
        headers: headers,
        validateStatus: (int? status) => status != null && status < 500,
      ),
      cancelToken: token,
    );

    final int status = response.statusCode ?? 0;
    if (status >= 400) {
      if (status == 401 || status == 403 || status == 410) throw _Expired();
      throw _Unsupported();
    }

    bool append = existing > 0 && status == 206;
    if (!append) existing = 0;

    final int length =
        int.tryParse(
          response.headers.value(HttpHeaders.contentLengthHeader) ?? '',
        ) ??
        0;
    final int total = existing + length;

    final Stopwatch clock = Stopwatch()..start();
    int downloaded = existing;
    int windowBytes = 0;
    Duration windowStart = Duration.zero;

    final IOSink sink = part.openWrite(
      mode: append ? FileMode.append : FileMode.write,
    );
    try {
      await for (final List<int> chunk in response.data!.stream.timeout(
        _stallTimeout,
      )) {
        if (token.isCancelled) throw _Cancelled();
        sink.add(chunk);
        downloaded += chunk.length;
        windowBytes += chunk.length;
        await _limiter.account(chunk.length);

        final Duration elapsed = clock.elapsed;
        final Duration delta = elapsed - windowStart;
        if (delta >= _progressInterval) {
          final int speed = (windowBytes / (delta.inMilliseconds / 1000))
              .round();
          windowBytes = 0;
          windowStart = elapsed;
          _progress(
            item: item,
            fraction: total > 0 ? downloaded / total : 0,
            downloaded: downloaded,
            total: total,
            speed: speed,
            quality: stream.quality,
          );
          await _checkStorage(item.id);
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    if (token.isCancelled) throw _Cancelled();
    await _saveResume(
      item.id,
      <String, Object?>{
        'kind': 'mp4-single',
        'etag': stream.etag,
        'lastModified': stream.lastModified,
        'length': stream.length,
      },
      force: true,
    );

    // The transfer can end with fewer bytes than promised; the length is the
    // only proof of a complete file.
    final int size = await part.length();
    if (stream.length > 0 && size != stream.length) {
      DiagnosticsLog.instance.event(
        'download',
        'short ${item.id} size=$size want=${stream.length}',
      );
      throw _Unsupported();
    }
    try {
      if (await target.exists()) await target.delete();
      await part.rename(target.path);
    } on FileSystemException {
      await target.writeAsBytes(await part.readAsBytes(), flush: true);
      if (await part.exists()) await part.delete();
    }
    await _saveResume(item.id, null, clear: true, force: true);
    final int finalSize = await target.length();
    await _complete(item, target.path, finalSize, finalSize, stream.quality);
    _logSpeed('mp4-single', downloaded, clock.elapsed, 1);
  }

  // ------------------------------------------------------------------ hls

  Future<void> _downloadHls(
    ResolvedStream stream,
    DownloadItem item,
    CancelToken token,
  ) async {
    final Uri source = Uri.parse(stream.url);
    String text = await _text(source, stream.headers, token);
    Uri base = source;
    String quality = stream.quality;

    if (text.contains('#EXT-X-STREAM-INF')) {
      final List<HlsVariant> variants = parseHlsVariants(text, source);
      final HlsVariant? variant = pickHlsVariant(
        variants,
        item.height > 0 ? item.height : _prefs.quality.height,
      );
      if (variant == null) throw _Unsupported();
      base = variant.uri;
      text = await _text(base, stream.headers, token);
      if (variant.height > 0) quality = '${variant.height}p';
    }

    final HlsMedia media = parseHlsMedia(text, base);
    if (!media.isSupported) throw _Unsupported();

    final Directory folder = _store.folderFor(item.id);
    await folder.create(recursive: true);

    // The manifest identity is the playlist itself, never its address: a
    // resumed episode fetches only the segments it does not already hold.
    final String playlistId = stableId(text);
    final int count = media.segments.length;
    HlsResume? resume = HlsResume.fromJson(item.resume);
    if (resume == null ||
        !resume.matches(playlistId: playlistId, segmentCount: count)) {
      await _clearFolder(folder);
      resume = HlsResume(playlistId: playlistId, segmentCount: count);
      await _saveResume(item.id, resume.toJson(), force: true);
    }
    HlsResume state = resume;

    final List<String> keyFiles = <String>[];
    for (int index = 0; index < media.keys.length; index++) {
      if (token.isCancelled) throw _Cancelled();
      final String name = 'key_$index.bin';
      final File keyFile = File('${folder.path}/$name');
      if (!await keyFile.exists()) {
        await _file(media.keys[index].uri, keyFile, stream.headers, token);
      }
      keyFiles.add(name);
    }

    String? initFile;
    if (media.initSegment != null) {
      initFile = 'init.mp4';
      final File init = File('${folder.path}/$initFile');
      if (!await init.exists()) {
        await _file(media.initSegment!, init, stream.headers, token);
      }
    }

    // Anything the manifest no longer lists, or that arrived short, is
    // fetched again; every other segment is kept.
    for (final int index in <int>[...state.done]) {
      final File file = File('${folder.path}/${_segmentName(index)}');
      final int expected = state.sizes[index] ?? 0;
      final int size = await file.exists() ? await file.length() : 0;
      if (size == 0 || (expected > 0 && size != expected)) {
        state = HlsResume(
          playlistId: state.playlistId,
          segmentCount: state.segmentCount,
          sizes: state.sizes,
          done: <int>{...state.done}..remove(index),
          bytes: math.max(0, state.bytes - expected),
        );
      }
    }

    int completed = state.done.length;
    int bytes = state.bytes;
    final Stopwatch clock = Stopwatch()..start();
    Duration lastReport = Duration.zero;
    final List<int> pending = state.pending;
    int next = 0;

    Future<void> worker() async {
      while (true) {
        if (next >= pending.length) return;
        final int slot = pending[next++];
        if (token.isCancelled) throw _Cancelled();
        final String name = _segmentName(slot);
        final File file = File('${folder.path}/$name');
        final int size = await _file(
          media.segments[slot],
          file,
          stream.headers,
          token,
        );
        if (size <= 0) throw _Unsupported();
        final HlsResume updated = state.withSegment(slot, size);
        state = updated;
        bytes += size;
        completed++;
        await _saveResume(
          item.id,
          updated.toJson(),
          force: true,
          segmentsDone: completed,
          downloaded: bytes,
        );
        await _checkStorage(item.id);

        final Duration now = clock.elapsed;
        if (now - lastReport >= _progressInterval) {
          lastReport = now;
          _progress(
            item: item,
            fraction: count == 0 ? 0 : completed / count,
            downloaded: bytes,
            total: 0,
            speed: (bytes / math.max(1, now.inMilliseconds / 1000)).round(),
            quality: quality,
          );
        }
      }
    }

    final List<Future<void>> workers = <Future<void>>[
      for (int index = 0; index < math.min(_segmentWorkers, pending.length); index++)
        worker(),
    ];
    await Future.wait(workers);

    if (token.isCancelled) throw _Cancelled();
    if (state.done.length != count) {
      // A segment vanished between the resume and the merge; the next start
      // fetches exactly those.
      throw _Unsupported();
    }
    _logSpeed('hls-segments', bytes, clock.elapsed, _segmentWorkers);

    final List<String> names = <String>[
      for (int index = 0; index < count; index++) _segmentName(index),
    ];
    final bool merged = await _mergeHls(
      folder: folder,
      media: media,
      names: names,
      keyFiles: keyFiles,
      initFile: initFile,
      item: item,
      quality: quality,
    );
    if (merged) {
      await _saveResume(item.id, null, clear: true, force: true);
      return;
    }

    // Merging is declined for this stream: keep the self-contained playlist.
    final String playlist = buildLocalPlaylist(
      media: media,
      segmentFiles: names,
      keyFiles: keyFiles,
      initFile: initFile,
    );
    final File index = File('${folder.path}/index.m3u8');
    await index.writeAsString(playlist, flush: true);

    final int total = await _folderBytes(folder);
    await _complete(item, index.path, total, total, quality);
  }

  static String _segmentName(int index) =>
      'seg_${index.toString().padLeft(5, '0')}.ts';

  /// Decrypts and concatenates the segments into one file; the platform does
  /// the work off the interface thread.
  Future<bool> _mergeHls({
    required Directory folder,
    required HlsMedia media,
    required List<String> names,
    required List<String> keyFiles,
    required String? initFile,
    required DownloadItem item,
    required String quality,
  }) async {
    final String extension = initFile == null ? 'ts' : 'mp4';
    final File output = File('${folder.path}/episode.$extension');
    final List<HlsSegmentSource> sources = <HlsSegmentSource>[];
    for (int index = 0; index < names.length; index++) {
      final int key = index < media.keyForSegment.length
          ? media.keyForSegment[index]
          : -1;
      sources.add(
        HlsSegmentSource(
          path: '${folder.path}/${names[index]}',
          keyPath: key >= 0 && key < keyFiles.length
              ? '${folder.path}/${keyFiles[key]}'
              : null,
          iv: key >= 0 && key < media.keys.length ? media.keys[key].iv : null,
        ),
      );
    }

    final bool ok = await _mediaLibrary.mergeSegments(
      outputPath: output.path,
      segments: sources,
      initPath: initFile == null ? null : '${folder.path}/$initFile',
    );
    if (!ok || !await output.exists()) return false;

    final int size = await output.length();
    await _complete(item, output.path, size, size, quality);

    // The temporary segments, keys and playlist have no further use.
    for (final String name in <String>[
      ...names,
      ...keyFiles,
      ?initFile,
      'index.m3u8',
    ]) {
      final File file = File('${folder.path}/$name');
      try {
        if (await file.exists()) await file.delete();
      } on Object {
        // A file still held by the platform is cleaned next time.
      }
    }
    return true;
  }

  Future<String> _text(
    Uri uri,
    Map<String, String> headers,
    CancelToken token,
  ) async {
    final Response<String> response = await _dio.get<String>(
      uri.toString(),
      options: Options(
        responseType: ResponseType.plain,
        headers: headers,
        validateStatus: (int? status) => status != null && status < 400,
      ),
      cancelToken: token,
    );
    final String? body = response.data;
    if (body == null || !body.contains('#EXTM3U')) throw _Unsupported();
    return body;
  }

  Future<int> _file(
    Uri uri,
    File target,
    Map<String, String> headers,
    CancelToken token,
  ) async {
    final Response<ResponseBody> response = await _dio.get<ResponseBody>(
      uri.toString(),
      options: Options(
        responseType: ResponseType.stream,
        headers: headers,
        validateStatus: (int? status) => status != null && status < 500,
      ),
      cancelToken: token,
    );
    final int status = response.statusCode ?? 0;
    if (status >= 400) {
      if (status == 401 || status == 403 || status == 410) throw _Expired();
      throw _Unsupported();
    }
    // A segment is written apart and published only when it fully arrived, so
    // a broken transfer can never look like a finished segment.
    final File part = File('${target.path}.part');
    final IOSink sink = part.openWrite();
    int written = 0;
    try {
      await for (final List<int> chunk in response.data!.stream.timeout(
        _stallTimeout,
      )) {
        if (token.isCancelled) throw _Cancelled();
        sink.add(chunk);
        written += chunk.length;
        await _limiter.account(chunk.length);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    if (token.isCancelled) throw _Cancelled();
    if (await target.exists()) await target.delete();
    await part.rename(target.path);
    return written;
  }

  Future<int> _folderBytes(Directory folder) async {
    int total = 0;
    await for (final FileSystemEntity entity in folder.list(recursive: true)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } on Object {
          // A file removed mid-walk contributes nothing.
        }
      }
    }
    return total;
  }

  int _bytesPerSecond(DownloadPreferences prefs) {
    if (prefs.maxSpeedMbps <= 0) return 0;
    return (prefs.maxSpeedMbps * 1024 * 1024 / 8).round();
  }

  /// Storage is checked while the transfer runs, not only before it starts:
  /// the disk can fill under a long episode. The environment is the single
  /// source of the device state, so the rule cannot drift between steps.
  Future<void> _checkStorage(String id) async {
    final DateTime now = DateTime.now();
    final DateTime? last = _lastStorageCheck[id];
    if (last != null && now.difference(last) < _storageInterval) return;
    _lastStorageCheck[id] = now;
    await _refreshConditions();
    if (_conditions.gate == DownloadGate.storage) {
      throw _Waiting(DownloadGate.storage);
    }
  }

  Future<void> _saveResume(
    String id,
    Map<String, Object?>? resume, {
    bool clear = false,
    bool force = false,
    int? segmentsDone,
    int? downloaded,
  }) async {
    final DownloadItem? item = _find(id);
    if (item == null) return;
    _mutate(
      id,
      (DownloadItem value) => value.copyWith(
        resume: resume,
        clearResume: clear,
        segmentsDone: segmentsDone,
        downloadedBytes: downloaded,
      ),
    );
    await _persist(id, force: force);
  }

  void _progress({
    required DownloadItem item,
    required double fraction,
    required int downloaded,
    required int total,
    required int speed,
    required String quality,
  }) {
    final DateTime now = DateTime.now();
    final DateTime? last = _lastProgress[item.id];
    if (last != null && now.difference(last) < _progressInterval) return;
    _lastProgress[item.id] = now;

    final DownloadItem? current = _find(item.id);
    if (current == null || !current.status.isRunning) return;

    _mutate(
      item.id,
      (DownloadItem value) => value.copyWith(
        status: DownloadStatus.downloading,
        progress: fraction.clamp(0, 1),
        downloadedBytes: downloaded,
        totalBytes: total,
        speed: speed,
        quality: quality,
      ),
    );

    if (!_prefs.notifications) return;
    final DateTime? lastNotify = _lastNotify[item.id];
    if (lastNotify != null && now.difference(lastNotify) < _notifyInterval) {
      return;
    }
    _lastNotify[item.id] = now;
    final AppLocalizations l10n = _localize();
    final int percent = (fraction * 100).clamp(0, 100).round();
    final int remainingBytes = (total - downloaded).clamp(0, total);
    final String? eta = speed > 0 && remainingBytes > 0
        ? l10n.downloadEtaMinutes(
            (remainingBytes / speed / 60).ceil().clamp(1, 999),
          )
        : null;
    unawaited(
      _notifications.progress(
        downloadId: item.id,
        title: item.anime.title,
        body: <String>[_episodeLabel(item), '$percent%', ?eta].join(' • '),
        percent: percent,
        coverUrl: item.anime.coverUrl,
        pauseLabel: l10n.downloadPause,
        cancelLabel: l10n.downloadCancel,
      ),
    );
    _summarize(l10n);
  }

  /// For two or more running downloads, one grouped line under the rest.
  void _summarize(AppLocalizations l10n) {
    final List<DownloadItem> active = <DownloadItem>[
      for (final DownloadItem item in items)
        if (item.status.isActive) item,
    ];
    if (active.length < 2) {
      unawaited(
        NotificationService.instance.cancelDownload(
          AppNotificationTokens.summaryId,
        ),
      );
      return;
    }
    final int average = active.isEmpty
        ? 0
        : (active.fold<double>(
                    0,
                    (double sum, DownloadItem item) => sum + item.progress,
                  ) /
                  active.length *
                  100)
              .round();
    unawaited(
      _notifications.summary(
        title: l10n.downloadsRunningTitle(active.length),
        lines: <String>[
          for (final DownloadItem item in active.take(5))
            '${item.anime.title} • ${(item.progress * 100).clamp(0, 100).round()}%',
        ],
        percent: average,
      ),
    );
  }

  /// «الحلقة 7» for a series, a popcorn for a film.
  String _episodeLabel(DownloadItem item) {
    if (item.anime.type == AnimeType.movie) return '🍿';
    return _localize().episodeBadge(item.episodeNumber);
  }

  Future<void> _complete(
    DownloadItem item,
    String path,
    int downloaded,
    int total,
    String quality,
  ) async {
    final DownloadItem? current = _find(item.id);
    if (current == null) return;

    final DownloadItem done = current.copyWith(
      status: DownloadStatus.completed,
      progress: 1,
      speed: 0,
      downloadedBytes: downloaded,
      totalBytes: total,
      localPath: path,
      quality: quality,
      failure: null,
      clearFailure: true,
    );
    await _store.put(done);
    _lastProgress.remove(item.id);
    DiagnosticsLog.instance.event(
      'download',
      'completed ${item.id} bytes=$total',
    );
    // The slot is free the moment the file is whole; the optional copy to
    // Movies must not hold the next queued episode back.
    unawaited(_pump());

    if (_prefs.showInGallery) {
      final LibraryFile? published = await _publishToLibrary(current, path);
      if (published != null) {
        await _store.put(
          done.copyWith(
            localPath: published.path.isEmpty ? path : published.path,
            sharedUri: published.uri,
          ),
        );
      }
    }

    await _notifications.clear(item.id);
    final AppLocalizations l10n = _localize();
    if (_prefs.notifications) {
      unawaited(
        _notifications.completed(
          title: item.anime.title,
          body: item.anime.type == AnimeType.movie
              ? l10n.notificationMovieAvailable
              : l10n.downloadCompletedNotification(item.episodeNumber),
          coverUrl: item.anime.coverUrl,
          // Tapping it opens the episode itself, from the local file.
          route: '/watch/${item.episodeRef.opaque}?offline=1',
        ),
      );
    }
  }

  /// Copies the finished file into `Movies/Anilord/<title>/` and returns its
  /// address. The app copy is removed afterwards so exactly one playable file
  /// exists, and the player opens that same file for offline viewing.
  Future<LibraryFile?> _publishToLibrary(DownloadItem item, String path) async {
    try {
      if (!await _mediaLibrary.requestAccess()) {
        return null;
      }

      final String extension = path.toLowerCase().endsWith('.ts')
          ? 'ts'
          : 'mp4';
      final bool isMovie = item.anime.type == AnimeType.movie;
      final String? customName = item.fileName;
      final String displayName = customName == null || customName.trim().isEmpty
          ? libraryDisplayName(
              title: item.anime.title,
              episodeNumber: item.episodeNumber,
              isMovie: isMovie,
              extension: extension,
            )
          : '${sanitizeLibraryName(customName)}.$extension';
      final String title = isMovie
          ? '${item.anime.title} 🍿'
          : '${item.anime.title} ${item.episodeNumber}';
      final LibraryFile? published = await _mediaLibrary.publish(
        path: path,
        displayName: displayName,
        title: title,
        mimeType: extension == 'ts' ? 'video/mp2t' : 'video/mp4',
        album: sanitizeLibraryName(item.anime.title),
      );
      if (published == null) return null;
      // Without a readable path the app copy stays as the playable file.
      if (published.path.isEmpty) return published;

      final File local = File(path);
      try {
        if (await local.exists()) await local.delete();
      } on Object {
        // The shared copy is playable even when the old file stays behind.
      }
      return published;
    } on Object catch (error) {
      _log('publish', error);
      return null;
    }
  }

  void _notifyWaiting(DownloadItem item, DownloadGate gate) {
    if (!_prefs.notifications) return;
    final AppLocalizations l10n = _localize();
    final String body = switch (gate) {
      DownloadGate.offline => l10n.downloadWaitingConnection,
      DownloadGate.wifiOnly => l10n.downloadWaitingWifi,
      DownloadGate.chargingOnly => l10n.downloadWaitingCharging,
      DownloadGate.lowBattery => l10n.downloadWaitingBattery,
      DownloadGate.storage => l10n.downloadWaitingStorage,
      DownloadGate.none => l10n.downloadWaitingConnection,
    };
    unawaited(
      _notifications.waiting(
        downloadId: item.id,
        title: item.anime.title,
        body: '${_episodeLabel(item)} • $body',
        percent: (item.progress * 100).clamp(0, 100).round(),
        coverUrl: item.anime.coverUrl,
        resumeLabel: l10n.downloadResume,
        cancelLabel: l10n.downloadCancel,
      ),
    );
  }

  void _notifyFailed(String body, {DownloadItem? item}) {
    final AppLocalizations l10n = _localize();
    if (item != null && _prefs.notifications) {
      unawaited(
        _notifications.failed(
          downloadId: item.id,
          title: item.anime.title,
          body: body,
          coverUrl: item.anime.coverUrl,
          retryLabel: l10n.downloadRetry,
          cancelLabel: l10n.downloadCancel,
        ),
      );
      return;
    }
    unawaited(
      _notifications.completed(
        title: item?.anime.title ?? l10n.downloadsTitle,
        body: body,
        coverUrl: item?.anime.coverUrl ?? '',
        route: '/downloads',
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _connectivity?.cancel();
    _conditionTimer?.cancel();
    for (final CancelToken token in _tokens.values) {
      token.cancel();
    }
    _tokens.clear();
    _store.dispose();
  }

  static void _log(String step, Object error) {
    if (!kDebugMode) return;
    debugPrint('[download:$step] ${error.runtimeType}');
  }

  /// Debug-only throughput line, used for the speed measurements.
  static void _logSpeed(
    String label,
    int bytes,
    Duration elapsed,
    int connections,
  ) {
    if (!kDebugMode) return;
    final double seconds = elapsed.inMilliseconds / 1000;
    if (seconds <= 0 || bytes <= 0) return;
    final double mbps = bytes / 1024 / 1024 / seconds;
    debugPrint(
      '[download] $label ${mbps.toStringAsFixed(2)} MB/s '
      '($bytes bytes, ${seconds.toStringAsFixed(1)}s, '
      '$connections connections)',
    );
  }
}
