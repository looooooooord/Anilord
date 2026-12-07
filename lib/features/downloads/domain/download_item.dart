import 'package:flutter/foundation.dart';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';

/// Where an episode download stands.
///
/// The four waiting states are not failures: each one names the condition that
/// will lift by itself, so the scheduler can resume the same transfer with the
/// bytes it already has.
enum DownloadStatus {
  queued,
  preparing,
  downloading,
  paused,
  waitingForNetwork,
  waitingForWifi,
  waitingForCharging,
  waitingForBattery,
  waitingForStorage,
  completed,
  failed,
  cancelled,
}

extension DownloadStatusX on DownloadStatus {
  /// Work the viewer asked for and did not cancel, including everything that
  /// waits for a condition to lift.
  bool get isActive =>
      this == DownloadStatus.queued ||
      this == DownloadStatus.preparing ||
      this == DownloadStatus.downloading ||
      this == DownloadStatus.waitingForNetwork ||
      this == DownloadStatus.waitingForWifi ||
      this == DownloadStatus.waitingForCharging ||
      this == DownloadStatus.waitingForBattery ||
      this == DownloadStatus.waitingForStorage;

  bool get isWaiting =>
      this == DownloadStatus.waitingForNetwork ||
      this == DownloadStatus.waitingForWifi ||
      this == DownloadStatus.waitingForCharging ||
      this == DownloadStatus.waitingForBattery ||
      this == DownloadStatus.waitingForStorage;

  bool get isFinished =>
      this == DownloadStatus.completed ||
      this == DownloadStatus.failed ||
      this == DownloadStatus.cancelled;

  /// Whether the transfer is alive right now.
  bool get isRunning =>
      this == DownloadStatus.preparing || this == DownloadStatus.downloading;
}

/// Everything about one download that survives the process.
///
/// The files themselves live in a neutral folder named after [id]; the queue
/// position, the verified resume information and the account that asked for
/// the episode are all persisted beside them.
@immutable
class DownloadItem {
  const DownloadItem({
    required this.id,
    required this.anime,
    required this.episodeRef,
    required this.episodeNumber,
    required this.episodeTitle,
    required this.quality,
    required this.status,
    this.height = 0,
    this.fileName,
    this.progress = 0,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.speed = 0,
    this.localPath,
    this.sharedUri,
    this.createdAt,
    this.failure,
    this.enqueuedAt,
    this.batchStartedAt,
    this.orderIndex = 0,
    this.priority = 0,
    this.accountScope = '',
    this.segmentsDone = 0,
    this.segmentCount = 0,
    this.resume,
  });

  /// A stable, neutral handle for the files of this episode.
  final String id;
  final AnimeSummary anime;
  final EpisodeRef episodeRef;
  final int episodeNumber;
  final String? episodeTitle;

  /// The resolution actually downloaded, e.g. `720p`.
  final String quality;
  final DownloadStatus status;

  /// The height chosen for this episode, `0` to follow the default quality.
  final int height;

  /// The name the user gave the file, empty for the generated one.
  final String? fileName;

  /// `0..1` for the interface.
  final double progress;
  final int downloadedBytes;
  final int totalBytes;

  /// Bytes per second while downloading.
  final int speed;

  /// The single playable file once completed; it lives in the shared video
  /// library when the gallery option is on and inside app storage otherwise.
  final String? localPath;

  /// The `content://` address of the shared copy, removed with the download.
  final String? sharedUri;
  final DateTime? createdAt;

  /// A neutral failure label, never a technical message.
  final String? failure;

  /// When the viewer asked for it, and when its batch arrived. Ordering never
  /// depends on the order the storage returned the rows in.
  final DateTime? enqueuedAt;
  final DateTime? batchStartedAt;

  /// The place inside the batch (0 for the first episode of a range).
  final int orderIndex;

  /// Above zero puts the item in front without touching the rest.
  final int priority;

  /// The signed-in account this task belongs to; empty only for rows written
  /// before the field existed, which the store adopts on first read.
  final String accountScope;

  /// HLS segment progress, for the waiting badges.
  final int segmentsDone;
  final int segmentCount;

  /// The verified resume information (ETag, last-modified, completed chunks,
  /// finished segments, playlist identity). Internal values only.
  final Map<String, Object?>? resume;

  bool get isCompleted => status == DownloadStatus.completed;

