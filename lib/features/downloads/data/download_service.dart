// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/sources/stream_resolver.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/features/downloads/data/download_background.dart';
import 'package:anilord/features/downloads/data/download_diagnostics.dart';
import 'package:anilord/features/downloads/data/download_notifications.dart';
import 'package:anilord/features/downloads/data/download_store.dart';
import 'package:anilord/features/downloads/data/hls_playlist.dart';
import 'package:anilord/features/downloads/data/media_library.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/downloads/domain/download_preferences.dart';
import 'package:anilord/features/downloads/domain/download_rules.dart';
import 'package:anilord/features/notifications/data/notification_inbox.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';
import 'package:anilord/features/notifications/domain/app_notification.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:disk_space_plus/disk_space_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What happened when a download was requested.
enum DownloadStart { started, exists, insufficientSpace, failed }

typedef DownloadResolver =
    Future<List<ResolvedServer>> Function(EpisodeRef ref, {bool refresh});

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

  Future<void> cancel(String id);

  Future<void> delete(String id);

  Future<void> deleteGroup(AnimeRef anime);

  Future<void> deleteEverything();

  Future<void> pauseAll();

  Future<void> resumeAll();

  /// Lets one waiting task continue on mobile data once, even when Wi-Fi only
  /// is on; it applies to that task's current run only.
  Future<void> resumeOnMobileData(String id);

  /// Points NEW downloads at the storage choice without moving existing files.
  void applyStorageLocation(DownloadStorageLocation location);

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

class _LinkExpired implements Exception {}

class _RangeUnsupported implements Exception {}

class _Aborted implements Exception {}

class _Incomplete implements Exception {}

class _TransferAbort {
  bool stopped = false;
}

/// The preference key that makes the integrity check run exactly once after
/// the update that introduced it.
const String downloadIntegrityCheckKey = 'downloads.integrity.v1';

/// Checks one completed file without decoding it: it must exist, be non-empty,
/// match the stored total when one was recorded, and carry a valid container
/// signature (an `ftyp` box for MP4, a sync byte for raw MPEG-TS).
Future<bool> verifyCompletedDownload(DownloadItem item) async {
  final String? path = item.localPath;
  if (path == null || path.isEmpty) return false;
  try {
    final File file = File(path);
    if (!await file.exists()) return false;
    final int size = await file.length();
    if (size <= 0) return false;
    final String lower = path.toLowerCase();
    if (lower.endsWith('.m3u8')) {
      return item.totalBytes <= 0 || size <= item.totalBytes;
    }
    if (item.totalBytes > 0 && size != item.totalBytes) return false;
    if (lower.endsWith('.mp4')) return await _hasMp4Header(file);
    if (lower.endsWith('.ts')) {
      final List<int> head = await file.openRead(0, 1).first;
      return head.isNotEmpty && head.first == 0x47;
    }
    return true;
  } on Object {
    return false;
  }
}

Future<bool> _hasMp4Header(File file) async {
  try {
    final int size = await file.length();
    if (size < 8) return false;
    final List<int> head = await file
        .openRead(0, math.min(64, size))
        .fold<List<int>>(<int>[], (List<int> all, List<int> part) {
          all.addAll(part);
          return all;
        });
    if (head.length < 8) return false;
    // Every MP4 begins with a box whose type is `ftyp` (offset 4..8).
    if (head[4] == 0x66 &&
        head[5] == 0x74 &&
        head[6] == 0x79 &&
        head[7] == 0x70) {
      return true;
    }
    // Some fragmented MP4 files put a small free/skip box first; accept an
    // `ftyp` box anywhere in the first 64 bytes.
    final String text = String.fromCharCodes(head);
    return text.contains('ftyp');
  } on Object {
    return false;
  }
}

/// Downloads MP4 files and HLS episodes through the same verified streams the
/// player uses: it walks the resolved servers, honours the quality preference,
/// enforces the speed cap, splits MP4 transfers over several connections when
/// the host allows ranges, resumes every range independently, writes HLS
/// segments atomically and merges HLS segments into one playable file that is
/// published to the device library.
class HttpDownloadService implements DownloadService {
  HttpDownloadService({
    required DownloadStore store,
    required AnimeRepository Function() repository,
    required DownloadPreferences Function() preferences,
    required AppLocalizations Function() localize,
    DownloadNotifications notifications = const DownloadNotifications(),
    MediaLibrary mediaLibrary = const MediaLibrary(),
    DownloadBackground? background,
    DownloadResolver? resolveOverride,
    Future<Directory> Function(DownloadStorageLocation)? resolveStorageRoot,
    Dio? dio,
  }) : _store = store,
       _repository = repository,
       _readPreferences = preferences,
       _localize = localize,
       _notifications = notifications,
       _mediaLibrary = mediaLibrary,
       _background = background ?? DownloadBackground(),
       _resolveOverride = resolveOverride,
       _resolveStorageRoot = resolveStorageRoot,
       _dio = dio ?? _defaultDio();

