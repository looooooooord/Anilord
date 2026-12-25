import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:flutter/foundation.dart';

/// Where an episode download stands.
enum DownloadStatus {
  queued,
  preparing,
  downloading,
  paused,
  waitingForWifi,
  completed,
  failed,
  cancelled,
}

/// Why a download stopped. The interface turns this into a short sentence in
/// the app language, so no technical message is ever shown.
enum DownloadFailureReason {
  noSpace,
  linkExpired,
  serverError,
  blocked,
  noLinks,
  fileWrite,
  removed,
  corrupt,
  offline,
  unknown;

  /// A precise, calm sentence in the app language.
  String message({required bool arabic}) {
    switch (this) {
      case DownloadFailureReason.noSpace:
        return arabic
            ? 'لا توجد مساحة كافية في الجهاز'
            : 'Not enough free space';
      case DownloadFailureReason.linkExpired:
        return arabic
            ? 'انتهت صلاحية الرابط، أعد المحاولة'
            : 'The link expired, try again';
      case DownloadFailureReason.serverError:
        return arabic ? 'خطأ من السيرفر' : 'The server returned an error';
      case DownloadFailureReason.blocked:
        return arabic
            ? 'السيرفر رفض الطلب'
            : 'The server refused the request';
      case DownloadFailureReason.noLinks:
        return arabic
            ? 'لا توجد روابط متاحة لهذه الحلقة'
            : 'No links are available for this episode';
      case DownloadFailureReason.fileWrite:
        return arabic
            ? 'تعذر حفظ الملف في الجهاز'
            : 'The file could not be saved';
      case DownloadFailureReason.removed:
        return arabic
            ? 'الملف حُذف من الجهاز'
            : 'The file was removed from the device';
      case DownloadFailureReason.corrupt:
        return arabic ? 'الملف تالف' : 'The file is damaged';
      case DownloadFailureReason.offline:
        return arabic
            ? 'لا يوجد اتصال بالإنترنت'
            : 'There is no internet connection';
      case DownloadFailureReason.unknown:
        return arabic ? 'تعذر إكمال التنزيل' : 'The download did not finish';
    }
  }

  static DownloadFailureReason? fromName(String? name) {
    if (name == null || name.isEmpty) return null;
    for (final DownloadFailureReason reason in values) {
      if (reason.name == name) return reason;
    }
    return null;
  }
}

/// One byte range of a split MP4 transfer. Each range owns a separate temporary
/// file, so [done] is the number of bytes already written to that file and can
/// be resumed at the exact byte.
@immutable
class DownloadRange {
  const DownloadRange({
    required this.start,
    required this.end,
    this.done = 0,
  });

  /// First byte of the range, inclusive.
  final int start;

  /// Last byte of the range, inclusive.
  final int end;

  /// Bytes already stored for this range.
  final int done;

  int get length => end - start + 1;

  bool get isComplete => done >= length;

  DownloadRange copyWith({int? done}) =>
      DownloadRange(start: start, end: end, done: done ?? this.done);

  Map<String, Object?> toJson() => <String, Object?>{
    'start': start,
    'end': end,
    'done': done,
  };

  static DownloadRange? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final int? start = (raw['start'] as num?)?.toInt();
    final int? end = (raw['end'] as num?)?.toInt();
    if (start == null || end == null || end < start) return null;
    final int done = ((raw['done'] as num?)?.toInt() ?? 0).clamp(
      0,
      end - start + 1,
    );
    return DownloadRange(start: start, end: end, done: done);
  }
}

extension DownloadStatusX on DownloadStatus {
  bool get isActive =>
      this == DownloadStatus.queued ||
      this == DownloadStatus.preparing ||
      this == DownloadStatus.downloading ||
      this == DownloadStatus.waitingForWifi;

  bool get isFinished =>
      this == DownloadStatus.completed ||
      this == DownloadStatus.failed ||
      this == DownloadStatus.cancelled;
}

