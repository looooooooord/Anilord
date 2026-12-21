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

/// Downloads MP4 files and HLS episodes through the same verified streams the
/// player uses: it walks the resolved servers, honours the quality preference,
/// enforces the speed cap, resumes partial files, splits MP4 transfers over
/// several connections when the host allows ranges, and merges HLS segments
/// into one playable file that is published to the device library.
class HttpDownloadService implements DownloadService {
  HttpDownloadService({
    required DownloadStore store,
    required AnimeRepository Function() repository,
    required DownloadPreferences Function() preferences,
    required AppLocalizations Function() localize,
    DownloadNotifications notifications = const DownloadNotifications(),
    MediaLibrary mediaLibrary = const MediaLibrary(),
  }) : _store = store, // ignore: prefer_initializing_formals
       _repository = repository, // ignore: prefer_initializing_formals
       _readPreferences = preferences,
       _localize = localize, // ignore: prefer_initializing_formals
       _notifications = notifications, // ignore: prefer_initializing_formals
       _mediaLibrary = mediaLibrary; // ignore: prefer_initializing_formals

  final DownloadStore _store;

  /// Read on every resolve, so a refreshed source list is picked up without
  /// recreating the downloader and killing its running transfers.
  final AnimeRepository Function() _repository;
  final DownloadPreferences Function() _readPreferences;
  final AppLocalizations Function() _localize;
  final DownloadNotifications _notifications;
  final MediaLibrary _mediaLibrary;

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

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(minutes: 5),
      followRedirects: true,
      maxRedirects: 5,
    ),
  );

  final Map<String, CancelToken> _tokens = <String, CancelToken>{};
  final Set<String> _networkPaused = <String>{};
  StreamSubscription<List<ConnectivityResult>>? _connectivity;
  DateTime _lastPersist = DateTime.fromMillisecondsSinceEpoch(0);
  final Map<String, DateTime> _lastProgress = <String, DateTime>{};
  final Map<String, DateTime> _lastNotify = <String, DateTime>{};
  bool _wifi = true;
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
      _wifi = _isWifiConnection(await Connectivity().checkConnectivity());
    } on Object {
      _wifi = true;
    }
    _connectivity = Connectivity().onConnectivityChanged.listen((
      List<ConnectivityResult> results,
    ) {
      final bool wifi = _isWifiConnection(results);
      if (wifi == _wifi) return;
      _wifi = wifi;
      _onNetworkChanged();
    });
  }

  static bool _isWifiConnection(List<ConnectivityResult> results) =>
      results.contains(ConnectivityResult.wifi) ||
      results.contains(ConnectivityResult.ethernet);

  @override
  Future<void> restore() async {
    final List<DownloadItem> resumed = <DownloadItem>[];
    final bool autoResume = _prefs.autoResume;
    for (final DownloadItem item in _store.items) {
      final bool interrupted =
          item.status == DownloadStatus.downloading ||
          item.status == DownloadStatus.preparing;
      if (interrupted) {
        resumed.add(
          item.copyWith(
            status: autoResume ? DownloadStatus.queued : DownloadStatus.paused,
            speed: 0,
          ),
        );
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
              failureReason: DownloadFailureReason.removed,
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

  void _onNetworkChanged() {
    if (_disposed) return;
    if (!_wifi) {
      if (!_prefs.wifiOnly) {
        _pump();
        return;
      }
      for (final DownloadItem item in items) {
        if (item.status == DownloadStatus.downloading ||
            item.status == DownloadStatus.preparing ||
            item.status == DownloadStatus.queued) {
          _networkPaused.add(item.id);
          _cancelToken(item.id);
          _mutate(
            item.id,
            (DownloadItem value) =>
                value.copyWith(status: DownloadStatus.waitingForWifi, speed: 0),
          );
        }
      }
      _notifyFailed(_localize().downloadPausedOffWifi);
      return;
    }
    // Back on Wi-Fi: resume only what the network itself paused.
    final Set<String> ids = <String>{..._networkPaused};
    _networkPaused.clear();
    for (final String id in ids) {
      final DownloadItem? item = _find(id);
      if (item == null) continue;
      if (item.status == DownloadStatus.waitingForWifi ||
          item.status == DownloadStatus.paused) {
        unawaited(resume(id));
      }
    }
    for (final DownloadItem item in items) {
      if (item.status == DownloadStatus.waitingForWifi) {
        unawaited(resume(item.id));
      }
    }
    _pump();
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

    final DownloadQuality chosen = quality ?? _prefs.quality;
    final String? name = (fileName ?? '').trim().isEmpty
        ? null
        : fileName!.trim();
    final DownloadItem item = existing != null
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
    final DownloadItem queued = item.copyWith(
      status: DownloadStatus.queued,
      speed: 0,
      failure: null,
      clearFailure: true,
    );
    await _store.put(queued);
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
  Future<void> cancel(String id) async {
    DiagnosticsLog.instance.event('download', 'cancel $id');
    _cancelToken(id);
    _networkPaused.remove(id);
    await _removeShared(id);
    await _store.deleteFiles(id);
    await _store.remove(id);
    await _notifications.clear(id);
  }

  @override
  Future<void> delete(String id) async {
    DiagnosticsLog.instance.event('download', 'delete $id');
    _cancelToken(id);
    _networkPaused.remove(id);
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
    if (!_disposed) _pump();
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
    );
    return true;
  }

  void _mutate(String id, DownloadItem Function(DownloadItem) change) {
    final List<DownloadItem> next = <DownloadItem>[
      for (final DownloadItem item in items)
        if (item.id == id) change(item) else item,
    ];
    _store.commit(next);
    _persistIfDue(id);
  }

  void _persistIfDue(String id, {bool force = false}) {
    final DateTime now = DateTime.now();
    if (!force && now.difference(_lastPersist) < _persistInterval) return;
    _lastPersist = now;
    final DownloadItem? item = _find(id);
    if (item != null) unawaited(_store.put(item));
  }

  Future<void> _pump() async {
    if (_disposed || _pumping) return;
    _pumping = true;
    try {
      while (!_disposed) {
        final DownloadPreferences prefs = _prefs;
        if (prefs.wifiOnly && !_wifi) {
          for (final DownloadItem item in items) {
            if (item.status == DownloadStatus.queued) {
              _mutate(
                item.id,
                (DownloadItem value) =>
                    value.copyWith(status: DownloadStatus.waitingForWifi),
              );
            }
          }
          return;
        }
        // Strictly in queue order — the oldest request first, so episode 1
        // starts before episode 2 — and never past the concurrency limit.
        final List<String> startable = nextStartableIds(
          items,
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
      );
      var attempt = 0;
      while (true) {
        try {
          await _resolve(item, token);
          break;
        } on _Cancelled {
          rethrow;
        } on _Unsupported {
          rethrow;
        } on Object {
          attempt++;
          if (token.isCancelled) throw _Cancelled();
          if (attempt >= _maxAttempts) rethrow;
          await Future<void>.delayed(retryDelay(attempt));
          if (token.isCancelled) throw _Cancelled();
        }
      }
    } on _Cancelled {
      // The pause or cancel path already stored the new state.
    } on _Unsupported {
      _transition(
        id,
        DownloadStatus.failed,
        speed: 0,
        failure: _localize().downloadUnavailable,
        reason: DownloadFailureReason.noLinks,
      );
      _notifyFailed(_localize().downloadFailed, item: item);
    } on Object catch (error, stack) {
      DiagnosticsLog.instance.error('download', error, stack);
      if (_find(id)?.status == DownloadStatus.downloading ||
          _find(id)?.status == DownloadStatus.preparing) {
        _transition(
          id,
          DownloadStatus.failed,
          speed: 0,
          failure: _localize().downloadFailed,
          reason: DownloadFailureReason.serverError,
        );
        _notifyFailed(_localize().downloadFailed, item: item);
      }
    } finally {
      _tokens.remove(id);
      if (!_disposed) unawaited(_pump());
    }
  }

  /// Walks the verified servers in order and downloads the first stream that
  /// works.
  Future<void> _resolve(DownloadItem item, CancelToken token) async {
    final List<ResolvedServer> servers = await _resolved(item.episodeRef);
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
        return;
      } on _Cancelled {
        rethrow;
      } on Object catch (error) {
        if (token.isCancelled) throw _Cancelled();
        _log('stream', error);
        // This stream cannot be fetched; try the next one.
      }
    }
    throw _Unsupported();
  }

  /// The verified streams of an episode, with the raw mirrors as a fallback so
  /// a strict probe never blocks a download that would otherwise work.
  Future<List<ResolvedServer>> _resolved(EpisodeRef ref) async {
    try {
      final List<ResolvedServer> resolved = await _repository().resolvedServers(
        ref,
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
    final File part = File('${folder.path}/video.part');
    final File target = File('${folder.path}/video.mp4');

    int existing = await part.exists() ? await part.length() : 0;
    final bool canSplit =
        stream.supportsRanges && stream.length >= _parallelThreshold;

    // A ranged transfer keeps a full-length file with holes in it, so its size
    // says nothing about how much arrived: after a pause the file could only
    // be appended past the end, and the episode finished broken. Such a part
    // is thrown away and fetched again, while a single-connection transfer
    // resumes from the byte it stopped at.
    if (canSplit && existing > 0 && existing != stream.length) {
      try {
        await part.delete();
      } on Object {
        // A file held by the previous attempt is replaced by the split write.
      }
      existing = 0;
    }

    final bool split = canSplit && existing == 0;

    if (existing > 0 && stream.length > 0 && existing == stream.length) {
      // Everything arrived before the pause; only the rename is left.
    } else if (split) {
      await _downloadSplit(stream, part, item, token);
    } else {
      await _downloadSingle(stream, part, item, token, existing);
    }

    if (token.isCancelled) throw _Cancelled();
    try {
      if (await target.exists()) await target.delete();
      await part.rename(target.path);
    } on FileSystemException {
      await target.writeAsBytes(await part.readAsBytes(), flush: true);
      if (await part.exists()) await part.delete();
    }

    final int size = await target.length();
    await _complete(item, target.path, size, size, stream.quality);
  }

  /// A fresh transfer over several connections, each owning one byte range.
  Future<void> _downloadSplit(
    ResolvedStream stream,
    File part,
    DownloadItem item,
    CancelToken token,
  ) async {
    final int total = stream.length;
    final int workers = math.max(
      1,
      math.min(_mp4Workers, total ~/ (2 * 1024 * 1024)),
    );
    final int chunk = (total / workers).ceil();

    final RandomAccessFile handle = await part.open(mode: FileMode.write);
    await handle.truncate(total);
    await handle.close();

    int downloaded = 0;
    final Stopwatch clock = Stopwatch()..start();
    Duration lastReport = Duration.zero;
    int windowBytes = 0;
    final _RateLimiter limiter = _RateLimiter(_bytesPerSecond(_prefs));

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
      final List<Future<void>> workers_ = <Future<void>>[];
      for (int index = 0; index < workers; index++) {
        final int start = index * chunk;
        final int end = math.min(total, start + chunk) - 1;
        if (start > end) break;
        workers_.add(
          _downloadRange(
            stream: stream,
            part: part,
            start: start,
            end: end,
            token: token,
            limiter: limiter,
            onBytes: (int bytes) {
              downloaded += bytes;
              windowBytes += bytes;
            },
          ),
        );
      }
      await Future.wait(workers_, eagerError: true);
    } finally {
      reporter.cancel();
    }

    final int size = await part.length();
    if (size < total) throw _Unsupported();
    _logSpeed('mp4-split', total, clock.elapsed, workers);
  }

  Future<void> _downloadRange({
    required ResolvedStream stream,
    required File part,
    required int start,
    required int end,
    required CancelToken token,
    required _RateLimiter limiter,
    required void Function(int bytes) onBytes,
  }) async {
    final Response<ResponseBody> response = await _dio.get<ResponseBody>(
      stream.url,
      options: Options(
        responseType: ResponseType.stream,
        headers: <String, String>{
          ...stream.headers,
          HttpHeaders.rangeHeader: 'bytes=$start-$end',
        },
        validateStatus: (int? status) =>
            status != null && (status == 200 || status == 206),
      ),
      cancelToken: token,
    );
    final int status = response.statusCode ?? 0;
    // A server that ignores the range would write the whole file at every
    // offset, so the split is abandoned and the single path takes over.
    if (status != 206 && start != 0) throw _Unsupported();

    final RandomAccessFile handle = await part.open(mode: FileMode.write);
    try {
      await handle.setPosition(start);
      await for (final List<int> chunk in response.data!.stream) {
        if (token.isCancelled) throw _Cancelled();
        await handle.writeFrom(chunk);
        onBytes(chunk.length);
        await limiter.account(chunk.length);
      }
    } finally {
      await handle.close();
    }
  }

  /// One connection, resuming where the previous attempt stopped.
  Future<void> _downloadSingle(
    ResolvedStream stream,
    File part,
    DownloadItem item,
    CancelToken token,
    int existing,
  ) async {
    final Map<String, String> headers = <String, String>{
      ...stream.headers,
      if (existing > 0) HttpHeaders.rangeHeader: 'bytes=$existing-',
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
    if (status >= 400) throw _Unsupported();

    final bool append = existing > 0 && status == 206;
    if (!append) existing = 0;

    final int length =
        int.tryParse(
          response.headers.value(HttpHeaders.contentLengthHeader) ?? '',
        ) ??
        0;
    final int total = existing + length;

    final _RateLimiter limiter = _RateLimiter(_bytesPerSecond(_prefs));
    final Stopwatch clock = Stopwatch()..start();
    int downloaded = existing;
    int windowBytes = 0;
    Duration windowStart = Duration.zero;

    final IOSink sink = part.openWrite(
      mode: append ? FileMode.append : FileMode.write,
    );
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
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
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
    if (recorded == null || recorded.trim() != signature) {
      await for (final FileSystemEntity entity in folder.list()) {
        try {
          await entity.delete(recursive: true);
        } on Object {
          // A file held by the previous attempt is replaced later.
        }
      }
      try {
        await stamp.writeAsString(signature, flush: true);
      } on Object {
        // Without the stamp the next start simply begins from the top.
      }
    }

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

    final int count = media.segments.length;
    final List<String> names = List<String>.filled(count, '');
    int completed = 0;
    int bytes = 0;
    final Stopwatch clock = Stopwatch()..start();
    Duration lastReport = Duration.zero;
    final _RateLimiter limiter = _RateLimiter(_bytesPerSecond(_prefs));
    int next = 0;

    // Segments that survived the interruption are kept: the run resumes at the
    // first missing one instead of fetching the episode from zero again.
    for (int index = 0; index < count; index++) {
      final File part = File('${folder.path}/${hlsSegmentName(index)}');
      try {
        if (!await part.exists()) continue;
        final int size = await part.length();
        if (size <= 0) continue;
        names[index] = hlsSegmentName(index);
        completed++;
        bytes += size;
      } on Object {
        continue;
      }
    }

    Future<void> worker() async {
      while (true) {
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
        );
        names[slot] = name;
        bytes += size;
        completed++;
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
      for (int index = 0; index < math.min(_segmentWorkers, count); index++)
        worker(),
    ];
    await Future.wait(workers);

    if (token.isCancelled) throw _Cancelled();
    if (names.any((String name) => name.isEmpty)) throw _Unsupported();
    _logSpeed('hls-segments', bytes, clock.elapsed, _segmentWorkers);

    final bool merged = await _mergeHls(
      folder: folder,
      media: media,
      names: names,
      keyFiles: keyFiles,
      initFile: initFile,
      item: item,
      quality: quality,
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
    await _complete(item, index.path, total, total, quality);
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
    CancelToken token, {
    _RateLimiter? limiter,
  }) async {
    Object? lastError;
    for (int attempt = 0; attempt < _maxAttempts; attempt++) {
      try {
        final Response<ResponseBody> response = await _dio.get<ResponseBody>(
          uri.toString(),
          options: Options(
            responseType: ResponseType.stream,
            headers: headers,
            validateStatus: (int? status) => status != null && status < 400,
          ),
          cancelToken: token,
        );
        final IOSink sink = target.openWrite();
        int written = 0;
        try {
          await for (final List<int> chunk in response.data!.stream) {
            if (token.isCancelled) throw _Cancelled();
            sink.add(chunk);
            written += chunk.length;
            if (limiter != null) await limiter.account(chunk.length);
          }
        } finally {
          await sink.close();
        }
        return written;
      } on _Cancelled {
        rethrow;
      } on Object catch (error) {
        lastError = error;
        if (token.isCancelled) throw _Cancelled();
        await Future<void>.delayed(Duration(milliseconds: 300 * (attempt + 1)));
      }
    }
    throw lastError ?? _Unsupported();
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

    String localPath = path;
    String? sharedUri;
    if (_prefs.showInGallery) {
      final LibraryFile? published = await _publishToLibrary(current, path);
      if (published != null) {
        sharedUri = published.uri;
        if (published.path.isNotEmpty) localPath = published.path;
      }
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
        quality: quality,
        failure: null,
        clearFailure: true,
      ),
    );
    _lastProgress.remove(item.id);
    DiagnosticsLog.instance.event(
      'download',
      'completed ${item.id} bytes=$total',
    );
    await _notifications.clear(item.id);
    final AppLocalizations l10n = _localize();
    final String route = '/watch/${item.episodeRef.opaque}?offline=1';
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
  _RateLimiter(this.bytesPerSecond);

  final int bytesPerSecond;
  final Stopwatch _clock = Stopwatch();
  int _bytes = 0;

  Future<void> account(int chunk) async {
    if (bytesPerSecond <= 0) return;
    if (!_clock.isRunning) _clock.start();
    _bytes += chunk;
    final int expected = (_bytes / bytesPerSecond * 1000000).round();
    final int ahead = expected - _clock.elapsedMicroseconds;
    if (ahead > 5000) {
      await Future<void>.delayed(Duration(microseconds: ahead));
    }
  }
}