  static Dio _defaultDio() => Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(minutes: 5),
      followRedirects: true,
      maxRedirects: 5,
    ),
  );

  final DownloadStore _store;

  /// Read on every resolve, so a refreshed source list is picked up without
  /// recreating the downloader and killing its running transfers.
  final AnimeRepository Function() _repository;
  final DownloadPreferences Function() _readPreferences;
  final AppLocalizations Function() _localize;
  final DownloadNotifications _notifications;
  final MediaLibrary _mediaLibrary;
  final DownloadBackground _background;
  final DownloadResolver? _resolveOverride;
  final Future<Directory> Function(DownloadStorageLocation)? _resolveStorageRoot;
  final Dio _dio;

  static const int _storageReserveBytes = 120 * 1024 * 1024;
  static const int _segmentWorkers = 6;
  static const int _mp4Workers = 4;
  static const int _parallelThreshold = 4 * 1024 * 1024;
  static const int _maxAttempts = 3;
  static const Duration _progressInterval = Duration(milliseconds: 400);

  /// The shade is redrawn far less often than the page: every update replaces
  /// a notification, and doing that on each tick makes the bar stutter.
  static const Duration _notifyInterval = Duration(milliseconds: 1200);
  static const Duration _persistInterval = Duration(seconds: 3);

  final Map<String, CancelToken> _tokens = <String, CancelToken>{};
  final Set<String> _networkPaused = <String>{};
  final Set<String> _mobileAllowedOnce = <String>{};
  StreamSubscription<List<ConnectivityResult>>? _connectivity;
  DateTime _lastPersist = DateTime.fromMillisecondsSinceEpoch(0);
  final Map<String, DateTime> _lastProgress = <String, DateTime>{};
  final Map<String, DateTime> _lastNotify = <String, DateTime>{};
  bool _wifi = true;
  bool _online = true;
  bool _disposed = false;
  bool _pumping = false;

  @override
  List<DownloadItem> get items => _store.items;

  @override
  Stream<List<DownloadItem>> watch() => _store.watch();

  DownloadPreferences get _prefs => _readPreferences();

  @override
  Future<void> begin() async {
    await restore();
    try {
      final Connectivity connectivity = Connectivity();
      final List<ConnectivityResult> results = await connectivity
          .checkConnectivity();
      _applyConnectivityState(results);
      _connectivity = connectivity.onConnectivityChanged.listen(
        _applyConnectivityState,
      );
    } on Object {
      // Connectivity is an optimization; a failed probe assumes online.
    }
    unawaited(_pump());
  }

  void _applyConnectivityState(List<ConnectivityResult> results) {
    final bool online =
        results.isNotEmpty &&
        results.any((ConnectivityResult r) => r != ConnectivityResult.none);
    final bool wifi = _isWifiConnection(results);
    if (_online == online && _wifi == wifi) return;
    _online = online;
    _wifi = wifi;
    _onNetworkChanged();
  }

  /// Test seam: drives the same network transition path as the platform
  /// connectivity stream without needing a device.
  @visibleForTesting
  void debugSetNetwork({required bool online, bool wifi = true}) {
    if (_online == online && _wifi == wifi) return;
    _online = online;
    _wifi = wifi;
    _onNetworkChanged();
  }

  static bool _isWifiConnection(List<ConnectivityResult> results) =>
      results.contains(ConnectivityResult.wifi) ||
      results.contains(ConnectivityResult.ethernet);

  @override
  Future<void> restore() async {
    final List<DownloadItem> resumed = <DownloadItem>[];
    final bool autoResume = _prefs.autoResume;
    bool integrityChecked = true;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      integrityChecked = prefs.getBool(downloadIntegrityCheckKey) ?? false;
    } on Object {
      integrityChecked = true;
    }
    bool sawCompleted = false;
    for (final DownloadItem item in _store.items) {
      final bool interrupted =
          item.status == DownloadStatus.downloading ||
          item.status == DownloadStatus.preparing;
      if (interrupted) {
        resumed.add(
          item.copyWith(
            status: autoResume ? DownloadStatus.queued : DownloadStatus.paused,
            speed: 0,
            payloadComplete: false,
          ),
        );
        continue;
      }
      if (item.status == DownloadStatus.completed) {
        sawCompleted = true;
        // A file deleted outside the app is reported instead of looking
        // playable and failing at the first frame.
        final bool missing = await _missingFile(item);
        if (missing) {
          resumed.add(
            item.copyWith(
              status: DownloadStatus.failed,
              speed: 0,
              failure: _localize().downloadRemoved,
              failureReason: DownloadFailureReason.removed,
              payloadComplete: false,
            ),
          );
          continue;
        }
        if (!integrityChecked && !await verifyCompletedDownload(item)) {
          // One-time audit of files that may have been completed by an older
          // engine. The file is never deleted; the user sees «الملف تالف» and
          // can download it again.
          resumed.add(
            item.copyWith(
              status: DownloadStatus.failed,
              speed: 0,
              failure: _localize().downloadCorrupt,
              failureReason: DownloadFailureReason.corrupt,
              payloadComplete: false,
            ),
          );
          continue;
        }
      }
      resumed.add(item);
    }
    if (resumed.isNotEmpty) _store.commit(resumed);
    if (!integrityChecked) {
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setBool(downloadIntegrityCheckKey, true);
      } on Object {
        // The check will simply run again next launch.
      }
      if (sawCompleted) {
        DiagnosticsLog.instance.event('download', 'integrity check done');
      }
    }
    DiagnosticsLog.instance.event('download', 'restore=${resumed.length}');
    _syncBackground();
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

  bool _allowedFor(String id) {
    if (!_online) return false;
    if (!_prefs.wifiOnly || _wifi) return true;
    return _mobileAllowedOnce.contains(id);
  }

  void _onNetworkChanged() {
    if (_disposed) return;
    final bool allowed = _online && (!_prefs.wifiOnly || _wifi);
    if (!allowed) {
      for (final DownloadItem item in <DownloadItem>[...items]) {
        if (_mobileAllowedOnce.contains(item.id) && _online) continue;
        if (item.status == DownloadStatus.downloading ||
            item.status == DownloadStatus.preparing ||
            item.status == DownloadStatus.queued ||
            item.status == DownloadStatus.waitingForWifi) {
          if (item.status != DownloadStatus.waitingForWifi) {
            _networkPaused.add(item.id);
          }
          _cancelToken(item.id);
          if (item.status != DownloadStatus.waitingForWifi) {
            _transition(
              item.id,
              DownloadStatus.waitingForWifi,
              speed: 0,
              forcePersist: true,
            );
          }
        }
      }
      _syncBackground();
      if (_online && !_wifi) {
        _notifyFailed(_localize().downloadPausedOffWifi);
      }
      return;
    }
    // Back online: resume only what the network itself paused.
    final Set<String> ids = <String>{..._networkPaused};
    _networkPaused.clear();
    _mobileAllowedOnce.clear();
    for (final String id in ids) {
      final DownloadItem? item = _find(id);
      if (item == null) continue;
      if (item.status == DownloadStatus.waitingForWifi ||
          item.status == DownloadStatus.paused) {
        unawaited(resume(id));
      }
    }
    for (final DownloadItem item in <DownloadItem>[...items]) {
      if (item.status == DownloadStatus.waitingForWifi) {
        unawaited(resume(item.id));
      }
    }
    unawaited(_pump());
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
        existing.status != DownloadStatus.paused &&
        existing.status != DownloadStatus.cancelled) {
      return DownloadStart.exists;
    }
    if (existing == null && !await _hasStorage()) {
      DownloadDiagnostics.instance.recordStartError(
        id,
        DownloadStartError.noSpace,
      );
      return DownloadStart.insufficientSpace;
    }

    final DownloadQuality chosen = quality ?? _prefs.quality;
    final String? name = (fileName ?? '').trim().isEmpty
        ? null
        : fileName!.trim();
    DownloadItem item = existing != null
        ? existing.copyWith(
            quality: chosen.resolution,
            height: chosen.height,
            fileName: name,
          )
        : newDownloadItem(
            anime: anime,
            episode: episode,
            quality: chosen.resolution,
            height: chosen.height,
            fileName: name,
          );
    final bool reset =
        existing != null &&
        (existing.failureReason == DownloadFailureReason.corrupt ||
            existing.failureReason == DownloadFailureReason.removed ||
            existing.quality != chosen.resolution ||
            existing.height != chosen.height ||
            existing.fileName != name);
    if (reset) item = _resetTransferState(item);
    final DownloadItem queued = item.copyWith(
      status: DownloadStatus.queued,
      speed: 0,
      failure: null,
      clearFailure: true,
      payloadComplete: false,
    );
    await _store.put(queued);
    _syncBackground();
    DiagnosticsLog.instance.event(
      'download',
      'queued ${queued.id} h=${queued.height}',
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

  DownloadItem _resetTransferState(DownloadItem item) => item.copyWith(
    progress: 0,
    downloadedBytes: 0,
    totalBytes: 0,
    speed: 0,
    clearLocalPath: true,
    clearSharedUri: true,
    clearRanges: true,
    clearServerTag: true,
    clearSegments: true,
    clearSegmentCount: true,
    clearSegmentBytes: true,
    clearPlaylistSignature: true,
    clearResolvedQuality: true,
    payloadComplete: false,
  );

  @override
  Future<void> startMany({
    required AnimeSummary anime,
    required List<Episode> episodes,
    DownloadQuality? quality,
    Map<String, String>? fileNames,
  }) async {
    for (final Episode episode in episodes) {
      await start(
        anime: anime,
        episode: episode,
        quality: quality,
        fileName: fileNames?[episode.ref.opaque],
      );
    }
  }

  Future<bool> _hasStorage() async {
    try {
      final double? free = await DiskSpacePlus().getFreeDiskSpace;
      if (free == null) return true;
      return free * 1024 * 1024 > _storageReserveBytes;
    } on Object {
      return true;
    }
  }

  @override
  Future<void> pause(String id) async {
    final DownloadItem? item = _find(id);
    if (item == null) return;
    _networkPaused.remove(id);
    _mobileAllowedOnce.remove(id);
    _cancelToken(id);
    final DownloadItem paused = item.copyWith(
      status: DownloadStatus.paused,
      speed: 0,
    );
    await _store.put(paused);
    _syncBackground();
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
    if (item == null ||
        item.status == DownloadStatus.downloading ||
        item.status == DownloadStatus.preparing) {
      return;
    }
    _networkPaused.remove(id);
    final bool reset =
        item.failureReason == DownloadFailureReason.corrupt ||
        item.failureReason == DownloadFailureReason.removed;
    final DownloadItem base = reset ? _resetTransferState(item) : item;
    await _store.put(
      base.copyWith(
        status: DownloadStatus.queued,
        speed: 0,
        failure: null,
        clearFailure: true,
        payloadComplete: reset ? false : null,
      ),
    );
    _syncBackground();
    DiagnosticsLog.instance.event('download', 'resume ${item.id}');
    unawaited(_pump());
  }

  @override
  Future<void> cancel(String id) async {
    DiagnosticsLog.instance.event('download', 'cancel $id');
    _cancelToken(id);
    _networkPaused.remove(id);
    _mobileAllowedOnce.remove(id);
    await _removeShared(id);
    await _store.deleteFiles(id);
    await _store.remove(id);
    await _notifications.clear(id);
    _syncBackground();
  }

  @override
  Future<void> delete(String id) async {
    DiagnosticsLog.instance.event('download', 'delete $id');
    _cancelToken(id);
    _networkPaused.remove(id);
    _mobileAllowedOnce.remove(id);
    await _removeShared(id);
    await _store.deleteFiles(id);
    await _store.remove(id);
    await _notifications.clear(id);
    _syncBackground();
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
  Future<void> resumeOnMobileData(String id) async {
    final DownloadItem? item = _find(id);
    if (item == null) return;
    _mobileAllowedOnce.add(id);
    _networkPaused.remove(id);
    if (item.status == DownloadStatus.waitingForWifi ||
        item.status == DownloadStatus.paused) {
      await resume(id);
    } else {
      unawaited(_pump());
    }
  }

  @override
  void applyStorageLocation(DownloadStorageLocation location) {
    final Future<Directory> Function(DownloadStorageLocation)? resolve =
        _resolveStorageRoot;
    if (resolve == null || _disposed) return;
    unawaited(() async {
      try {
        final Directory root = await resolve(location);
        if (_disposed) return;
        if (!await root.exists()) await root.create(recursive: true);
        _store.setRootForNew(root);
      } on Object {
        // Keep the previous destination when the new one cannot be opened.
      }
    }());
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
    if (!preferences.wifiOnly) _mobileAllowedOnce.clear();
    _onNetworkChanged();
    // A concurrency change takes effect on the queue at once.
    unawaited(_pump());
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

  /// The one place a task changes state. A move the table forbids is refused
  /// and logged instead of corrupting the queue.
  bool _transition(
    String id,
    DownloadStatus to, {
    String? failure,
    DownloadFailureReason? reason,
    int? speed,
    bool forcePersist = false,
  }) {
    final DownloadItem? item = _find(id);
    if (item == null) return false;
    if (!canTransition(item.status, to)) {
      DiagnosticsLog.instance.event(
        'download',
        'refused ${item.status.name}->${to.name} $id',
      );
      return false;
    }
    _mutate(
      id,
      (DownloadItem value) => value.copyWith(
        status: to,
        speed: speed ?? value.speed,
        failure: failure,
        failureReason: reason,
        clearFailure: failure == null,
      ),
      persist: forcePersist,
    );
    return true;
  }

  void _mutate(
    String id,
    DownloadItem Function(DownloadItem) change, {
    bool persist = false,
  }) {
    final List<DownloadItem> next = <DownloadItem>[
      for (final DownloadItem item in items)
        if (item.id == id) change(item) else item,
    ];
    _store.commit(next);
    if (persist) {
      unawaited(_saveNow(id));
    } else {
      _persistIfDue(id);
    }
    _syncBackground();
  }

  Future<void> _saveNow(String id) async {
    final DownloadItem? item = _find(id);
    if (item == null) return;
    try {
      await _store.put(item);
    } on Object {
      // A failed write is retried by the next progress tick.
    }
  }

  void _persistIfDue(String id, {bool force = false}) {
    final DateTime now = DateTime.now();
    if (!force && now.difference(_lastPersist) < _persistInterval) return;
    _lastPersist = now;
    final DownloadItem? item = _find(id);
    if (item != null) unawaited(_store.put(item));
  }

  void _syncBackground() {
    if (_disposed) return;
    final List<DownloadItem> active = <DownloadItem>[
      for (final DownloadItem item in items)
        if (item.status.isActive) item,
    ];
    if (active.isEmpty) {
      unawaited(
        _background.sync(
          active: false,
          title: _localize().downloadsTitle,
          body: '',
          percent: 0,
        ),
      );
      return;
    }
    final int percent = active.isEmpty
        ? 0
        : (active.fold<double>(
                    0,
                    (double sum, DownloadItem item) => sum + item.progress,
                  ) /
                  active.length *
                  100)
              .round()
              .clamp(0, 100);
    final AppLocalizations l10n = _localize();
    final String title = l10n.downloadsTitle;
    final String body = active.length == 1
        ? '${active.first.anime.title} • $percent%'
        : l10n.downloadsRunningTitle(active.length);
    unawaited(
      _background.sync(
        active: true,
        title: title,
        body: body,
        percent: percent,
      ),
    );
  }

  Future<void> _pump() async {
    if (_disposed || _pumping) return;
    _pumping = true;
    try {
      while (!_disposed) {
        final DownloadPreferences prefs = _prefs;
        for (final DownloadItem item in <DownloadItem>[...items]) {
          if (item.status == DownloadStatus.queued && !_allowedFor(item.id)) {
            _networkPaused.add(item.id);
            _mutate(
              item.id,
              (DownloadItem value) =>
                  value.copyWith(status: DownloadStatus.waitingForWifi),
              persist: true,
            );
          }
        }
        // Strictly in queue order — the oldest request first, so episode 1
        // starts before episode 2 — and never past the concurrency limit.
        final List<DownloadItem> allowedItems = <DownloadItem>[
          for (final DownloadItem item in items)
            if (item.status != DownloadStatus.queued || _allowedFor(item.id))
              item,
        ];
        final List<String> startable = nextStartableIds(
          allowedItems,
          limit: prefs.concurrentDownloads.clamp(1, 3),
        );
        if (startable.isEmpty) return;
        final DownloadItem? next = _find(startable.first);
        if (next == null) return;
        if (!_transition(next.id, DownloadStatus.downloading)) return;
        await _store.put(_find(next.id) ?? next);
        unawaited(_run(next.id));
      }
    } finally {
      _pumping = false;
    }
  }

  Future<void> _run(String id) async {
    final DownloadItem? item = _find(id);
    if (item == null) {
      unawaited(_pump());
      return;
    }
    final CancelToken token = CancelToken();
    _tokens[id] = token;

    try {
      _mutate(
        id,
        (DownloadItem value) =>
            value.copyWith(status: DownloadStatus.preparing, speed: 0),
        persist: true,
      );
      var attempt = 0;
      while (true) {
        try {
          await _resolve(_find(id) ?? item, token);
          break;
        } on _Cancelled {
          rethrow;
        } on _LinkExpired {
          rethrow;
        } on _Unsupported {
          rethrow;
        } on Object catch (error) {
          if (token.isCancelled) throw _Cancelled();
          if (_shouldPauseForNetwork(error, id)) {
            _pauseForNetwork(id);
            return;
          }
          attempt++;
          if (attempt >= _maxAttempts) rethrow;
          await Future<void>.delayed(retryDelay(attempt));
          if (token.isCancelled) throw _Cancelled();
        }
      }
    } on _Cancelled {
      // The pause or cancel path already stored the new state.
    } on _LinkExpired {
      if (_find(id)?.status == DownloadStatus.downloading ||
          _find(id)?.status == DownloadStatus.preparing) {
        const DownloadFailureReason reason = DownloadFailureReason.linkExpired;
        DownloadDiagnostics.instance.recordFailureReason(id, reason);
        _transition(
          id,
          DownloadStatus.failed,
          speed: 0,
          failure: _reasonText(reason),
          reason: reason,
          forcePersist: true,
        );
        await _saveNow(id);
        _notifyFailed(_reasonText(reason), item: _find(id) ?? item);
      }
    } on _Unsupported {
      if (_find(id)?.status == DownloadStatus.downloading ||
          _find(id)?.status == DownloadStatus.preparing) {
        DownloadDiagnostics.instance.recordFailureReason(
          id,
          DownloadFailureReason.noLinks,
        );
        _transition(
          id,
          DownloadStatus.failed,
          speed: 0,
          failure: _localize().downloadUnavailable,
          reason: DownloadFailureReason.noLinks,
          forcePersist: true,
        );
        await _saveNow(id);
        _notifyFailed(_localize().downloadFailed, item: _find(id) ?? item);
      }
    } on Object catch (error, stack) {
      if (token.isCancelled) return;
      if (_shouldPauseForNetwork(error, id)) {
        _pauseForNetwork(id);
        return;
      }
      DiagnosticsLog.instance.error('download', error, stack);
      DownloadDiagnostics.instance.recordStartError(
        id,
        DownloadStartError.unknown,
      );
      if (_find(id)?.status == DownloadStatus.downloading ||
          _find(id)?.status == DownloadStatus.preparing) {
        const DownloadFailureReason reason = DownloadFailureReason.serverError;
        _transition(
          id,
          DownloadStatus.failed,
          speed: 0,
          failure: _reasonText(reason),
          reason: reason,
          forcePersist: true,
        );
        await _saveNow(id);
        _notifyFailed(_localize().downloadFailed, item: _find(id) ?? item);
      }
    } finally {
      _tokens.remove(id);
      _syncBackground();
      if (!_disposed) unawaited(_pump());
    }
  }

  String _reasonText(DownloadFailureReason reason) =>
      reason.message(arabic: _localize().localeName.startsWith('ar'));

  bool _isNetworkError(Object error) {
    if (error is SocketException ||
        error is HttpException ||
        error is TimeoutException ||
        error is _Incomplete) {
      return true;
    }
    if (error is DioException) {
      return error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.error is SocketException;
    }
    return false;
  }

  bool _shouldPauseForNetwork(Object error, [String? id]) {
    final bool offline = !_online || (_prefs.wifiOnly && !_wifi);
    if (offline && id != null && _mobileAllowedOnce.contains(id)) return false;
    return offline && _isNetworkError(error);
  }

  void _pauseForNetwork(String id) {
    final DownloadItem? current = _find(id);
    if (current == null) return;
    _networkPaused.add(id);
    if (current.status == DownloadStatus.downloading ||
        current.status == DownloadStatus.preparing ||
        current.status == DownloadStatus.queued) {
      _transition(
        id,
        DownloadStatus.waitingForWifi,
        speed: 0,
        forcePersist: true,
      );
      unawaited(_saveNow(id));
    }
  }

  static bool _isExpiredStatus(int status) =>
      status == 401 || status == 403 || status == 410;

  /// Walks the verified servers in order and downloads the first stream that
  /// works. Expired links are re-resolved through the normal resolver and the
  /// same server is tried first; completed ranges and segments are preserved.
  Future<void> _resolve(DownloadItem item, CancelToken token) async {
    bool refreshed = false;
    int refreshes = 0;
    while (true) {
      final DownloadItem current = _find(item.id) ?? item;
      final List<ResolvedServer> servers = await _resolved(
        current.episodeRef,
        refresh: refreshed,
      );
      if (servers.isEmpty) throw _Unsupported();

      final DownloadPreferences prefs = _prefs;
      // The quality picked for this episode wins over the default.
      final List<int> wanted = <int>[
        current.height > 0 ? current.height : prefs.quality.height,
        prefs.fallbackQuality.height,
      ];

      final List<
        ({int position, ResolvedStream stream, String serverTag})
      > candidates = <({int position, ResolvedStream stream, String serverTag})>[];
      for (final ResolvedServer server in servers) {
        for (final ResolvedStream stream in server.streams) {
          candidates.add((
            position: candidates.length,
            stream: stream,
            serverTag: _serverTagOf(stream),
          ));
        }
      }
      final String? preferred = current.serverTag;
      candidates.sort((
        ({int position, ResolvedStream stream, String serverTag}) a,
        ({int position, ResolvedStream stream, String serverTag}) b,
      ) {
        if (refreshed && preferred != null) {
          final int byServer = (a.serverTag == preferred ? 0 : 1).compareTo(
            b.serverTag == preferred ? 0 : 1,
          );
          if (byServer != 0) return byServer;
        }
        final int byQuality = _distance(
          a.stream,
          wanted,
        ).compareTo(_distance(b.stream, wanted));
        return byQuality != 0
            ? byQuality
            : a.position.compareTo(b.position);
      });

      bool sawExpired = false;
      for (final ({int position, ResolvedStream stream, String serverTag})
          candidate in candidates) {
        final ResolvedStream stream = candidate.stream;
        if (token.isCancelled) throw _Cancelled();
        if (stream.url.isEmpty) continue;
        final bool hls = stream.isHls || stream.format == VideoFormat.hls;
        if (!hls && stream.format == VideoFormat.dash) continue;
        if (candidate.serverTag.isNotEmpty &&
            current.serverTag != candidate.serverTag) {
          _mutate(
            current.id,
            (DownloadItem value) =>
                value.copyWith(serverTag: candidate.serverTag),
          );
        }
        try {
          if (hls) {
            await _downloadHls(stream, current, token);
          } else {
            await _downloadMp4(stream, current, token);
          }
          return;
        } on _Cancelled {
          rethrow;
        } on _LinkExpired {
          sawExpired = true;
          break;
        } on _Aborted {
          // A sibling worker already failed; the first error is rethrown there.
          continue;
        } on Object catch (error) {
          if (token.isCancelled) throw _Cancelled();
          if (_shouldPauseForNetwork(error, current.id)) rethrow;
          _log('stream', error);
          // This stream cannot be fetched; try the next one.
        }
      }
      if (sawExpired && refreshes < 2) {
        refreshes++;
        refreshed = true;
        continue;
      }
      if (sawExpired) throw _LinkExpired();
      throw _Unsupported();
    }
  }

  /// The verified streams of an episode, with the raw mirrors as a fallback so
  /// a strict probe never blocks a download that would otherwise work.
  Future<List<ResolvedServer>> _resolved(
    EpisodeRef ref, {
    bool refresh = false,
  }) async {
    if (_resolveOverride != null) {
      try {
        return await _resolveOverride(ref, refresh: refresh);
      } on Object catch (error) {
        _log('resolve', error);
        return const <ResolvedServer>[];
      }
    }
    try {
      final List<ResolvedServer> resolved = await _repository().resolvedServers(
        ref,
        refresh: refresh,
      );
      if (resolved.isNotEmpty) return resolved;
    } on Object catch (error) {
      _log('resolve', error);
    }
    final List<VideoServer> servers = await _repository().servers(ref);
    return <ResolvedServer>[
      for (final VideoServer server in servers)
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
  }

  /// A stable, opaque server marker. It hashes the host only, so a refreshed
  /// signed URL on the same server keeps the same tag; the host itself is
  /// never stored or shown.
  static String _serverTagOf(ResolvedStream stream) {
    final Uri? uri = Uri.tryParse(stream.url);
    final String basis = (uri?.host.isNotEmpty ?? false)
        ? '${uri!.host}:${uri.port}'
        : stream.url.split('?').first;
    int hash = 0x811c9dc5;
    for (final int unit in basis.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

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

  static int _workerCount(int total) =>
      math.max(1, math.min(_mp4Workers, total ~/ (2 * 1024 * 1024)));

  static List<DownloadRange> _layoutRanges(int total, int workers) {
    final int count = math.max(1, workers);
    final int chunk = (total / count).ceil();
    final List<DownloadRange> ranges = <DownloadRange>[];
    for (int index = 0; index < count; index++) {
      final int start = index * chunk;
      if (start >= total) break;
      final int end = math.min(total, start + chunk) - 1;
      ranges.add(DownloadRange(start: start, end: end));
    }
    return ranges;
  }

  static bool _rangesMatch(
    List<DownloadRange> stored,
    List<DownloadRange> layout,
    int storedTotal,
    int total,
  ) {
    if (storedTotal != total || stored.length != layout.length) return false;
    for (int index = 0; index < layout.length; index++) {
      if (stored[index].start != layout[index].start ||
          stored[index].end != layout[index].end) {
        return false;
      }
    }
    return true;
  }

  Future<void> _downloadMp4(
    ResolvedStream stream,
    DownloadItem item,
    CancelToken token,
  ) async {
    final Directory folder = _store.folderFor(item.id);
    await folder.create(recursive: true);
    final File target = File('${folder.path}/video.mp4');
    final int total = stream.length;
    final bool canSplit =
        stream.supportsRanges && total >= _parallelThreshold;
    final List<DownloadRange> layout = _layoutRanges(
      total,
      _workerCount(total),
    );

    bool split = canSplit;
    if (canSplit) {
      // Verify that the server really honours ranges before opening several
      // writers; a host that ignores Range falls back to one stream.
      try {
        split = await _probeRanges(stream, token);
      } on _Cancelled {
        rethrow;
      }
    }

    if (!split) {
      final File part = File('${folder.path}/video.part');
      await _deleteIfExists(File('${folder.path}/video.part.tmp'));
      await _deleteRangeParts(folder);
      await _deleteIfExists(part);
      _mutate(
        item.id,
        (DownloadItem value) => value.copyWith(
          clearRanges: true,
          payloadComplete: false,
          downloadedBytes: 0,
          progress: 0,
          totalBytes: total > 0 ? total : value.totalBytes,
        ),
        persist: true,
      );
      await _downloadSingle(stream, part, item, token, target);
      return;
    }

    final DownloadItem current = _find(item.id) ?? item;
    final bool storedMatches = _rangesMatch(
      current.ranges,
      layout,
      current.totalBytes,
      total,
    );
    if (!storedMatches) {
      await _deleteRangeParts(folder);
      _mutate(
        item.id,
        (DownloadItem value) => value.copyWith(
          ranges: layout,
          totalBytes: total,
          downloadedBytes: 0,
          progress: 0,
          payloadComplete: false,
        ),
        persist: true,
      );
      await _saveNow(item.id);
    }
    // Leftovers of other transfer shapes must not be mixed into this one.
    await _deleteIfExists(File('${folder.path}/video.part'));
    await _deleteIfExists(File('${folder.path}/video.part.tmp'));
    await _deleteIfExists(File('${folder.path}/video.merge'));
    await _deleteStaleRangeParts(folder, layout.length);

    final DownloadItem now = _find(item.id) ?? item;
    final List<DownloadRange> reconciled = <DownloadRange>[];
    int doneTotal = 0;
    bool changed = false;
    for (int index = 0; index < layout.length; index++) {
      final DownloadRange slot = layout[index];
      final File part = File('${folder.path}/video.part.$index');
      int actual = 0;
      try {
        if (await part.exists()) actual = await part.length();
      } on Object {
        actual = 0;
      }
      if (actual > slot.length) {
        await _deleteIfExists(part);
        actual = 0;
      }
      final int storedDone = index < now.ranges.length
          ? now.ranges[index].done
          : 0;
      final DownloadRange range = slot.copyWith(
        done: actual.clamp(0, slot.length),
      );
      if (range.done != storedDone) changed = true;
      reconciled.add(range);
      doneTotal += range.done;
    }
    if (changed) {
      _mutate(
        item.id,
        (DownloadItem value) => value.copyWith(
          ranges: reconciled,
          downloadedBytes: doneTotal,
          totalBytes: total,
          progress: total > 0 ? doneTotal / total : 0,
          payloadComplete: false,
        ),
        persist: true,
      );
      await _saveNow(item.id);
    }

    if (reconciled.any((DownloadRange range) => !range.isComplete)) {
      try {
        await _downloadSplit(
          stream: stream,
          folder: folder,
          ranges: reconciled,
          item: item,
          token: token,
          total: total,
        );
      } on _RangeUnsupported {
        // The host stopped honouring ranges; restart this file as one stream.
        await _deleteRangeParts(folder);
        _mutate(
          item.id,
          (DownloadItem value) =>
              value.copyWith(clearRanges: true, payloadComplete: false),
          persist: true,
        );
        await _downloadSingle(
          stream,
          File('${folder.path}/video.part'),
          item,
          token,
          target,
        );
        return;
      }
    }
    if (token.isCancelled) throw _Cancelled();

    // Completion is accepted only when every range file has its full length.
    final List<DownloadRange> full = <DownloadRange>[];
    for (int index = 0; index < layout.length; index++) {
      final File part = File('${folder.path}/video.part.$index');
      final int length = await part.exists() ? await part.length() : 0;
      if (length != layout[index].length) throw _Incomplete();
      full.add(layout[index].copyWith(done: layout[index].length));
    }
    _mutate(
      item.id,
      (DownloadItem value) => value.copyWith(
        ranges: full,
        downloadedBytes: total,
        totalBytes: total,
        progress: total > 0 ? 1 : 0,
        payloadComplete: false,
      ),
      persist: true,
    );
    await _saveNow(item.id);

    await _mergeParts(folder, layout, target, total);
    if (token.isCancelled) throw _Cancelled();
    await _deleteRangeParts(folder);
    await _deleteIfExists(File('${folder.path}/video.merge'));
    await _complete(
      item,
      target.path,
      total,
      total,
      stream.quality,
      payloadComplete: true,
    );
  }

  Future<bool> _probeRanges(ResolvedStream stream, CancelToken token) async {
    try {
      final Response<ResponseBody> response = await _dio.get<ResponseBody>(
        stream.url,
        options: Options(
          responseType: ResponseType.stream,
          headers: <String, String>{
            ...stream.headers,
            HttpHeaders.rangeHeader: 'bytes=0-0',
          },
          validateStatus: (int? status) => status != null && status < 500,
        ),
        cancelToken: token,
      );
      final int status = response.statusCode ?? 0;
      if (_isExpiredStatus(status)) {
        await _closeStream(response.data?.stream);
        throw _LinkExpired();
      }
      final bool supports = status == 206;
      await _closeStream(response.data?.stream);
      return supports;
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel || token.isCancelled) {
        throw _Cancelled();
      }
      rethrow;
    }
  }

  Future<void> _closeStream(Stream<List<int>>? stream) async {
    if (stream == null) return;
    try {
      await stream.listen((_) {}).cancel();
    } on Object {
      // Closing a rejected probe is best effort.
    }
  }

  Future<void> _downloadSplit({
    required ResolvedStream stream,
    required Directory folder,
    required List<DownloadRange> ranges,
    required DownloadItem item,
    required CancelToken token,
    required int total,
  }) async {
    final List<int> done = <int>[
      for (final DownloadRange range in ranges) range.done,
    ];
    final _TransferAbort abort = _TransferAbort();
    final Stopwatch clock = Stopwatch()..start();
    Duration lastReport = Duration.zero;
    int windowBytes = 0;
    final _RateLimiter limiter = _RateLimiter(() => _bytesPerSecond(_prefs));

    void report() {
      final Duration elapsed = clock.elapsed;
      final Duration delta = elapsed - lastReport;
      if (delta <= Duration.zero) return;
      final int speed = (windowBytes / math.max(1, delta.inMicroseconds) * 1000000).round();
      lastReport = elapsed;
      windowBytes = 0;
      final List<DownloadRange> updated = <DownloadRange>[
        for (int index = 0; index < ranges.length; index++)
          ranges[index].copyWith(done: done[index]),
      ];
      final int downloaded = done.fold<int>(0, (int sum, int value) => sum + value);
      _progress(
        item: item,
        fraction: total > 0 ? downloaded / total : 0,
        downloaded: downloaded,
        total: total,
        speed: speed,
        quality: stream.quality,
        ranges: updated,
      );
    }

    report();
    final Timer reporter = Timer.periodic(
      _progressInterval,
      (Timer _) => report(),
    );
    Object? firstError;
    StackTrace? firstStack;
    try {
      final List<Future<void>> workers = <Future<void>>[];
      for (int index = 0; index < ranges.length; index++) {
        if (done[index] >= ranges[index].length) continue;
        final int slot = index;
        workers.add(() async {
          try {
            await _downloadRange(
              stream: stream,
              folder: folder,
              range: ranges[slot],
              index: slot,
              done: done,
              token: token,
              limiter: limiter,
              abort: abort,
              onBytes: (int bytes) {
                done[slot] += bytes;
                windowBytes += bytes;
              },
            );
          } on _Aborted {
            // Stopped because a sibling failed.
          } on Object catch (error, stack) {
            if (firstError == null) {
              firstError = error;
              firstStack = stack;
            }
            abort.stopped = true;
          }
        }());
      }
      await Future.wait(workers);
    } finally {
      reporter.cancel();
    }
    if (token.isCancelled) throw _Cancelled();
    if (firstError != null) {
      Error.throwWithStackTrace(firstError!, firstStack ?? StackTrace.current);
    }
    final Duration elapsed = clock.elapsed;
    _logSpeed('mp4-split', total, elapsed, ranges.length);
  }

  Future<void> _downloadRange({
    required ResolvedStream stream,
    required Directory folder,
    required DownloadRange range,
    required int index,
    required List<int> done,
    required CancelToken token,
    required _RateLimiter limiter,
    required _TransferAbort abort,
    required void Function(int bytes) onBytes,
  }) async {
    final int start = range.start + done[index];
    final int end = range.end;
    if (start > end) return;
    final File part = File('${folder.path}/video.part.$index');
    final Response<ResponseBody> response = await _dio.get<ResponseBody>(
      stream.url,
      options: Options(
        responseType: ResponseType.stream,
        headers: <String, String>{
          ...stream.headers,
          HttpHeaders.rangeHeader: 'bytes=$start-$end',
        },
        validateStatus: (int? status) => status != null && status < 500,
      ),
      cancelToken: token,
    );
    final int status = response.statusCode ?? 0;
    if (_isExpiredStatus(status)) {
      await _closeStream(response.data?.stream);
      throw _LinkExpired();
    }
    // A server that ignores the range would write the whole file into one
    // range part; fall back to the single-connection path.
    if (status != 206) {
      await _closeStream(response.data?.stream);
      throw _RangeUnsupported();
    }
    final int? expected = int.tryParse(
      response.headers.value(HttpHeaders.contentLengthHeader) ?? '',
    );
    final IOSink sink = part.openWrite(mode: FileMode.append);
    int written = 0;
    try {
      await for (final List<int> chunk in response.data!.stream) {
        if (token.isCancelled) throw _Cancelled();
        if (abort.stopped) throw _Aborted();
        final int remaining = end - start + 1 - written;
        if (remaining <= 0) break;
        final List<int> write = chunk.length <= remaining
            ? chunk
            : chunk.sublist(0, remaining);
        sink.add(write);
        written += write.length;
        onBytes(write.length);
        await limiter.account(write.length);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    if (token.isCancelled) throw _Cancelled();
    if (expected != null && written != expected) throw _Incomplete();
    if (start + written - 1 < end) throw _Incomplete();
  }

  /// One connection, used when the server does not support ranges. A partial
  /// file is restarted from zero, never appended unsafely.
  Future<void> _downloadSingle(
    ResolvedStream stream,
    File part,
    DownloadItem item,
    CancelToken token,
    File target,
  ) async {
    final Response<ResponseBody> response = await _dio.get<ResponseBody>(
      stream.url,
      options: Options(
        responseType: ResponseType.stream,
        headers: stream.headers,
        validateStatus: (int? status) => status != null && status < 500,
      ),
      cancelToken: token,
    );
    final int status = response.statusCode ?? 0;
    if (_isExpiredStatus(status)) {
      await _closeStream(response.data?.stream);
      throw _LinkExpired();
    }
    if (status >= 400) {
      await _closeStream(response.data?.stream);
      throw _Unsupported();
    }
    final int contentLength =
        int.tryParse(
          response.headers.value(HttpHeaders.contentLengthHeader) ?? '',
        ) ??
        0;
    final int expected = stream.length > 0 ? stream.length : contentLength;

    final _RateLimiter limiter = _RateLimiter(() => _bytesPerSecond(_prefs));
    final Stopwatch clock = Stopwatch()..start();
    int downloaded = 0;
    int windowBytes = 0;
    Duration windowStart = Duration.zero;

    final IOSink sink = part.openWrite(mode: FileMode.write);
    try {
      await for (final List<int> chunk in response.data!.stream) {
        if (token.isCancelled) throw _Cancelled();
        sink.add(chunk);
        downloaded += chunk.length;
        windowBytes += chunk.length;
        await limiter.account(chunk.length);

        final Duration elapsed = clock.elapsed;
        final Duration delta = elapsed - windowStart;
        if (delta >= _progressInterval) {
          final int speed = (windowBytes / math.max(1, delta.inMicroseconds) * 1000000)
              .round();
          windowBytes = 0;
          windowStart = elapsed;
          _progress(
            item: item,
            fraction: expected > 0 ? downloaded / expected : 0,
            downloaded: downloaded,
            total: expected,
            speed: speed,
            quality: stream.quality,
          );
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    if (token.isCancelled) throw _Cancelled();
    if (contentLength > 0 && downloaded != contentLength) throw _Incomplete();
    if (expected > 0 && downloaded != expected) throw _Incomplete();
    if (downloaded <= 0) throw _Incomplete();
    if (!await _hasMp4Header(part)) throw _Incomplete();
    await _replaceFile(part, target);
    await _verifyMp4(target, downloaded);
    _logSpeed('mp4-single', downloaded, clock.elapsed, 1);
    await _complete(
      item,
      target.path,
      downloaded,
      downloaded,
      stream.quality,
      payloadComplete: true,
    );
  }

  Future<void> _verifyMp4(File target, int expectedSize) async {
    if (!await target.exists()) throw _Incomplete();
    final int size = await target.length();
    if (expectedSize > 0 && size != expectedSize) throw _Incomplete();
    if (!await _hasMp4Header(target)) throw _Incomplete();
  }

  Future<void> _mergeParts(
    Directory folder,
    List<DownloadRange> layout,
    File target,
    int total,
  ) async {
    final File merged = File('${folder.path}/video.merge');
    await _deleteIfExists(merged);
    final IOSink out = merged.openWrite(mode: FileMode.write);
    try {
      for (int index = 0; index < layout.length; index++) {
        final File part = File('${folder.path}/video.part.$index');
        if (!await part.exists() || await part.length() != layout[index].length) {
          throw _Incomplete();
        }
        await out.addStream(part.openRead());
      }
      await out.flush();
    } finally {
      await out.close();
    }
    final int size = await merged.length();
    if (size != total) throw _Incomplete();
    if (!await _hasMp4Header(merged)) throw _Incomplete();
    await _replaceFile(merged, target);
    await _verifyMp4(target, total);
  }

  Future<void> _replaceFile(File source, File target) async {
    try {
      if (await target.exists()) await target.delete();
      await source.rename(target.path);
    } on FileSystemException {
      await source.copy(target.path);
      await _deleteIfExists(source);
    }
  }

  Future<void> _deleteRangeParts(Directory folder) async {
    for (int index = 0; index < 64; index++) {
      await _deleteIfExists(File('${folder.path}/video.part.$index'));
    }
  }

  Future<void> _deleteStaleRangeParts(Directory folder, int keep) async {
    for (int index = keep; index < 64; index++) {
      await _deleteIfExists(File('${folder.path}/video.part.$index'));
    }
  }

  Future<void> _deleteIfExists(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on Object {
      // A file held by the system is cleaned on the next pass.
    }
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
      final int wanted = item.height > 0
          ? item.height
          : _prefs.quality.height;
      final int fallback = _prefs.fallbackQuality.height;
      HlsVariant? variant;
      for (final HlsVariant candidate in variants) {
        if (candidate.height == wanted) {
          variant = candidate;
          break;
        }
      }
      if (variant == null) {
        for (final HlsVariant candidate in variants) {
          if (candidate.height == fallback) {
            variant = candidate;
            break;
          }
        }
      }
      variant ??= pickHlsVariant(variants, wanted);
      if (variant == null) throw _Unsupported();
      base = variant.uri;
      text = await _text(base, stream.headers, token);
      if (variant.height > 0) quality = '${variant.height}p';
    }

    final HlsMedia media = parseHlsMedia(text, base);
    if (!media.isSupported) throw _Unsupported();

    final Directory folder = _store.folderFor(item.id);
    await folder.create(recursive: true);

    // A resumed folder is continued only when it holds the same segment list;
    // a different rendition starts clean instead of mixing two episodes.
    final String signature = hlsPlaylistSignature(
      media.segments,
      media.initSegment,
    );
    final File stamp = File('${folder.path}/segments.sig');
    String? recorded;
    try {
      if (await stamp.exists()) recorded = await stamp.readAsString();
    } on Object {
      recorded = null;
    }
    final DownloadItem current = _find(item.id) ?? item;
    final int count = media.segments.length;
    final bool metadataMatches =
        recorded?.trim() == signature &&
        current.playlistSignature == signature &&
        current.segmentCount == count &&
        current.completedSegments.isNotEmpty;
    if (!metadataMatches) {
      // Old or foreign files may contain truncated segments from an earlier
      // engine; they are discarded only for this file, never the whole queue.
      await _wipeFolder(folder);
      try {
        await stamp.writeAsString(signature, flush: true);
      } on Object {
        // Without the stamp the next start simply begins from the top.
      }
      _mutate(
        item.id,
        (DownloadItem value) => value.copyWith(
          playlistSignature: signature,
          segmentCount: count,
          completedSegments: const <int>[],
          segmentBytes: 0,
          downloadedBytes: 0,
          progress: 0,
          totalBytes: 0,
          payloadComplete: false,
        ),
        persist: true,
      );
      await _saveNow(item.id);
    }
    await _deleteTmpFiles(folder);

    final List<String> keyFiles = <String>[];
    for (int index = 0; index < media.keys.length; index++) {
      if (token.isCancelled) throw _Cancelled();
      final String name = 'key_$index.bin';
      final File keyFile = File('${folder.path}/$name');
      keyFiles.add(name);
      // A key already on disk is reused; the segments point at it by name.
      if (await keyFile.exists() && await keyFile.length() > 0) continue;
      await _file(media.keys[index].uri, keyFile, stream.headers, token);
    }

    String? initFile;
    if (media.initSegment != null) {
      initFile = 'init.mp4';
      final File init = File('${folder.path}/$initFile');
      if (!(await init.exists() && await init.length() > 0)) {
        await _file(media.initSegment!, init, stream.headers, token);
      }
    }

    final DownloadItem persisted = _find(item.id) ?? item;
    final Set<int> doneSet = <int>{
      for (final int index in persisted.completedSegments)
        if (index >= 0 && index < count) index,
    };
    final Map<int, int> sizes = <int, int>{};
    for (int index = 0; index < count; index++) {
      final File file = File('${folder.path}/${hlsSegmentName(index)}');
      if (doneSet.contains(index) &&
          await file.exists() &&
          await file.length() > 0) {
        sizes[index] = await file.length();
      } else {
        doneSet.remove(index);
        await _deleteIfExists(file);
      }
    }
    // Final-named files without a persisted completion record are not trusted.
    for (int index = 0; index < count; index++) {
      if (!doneSet.contains(index)) {
        await _deleteIfExists(File('${folder.path}/${hlsSegmentName(index)}'));
      }
    }
    int bytes = sizes.values.fold<int>(0, (int sum, int value) => sum + value);
    await _saveHlsState(item.id, doneSet, count, bytes, signature);

    final List<String> names = List<String>.filled(count, '');
    for (int index = 0; index < count; index++) {
      if (doneSet.contains(index)) names[index] = hlsSegmentName(index);
    }

    final _TransferAbort abort = _TransferAbort();
    final Stopwatch clock = Stopwatch()..start();
    final _RateLimiter limiter = _RateLimiter(() => _bytesPerSecond(_prefs));
    int next = 0;

    Future<void> worker() async {
      while (true) {
        if (abort.stopped) throw _Aborted();
        final int slot = next++;
        if (slot >= count) return;
        if (token.isCancelled) throw _Cancelled();
        if (names[slot].isNotEmpty) continue;
        final String name = hlsSegmentName(slot);
        final int size = await _file(
          media.segments[slot],
          File('${folder.path}/$name'),
          stream.headers,
          token,
          limiter: limiter,
          abort: abort,
        );
        names[slot] = name;
        doneSet.add(slot);
        sizes[slot] = size;
        bytes += size;
        await _saveHlsState(item.id, doneSet, count, bytes, signature);
        final Duration now = clock.elapsed;
        _progress(
          item: item,
          fraction: count == 0 ? 0 : doneSet.length / count,
          downloaded: bytes,
          total: 0,
          speed: (bytes / math.max(1, now.inMicroseconds) * 1000000).round(),
          quality: quality,
        );
      }
    }

    Object? firstError;
    StackTrace? firstStack;
    final List<Future<void>> workers = <Future<void>>[];
    for (int index = 0; index < math.min(_segmentWorkers, count); index++) {
      workers.add(() async {
        try {
          await worker();
        } on _Aborted {
          // Stopped because a sibling failed.
        } on Object catch (error, stack) {
          if (firstError == null) {
            firstError = error;
            firstStack = stack;
          }
          abort.stopped = true;
        }
      }());
    }
    await Future.wait(workers);
    if (token.isCancelled) throw _Cancelled();
    if (firstError != null) {
      Error.throwWithStackTrace(firstError!, firstStack ?? StackTrace.current);
    }
    if (names.any((String name) => name.isEmpty)) throw _Incomplete();
    if (names.length != count) throw _Incomplete();
    _logSpeed('hls-segments', bytes, clock.elapsed, _segmentWorkers);

    // Verify segment count and size bookkeeping before merging.
    int actualBytes = 0;
    for (int index = 0; index < count; index++) {
      final File file = File('${folder.path}/${names[index]}');
      if (!await file.exists()) throw _Incomplete();
      final int size = await file.length();
      if (size <= 0) throw _Incomplete();
      actualBytes += size;
    }
    if (actualBytes != bytes) throw _Incomplete();
    if (doneSet.length != count) throw _Incomplete();

    final bool merged = await _mergeHls(
      folder: folder,
      media: media,
      names: names,
      keyFiles: keyFiles,
      initFile: initFile,
      item: item,
      quality: quality,
      segmentBytes: bytes,
    );
    if (merged) return;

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
    await _complete(
      item,
      index.path,
      total,
      total,
      quality,
      payloadComplete: true,
    );
  }

  Future<void> _saveHlsState(
    String id,
    Set<int> doneSet,
    int count,
    int bytes,
    String signature,
  ) async {
    final DownloadItem? current = _find(id);
    if (current == null) return;
    final List<int> sorted = doneSet.toList()..sort();
    _mutate(
      id,
      (DownloadItem value) => value.copyWith(
        status: value.status == DownloadStatus.preparing
            ? DownloadStatus.downloading
            : value.status,
        completedSegments: sorted,
        segmentCount: count,
        segmentBytes: bytes,
        playlistSignature: signature,
        progress: count == 0 ? 0 : sorted.length / count,
        downloadedBytes: bytes,
        totalBytes: 0,
        payloadComplete: false,
      ),
    );
    await _saveNow(id);
  }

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
    required int segmentBytes,
  }) async {
    final String extension = initFile == null ? 'ts' : 'mp4';
    final File output = File('${folder.path}/episode.$extension');
    await _deleteIfExists(output);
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
    if (size <= 0) throw _Incomplete();
    int initBytes = 0;
    if (initFile != null) {
      final File init = File('${folder.path}/$initFile');
      if (await init.exists()) initBytes = await init.length();
    }
    if (media.keys.isEmpty && size != segmentBytes + initBytes) {
      throw _Incomplete();
    }
    if (extension == 'mp4' && !await _hasMp4Header(output)) {
      throw _Incomplete();
    }
    await _complete(
      item,
      output.path,
      size,
      size,
      quality,
      payloadComplete: true,
    );

    // The temporary segments, keys and playlist have no further use.
    for (final String name in <String>[
      ...names,
      ...keyFiles,
      ?initFile,
      'index.m3u8',
    ]) {
      await _deleteIfExists(File('${folder.path}/$name'));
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
        validateStatus: (int? status) => status != null && status < 500,
      ),
      cancelToken: token,
    );
    final int status = response.statusCode ?? 0;
    if (_isExpiredStatus(status)) throw _LinkExpired();
    if (status >= 400) throw _Unsupported();
    final String? body = response.data;
    if (body == null || !body.contains('#EXTM3U')) throw _Unsupported();
    return body;
  }

  /// Writes a segment to a temporary name, checks the received length against
  /// Content-Length when the server sent one, then renames it into place.
  Future<int> _file(
    Uri uri,
    File target,
    Map<String, String> headers,
    CancelToken token, {
    _RateLimiter? limiter,
    _TransferAbort? abort,
  }) async {
    Object? lastError;
    final File temp = File('${target.path}.tmp');
    for (int attempt = 0; attempt < _maxAttempts; attempt++) {
      try {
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
        if (_isExpiredStatus(status)) {
          await _closeStream(response.data?.stream);
          throw _LinkExpired();
        }
        if (status >= 400) {
          await _closeStream(response.data?.stream);
          throw _Incomplete();
        }
        final int? expected = int.tryParse(
          response.headers.value(HttpHeaders.contentLengthHeader) ?? '',
        );
        final IOSink sink = temp.openWrite(mode: FileMode.write);
        int written = 0;
        try {
          await for (final List<int> chunk in response.data!.stream) {
            if (token.isCancelled) throw _Cancelled();
            if (abort?.stopped ?? false) throw _Aborted();
            sink.add(chunk);
            written += chunk.length;
            if (limiter != null) await limiter.account(chunk.length);
          }
          await sink.flush();
        } finally {
          await sink.close();
        }
        if (token.isCancelled) throw _Cancelled();
        if (expected != null && written != expected) throw _Incomplete();
        if (written <= 0) throw _Incomplete();
        await _replaceFile(temp, target);
        return written;
      } on _Cancelled {
        await _deleteIfExists(temp);
        rethrow;
      } on _LinkExpired {
        await _deleteIfExists(temp);
        rethrow;
      } on _Aborted {
        await _deleteIfExists(temp);
        rethrow;
      } on Object catch (error) {
        await _deleteIfExists(temp);
        lastError = error;
        if (token.isCancelled) throw _Cancelled();
        if (abort?.stopped ?? false) throw _Aborted();
        await Future<void>.delayed(Duration(milliseconds: 300 * (attempt + 1)));
      }
    }
    throw lastError ?? _Incomplete();
  }

  Future<void> _wipeFolder(Directory folder) async {
    try {
      await for (final FileSystemEntity entity in folder.list()) {
        try {
          await entity.delete(recursive: true);
        } on Object {
          // A file held by the previous attempt is replaced later.
        }
      }
    } on Object {
      // An empty or vanished folder needs no cleanup.
    }
  }

  Future<void> _deleteTmpFiles(Directory folder) async {
    try {
      await for (final FileSystemEntity entity in folder.list()) {
        if (entity is! File) continue;
        if (entity.path.endsWith('.tmp')) {
          await _deleteIfExists(entity);
        }
      }
    } on Object {
      // Nothing to clean.
    }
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

  void _progress({
    required DownloadItem item,
    required double fraction,
    required int downloaded,
    required int total,
    required int speed,
    required String quality,
    List<DownloadRange>? ranges,
  }) {
    final DateTime now = DateTime.now();
    final DateTime? last = _lastProgress[item.id];
    if (last != null && now.difference(last) < _progressInterval) return;
    _lastProgress[item.id] = now;

    final DownloadItem? current = _find(item.id);
    if (current == null ||
        (current.status != DownloadStatus.downloading &&
            current.status != DownloadStatus.preparing)) {
      return;
    }

    _mutate(
      item.id,
      (DownloadItem value) => value.copyWith(
        status: DownloadStatus.downloading,
        progress: fraction.clamp(0, 1),
        downloadedBytes: downloaded,
        totalBytes: total > 0 ? total : value.totalBytes,
        speed: speed,
        resolvedQuality: quality,
        ranges: ranges,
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
    String quality, {
    required bool payloadComplete,
  }) async {
    DownloadItem? current = _find(item.id);
    if (current == null ||
        (current.status != DownloadStatus.downloading &&
            current.status != DownloadStatus.preparing)) {
      // A pause, cancel or network transition landed during the last merge.
      return;
    }

    String localPath = path;
    String? sharedUri;
    if (_prefs.showInGallery) {
      final LibraryFile? published = await _publishToLibrary(current, path);
      if (published != null) {
        sharedUri = published.uri;
        if (published.path.isNotEmpty) localPath = published.path;
      }
    }
    current = _find(item.id);
    if (current == null ||
        (current.status != DownloadStatus.downloading &&
            current.status != DownloadStatus.preparing)) {
      return;
    }

    await _store.put(
      current.copyWith(
        status: DownloadStatus.completed,
        progress: 1,
        speed: 0,
        downloadedBytes: downloaded,
        totalBytes: total,
        localPath: localPath,
        sharedUri: sharedUri,
        resolvedQuality: quality,
        failure: null,
        clearFailure: true,
        payloadComplete: payloadComplete,
      ),
    );
    _syncBackground();
    _lastProgress.remove(item.id);
    DiagnosticsLog.instance.event(
      'download',
      'completed ${item.id} bytes=$total',
    );
    await _notifications.clear(item.id);
    final AppLocalizations l10n = _localize();
    final String route = '/watch/${item.episodeRef.opaque}?offline=1';
    _mobileAllowedOnce.remove(item.id);
    if (_prefs.notifications) {
      unawaited(
        _notifications.completed(
          downloadId: item.id,
          title: item.anime.title,
          body: l10n.downloadCompletedNotification(item.episodeNumber),
          coverUrl: item.anime.coverUrl,
          // Tapping it opens the episode itself, from the local file.
          route: route,
        ),
      );
    }
    _recordCentre(
      id: 'download:${item.id}',
      kind: AppNotificationKind.downloadDone,
      title: item.anime.title,
      body: l10n.downloadCompletedNotification(item.episodeNumber),
      coverUrl: item.anime.coverUrl,
      route: route,
    );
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

  /// One row for the in-app centre, so a finished or failed download is also
  /// readable inside the app and not only in the shade.
  void _recordCentre({
    required String id,
    required AppNotificationKind kind,
    required String title,
    required String body,
    String coverUrl = '',
    String route = '',
  }) {
    unawaited(() async {
      try {
        await addToNotificationInbox(
          await SharedPreferences.getInstance(),
          AppNotification(
            id: id,
            kind: kind,
            title: title,
            body: body,
            coverUrl: coverUrl,
            route: route,
            createdAt: DateTime.now(),
          ),
        );
      } on Object {
        // The centre is an extra; the download page is authoritative.
      }
    }());
  }

  void _notifyFailed(String body, {DownloadItem? item}) {
    final AppLocalizations l10n = _localize();
    if (item == null && !_prefs.notifications) return;
    if (item != null) {
      _recordCentre(
        id: 'download:${item.id}',
        kind: AppNotificationKind.downloadFailed,
        title: item.anime.title,
        body: body,
        coverUrl: item.anime.coverUrl,
        route: '/downloads',
      );
    }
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
        downloadId: item?.id ?? '',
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

/// A simple token-bucket style limiter: it waits whenever the transfer runs
/// ahead of the configured bytes per second.
class _RateLimiter {
  _RateLimiter(this._bytesPerSecond);

  /// Read live on every chunk so a changed speed limit applies to running
  /// tasks at once; `0` means unlimited.
  final int Function() _bytesPerSecond;
  final Stopwatch _clock = Stopwatch();
  int _bytes = 0;

  Future<void> account(int chunk) async {
    final int bytesPerSecond = _bytesPerSecond();
    if (bytesPerSecond <= 0) {
      if (_clock.isRunning) {
        _clock.stop();
        _clock.reset();
      }
      _bytes = 0;
      return;
    }
    if (!_clock.isRunning) _clock.start();
    _bytes += chunk;
    final int expected = (_bytes / bytesPerSecond * 1000000).round();
    final int ahead = expected - _clock.elapsedMicroseconds;
    if (ahead > 5000) {
      await Future<void>.delayed(Duration(microseconds: ahead));
    }
  }
}