/// One downloaded (or downloading) episode, persisted across restarts.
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
    this.failureReason,
    this.ranges = const <DownloadRange>[],
    this.serverTag,
    this.completedSegments = const <int>[],
    this.segmentCount,
    this.segmentBytes,
    this.playlistSignature,
    this.payloadComplete = false,
    this.resolvedQuality,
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

  /// The typed cause behind [failure], so the interface and the notification
  /// say exactly what went wrong.
  final DownloadFailureReason? failureReason;

  /// Per-range progress of a split transfer. Empty when not split.
  final List<DownloadRange> ranges;

  /// A stable, opaque hash of the server that supplied the current transfer.
  /// It never leaves the device and lets a fresh resolve prefer that server.
  final String? serverTag;

  /// Completed HLS segment indices, persisted so a resume keeps only verified
  /// segments.
  final List<int> completedSegments;

  /// Number of segments in the playlist of the current HLS transfer.
  final int? segmentCount;

  /// Sum of the verified segment sizes written so far.
  final int? segmentBytes;

  /// Signature of the media playlist the segment files belong to.
  final String? playlistSignature;

  /// True only after a transfer ended cleanly and its bytes were verified.
  /// File length alone is never used as proof of completion.
  final bool payloadComplete;

  /// The resolution the engine actually downloaded, e.g. `720p`; `quality`
  /// keeps the quality the user asked for so a fallback stays visible.
  final String? resolvedQuality;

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
    bool clearLocalPath = false,
    String? sharedUri,
    bool clearSharedUri = false,
    DateTime? createdAt,
    String? failure,
    DownloadFailureReason? failureReason,
    bool clearFailure = false,
    List<DownloadRange>? ranges,
    bool clearRanges = false,
    String? serverTag,
    bool clearServerTag = false,
    List<int>? completedSegments,
    bool clearSegments = false,
    int? segmentCount,
    bool clearSegmentCount = false,
    int? segmentBytes,
    bool clearSegmentBytes = false,
    String? playlistSignature,
    bool clearPlaylistSignature = false,
    bool? payloadComplete,
    String? resolvedQuality,
    bool clearResolvedQuality = false,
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
      localPath: clearLocalPath ? null : (localPath ?? this.localPath),
      sharedUri: clearSharedUri ? null : (sharedUri ?? this.sharedUri),
      createdAt: createdAt ?? this.createdAt,
      failure: clearFailure ? null : (failure ?? this.failure),
      failureReason: clearFailure
          ? null
          : (failureReason ?? this.failureReason),
      ranges: clearRanges ? const <DownloadRange>[] : (ranges ?? this.ranges),
      serverTag: clearServerTag ? null : (serverTag ?? this.serverTag),
      completedSegments: clearSegments
          ? const <int>[]
          : (completedSegments ?? this.completedSegments),
      segmentCount: clearSegmentCount
          ? null
          : (segmentCount ?? this.segmentCount),
      segmentBytes: clearSegmentBytes
          ? null
          : (segmentBytes ?? this.segmentBytes),
      playlistSignature: clearPlaylistSignature
          ? null
          : (playlistSignature ?? this.playlistSignature),
      payloadComplete: payloadComplete ?? this.payloadComplete,
      resolvedQuality: clearResolvedQuality
          ? null
          : (resolvedQuality ?? this.resolvedQuality),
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
    'failureReason': failureReason?.name,
    'ranges': <Map<String, Object?>>[
      for (final DownloadRange range in ranges) range.toJson(),
    ],
    'serverTag': serverTag,
    'completedSegments': completedSegments,
    'segmentCount': segmentCount,
    'segmentBytes': segmentBytes,
    'playlistSignature': playlistSignature,
    'payloadComplete': payloadComplete,
    'resolvedQuality': resolvedQuality,
  };

  static DownloadItem fromJson(Map<String, Object?> json) {
    final Object? rawEpisode = json['episodeRef'];
    final EpisodeRef episodeRef = rawEpisode is Map
        ? EpisodeRef.fromJson(rawEpisode.cast<String, Object?>())
        : const EpisodeRef(sourceId: '', animeKey: '', key: '');
    final Object? rawAnime = json['anime'];
    final Object? rawRanges = json['ranges'];
    final Object? rawSegments = json['completedSegments'];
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
      failureReason: DownloadFailureReason.fromName(
        json['failureReason'] as String?,
      ),
      ranges: <DownloadRange>[
        if (rawRanges is List)
          for (final Object? raw in rawRanges)
            if (DownloadRange.fromJson(raw) case final DownloadRange range)
              range,
      ],
      serverTag: json['serverTag'] as String?,
      completedSegments: <int>[
        if (rawSegments is List)
          for (final Object? raw in rawSegments)
            if (raw is num) raw.toInt(),
      ],
      segmentCount: (json['segmentCount'] as num?)?.toInt(),
      segmentBytes: (json['segmentBytes'] as num?)?.toInt(),
      playlistSignature: json['playlistSignature'] as String?,
      payloadComplete: json['payloadComplete'] as bool? ?? false,
      resolvedQuality: json['resolvedQuality'] as String?,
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
}) {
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
    createdAt: DateTime.now(),
  );
}

/// The key an item is stored under.
String downloadKey(DownloadItem item) => item.id;

/// A neutral reference used by the interface for grouping.
AnimeRef downloadAnime(DownloadItem item) => item.episodeRef.anime;