  DownloadItem copyWith({
    String? quality,
    DownloadStatus? status,
    int? height,
    String? fileName,
    double? progress,
    int? downloadedBytes,
    int? totalBytes,
    int? speed,
    String? localPath,
    String? sharedUri,
    DateTime? createdAt,
    String? failure,
    bool clearFailure = false,
    DateTime? enqueuedAt,
    DateTime? batchStartedAt,
    int? orderIndex,
    int? priority,
    String? accountScope,
    int? segmentsDone,
    int? segmentCount,
    Map<String, Object?>? resume,
    bool clearResume = false,
    bool clearFilePath = false,
  }) {
    return DownloadItem(
      id: id,
      anime: anime,
      episodeRef: episodeRef,
      episodeNumber: episodeNumber,
      episodeTitle: episodeTitle,
      quality: quality ?? this.quality,
      status: status ?? this.status,
      height: height ?? this.height,
      fileName: fileName ?? this.fileName,
      progress: progress ?? this.progress,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      speed: speed ?? this.speed,
      localPath: clearFilePath ? null : (localPath ?? this.localPath),
      sharedUri: sharedUri ?? this.sharedUri,
      createdAt: createdAt ?? this.createdAt,
      failure: clearFailure ? null : (failure ?? this.failure),
      enqueuedAt: enqueuedAt ?? this.enqueuedAt,
      batchStartedAt: batchStartedAt ?? this.batchStartedAt,
      orderIndex: orderIndex ?? this.orderIndex,
      priority: priority ?? this.priority,
      accountScope: accountScope ?? this.accountScope,
      segmentsDone: segmentsDone ?? this.segmentsDone,
      segmentCount: segmentCount ?? this.segmentCount,
      resume: clearResume ? null : (resume ?? this.resume),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'anime': anime.toJson(),
    'episodeRef': episodeRef.toJson(),
    'episodeNumber': episodeNumber,
    'episodeTitle': episodeTitle,
    'quality': quality,
    'status': status.name,
    'height': height,
    'fileName': fileName,
    'progress': progress,
    'downloadedBytes': downloadedBytes,
    'totalBytes': totalBytes,
    'localPath': localPath,
    'sharedUri': sharedUri,
    'createdAt': createdAt?.toIso8601String(),
    'failure': failure,
    'enqueuedAt': enqueuedAt?.toIso8601String(),
    'batchStartedAt': batchStartedAt?.toIso8601String(),
    'orderIndex': orderIndex,
    'priority': priority,
    'accountScope': accountScope,
    'segmentsDone': segmentsDone,
    'segmentCount': segmentCount,
    'resume': resume,
  };

  static DownloadItem fromJson(Map<String, Object?> json) {
    final Object? rawEpisode = json['episodeRef'];
    final EpisodeRef episodeRef = rawEpisode is Map
        ? EpisodeRef.fromJson(rawEpisode.cast<String, Object?>())
        : const EpisodeRef(sourceId: '', animeKey: '', key: '');
    final Object? rawAnime = json['anime'];
    final Object? rawResume = json['resume'];
    return DownloadItem(
      id: json['id'] as String? ?? downloadIdFor(episodeRef),
      anime: rawAnime is Map
          ? AnimeSummary.fromJson(rawAnime.cast<String, Object?>())
          : AnimeSummary(
              ref: episodeRef.anime,
              title: '',
              coverUrl: '',
              bannerUrl: null,
            ),
      episodeRef: episodeRef,
      episodeNumber: (json['episodeNumber'] as num?)?.toInt() ?? 0,
      episodeTitle: json['episodeTitle'] as String?,
      quality: json['quality'] as String? ?? '',
      height: (json['height'] as num?)?.toInt() ?? 0,
      fileName: json['fileName'] as String?,
      status: DownloadStatus.values.firstWhere(
        (DownloadStatus value) => value.name == json['status'],
        orElse: () => DownloadStatus.paused,
      ),
      progress: (json['progress'] as num?)?.toDouble() ?? 0,
      downloadedBytes: (json['downloadedBytes'] as num?)?.toInt() ?? 0,
      totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
      localPath: json['localPath'] as String?,
      sharedUri: json['sharedUri'] as String?,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      failure: json['failure'] as String?,
      enqueuedAt: DateTime.tryParse(json['enqueuedAt'] as String? ?? ''),
      batchStartedAt: DateTime.tryParse(json['batchStartedAt'] as String? ?? ''),
      orderIndex: (json['orderIndex'] as num?)?.toInt() ?? 0,
      priority: (json['priority'] as num?)?.toInt() ?? 0,
      accountScope: json['accountScope'] as String? ?? '',
      segmentsDone: (json['segmentsDone'] as num?)?.toInt() ?? 0,
      segmentCount: (json['segmentCount'] as num?)?.toInt() ?? 0,
      resume: rawResume is Map
          ? <String, Object?>{
              for (final MapEntry<Object?, Object?> entry
                  in rawResume.entries)
                entry.key.toString(): entry.value,
            }
          : null,
    );
  }
}

/// A neutral, stable folder name for an episode. Nothing about the network
/// origin survives into the file system.
String downloadIdFor(EpisodeRef ref) {
  int hash = 0x811c9dc5;
  for (final int unit in ref.opaque.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return 'ep_${hash.toRadixString(16).padLeft(8, '0')}';
}

/// Builds the persisted entry before the first byte is requested.
DownloadItem newDownloadItem({
  required AnimeSummary anime,
  required Episode episode,
  required String quality,
  int height = 0,
  String? fileName,
  String accountScope = '',
  DateTime? batchStartedAt,
  int orderIndex = 0,
}) {
  final DateTime now = DateTime.now();
  return DownloadItem(
    id: downloadIdFor(episode.ref),
    anime: anime,
    episodeRef: episode.ref,
    episodeNumber: episode.number,
    episodeTitle: episode.title,
    quality: quality,
    status: DownloadStatus.queued,
    height: height,
    fileName: fileName,
    createdAt: now,
    enqueuedAt: now,
    batchStartedAt: batchStartedAt,
    orderIndex: orderIndex,
    accountScope: accountScope,
  );
}

/// The key an item is stored under.
String downloadKey(DownloadItem item) => item.id;

/// A neutral reference used by the interface for grouping.
AnimeRef downloadAnime(DownloadItem item) => item.episodeRef.anime;
