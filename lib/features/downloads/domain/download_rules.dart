import 'dart:math';

import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';

export 'package:anilord/features/downloads/domain/download_item.dart'
    show DownloadFailureReason;

/// Every legal move between two states of one download.
///
/// The table is the only place a state changes, so a task can never jump from
/// `completed` to `preparing` or from `cancelled` to `completed` by accident.
const Map<DownloadStatus, Set<DownloadStatus>> kDownloadTransitions =
    <DownloadStatus, Set<DownloadStatus>>{
      DownloadStatus.queued: <DownloadStatus>{
        DownloadStatus.preparing,
        DownloadStatus.downloading,
        DownloadStatus.paused,
        DownloadStatus.waitingForWifi,
        DownloadStatus.failed,
        DownloadStatus.cancelled,
      },
      DownloadStatus.preparing: <DownloadStatus>{
        DownloadStatus.downloading,
        DownloadStatus.queued,
        DownloadStatus.paused,
        DownloadStatus.waitingForWifi,
        DownloadStatus.failed,
        DownloadStatus.cancelled,
      },
      DownloadStatus.downloading: <DownloadStatus>{
        DownloadStatus.preparing,
        DownloadStatus.paused,
        DownloadStatus.waitingForWifi,
        DownloadStatus.completed,
        DownloadStatus.failed,
        DownloadStatus.cancelled,
      },
      DownloadStatus.paused: <DownloadStatus>{
        DownloadStatus.queued,
        DownloadStatus.downloading,
        DownloadStatus.failed,
        DownloadStatus.cancelled,
      },
      DownloadStatus.waitingForWifi: <DownloadStatus>{
        DownloadStatus.queued,
        DownloadStatus.paused,
        DownloadStatus.downloading,
        DownloadStatus.failed,
        DownloadStatus.cancelled,
      },
      DownloadStatus.failed: <DownloadStatus>{
        DownloadStatus.queued,
        DownloadStatus.cancelled,
      },
      DownloadStatus.completed: <DownloadStatus>{
        DownloadStatus.queued,
        DownloadStatus.failed,
        DownloadStatus.cancelled,
      },
      DownloadStatus.cancelled: <DownloadStatus>{
        DownloadStatus.queued,
        DownloadStatus.cancelled,
      },
    };

/// Whether the engine may move a task from [from] to [to].
bool canTransition(DownloadStatus from, DownloadStatus to) {
  if (from == to) return true;
  return kDownloadTransitions[from]?.contains(to) ?? false;
}

/// The next state, or `null` when the move is not legal.
DownloadStatus? nextStatus(DownloadStatus from, DownloadStatus to) =>
    canTransition(from, to) ? to : null;

/// A retry delay that grows exponentially and carries jitter, so a source that
/// is briefly down does not receive a burst of identical retries.
///
/// Attempt 1 waits about 4 s, attempt 2 about 8 s, and so on up to [cap].
Duration retryDelay(
  int attempt, {
  Duration base = const Duration(seconds: 2),
  Duration cap = const Duration(minutes: 2),
  Random? random,
}) {
  final int safe = attempt < 1 ? 1 : attempt;
  final int exponent = (safe - 1).clamp(0, 10);
  final double full = base.inMilliseconds * pow(2, exponent).toDouble();
  final double capped = full > cap.inMilliseconds
      ? cap.inMilliseconds.toDouble()
      : full;
  final Random source = random ?? Random();
  // Jitter of ±20 % keeps a fleet of tasks from retrying in lock step.
  final double jitter = 0.8 + source.nextDouble() * 0.4;
  return Duration(milliseconds: (capped * jitter).round().clamp(250, 1 << 30));
}

/// Whether a progress update may be written to the interface now. The bytes
/// keep arriving; only the visible tick is limited.
bool shouldEmitProgress(
  DateTime now,
  DateTime? last, [
  Duration interval = const Duration(milliseconds: 400),
]) {
  if (last == null) return true;
  return now.difference(last) >= interval;
}

/// The tasks to start next: the oldest queued first (episode 1 before 2), up to
/// the free slots of the concurrency limit.
List<String> nextStartableIds(
  List<DownloadItem> items, {
  required int limit,
  bool wifiOnly = false,
  bool onWifi = true,
}) {
  final int safeLimit = limit < 1 ? 1 : limit;
  final int active = items
      .where(
        (DownloadItem item) =>
            item.status == DownloadStatus.downloading ||
            item.status == DownloadStatus.preparing,
      )
      .length;
  final int free = safeLimit - active;
  if (free <= 0 || (wifiOnly && !onWifi)) return const <String>[];
  final List<DownloadItem> queued = <DownloadItem>[
    for (final DownloadItem item in items)
      if (item.status == DownloadStatus.queued) item,
  ]..sort(
    (DownloadItem a, DownloadItem b) => (a.createdAt ?? DateTime(2000))
        .compareTo(b.createdAt ?? DateTime(2000)),
  );
  return <String>[
    for (final DownloadItem item in queued.take(free)) item.id,
  ];
}

/// Whether a queued task may run with the current network and settings.
bool isBlockedByNetwork({
  required bool wifiOnly,
  required bool onWifi,
}) => wifiOnly && !onWifi;

/// A file name the shared video library accepts: no illegal character, no
/// trailing dot, never empty and never longer than 110 characters.
String sanitizeDownloadName(String value) {
  String clean = value
      .replaceAll(RegExp(r'[/\\:*?"<>|\u0000-\u001f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  clean = clean.replaceAll(RegExp(r'[.\s]+$'), '');
  if (clean.length > 110) clean = clean.substring(0, 110).trim();
  if (clean.isEmpty) clean = 'Anilord';
  return clean;
}

/// The name a finished episode takes on the device.
///
/// `«<anime name> <episode number>»` for a series, `«<anime name> 🍿»` for a
/// film. A name already in use gains a counted suffix, so two episodes never
/// overwrite each other.
String buildDownloadFileName({
  required String title,
  required int episodeNumber,
  required bool isMovie,
  String? customName,
  String extension = 'mp4',
  Iterable<String> existingNames = const <String>[],
}) {
  final String chosen = (customName ?? '').trim();
  final String base = chosen.isNotEmpty
      ? sanitizeDownloadName(chosen)
      : sanitizeDownloadName(
          isMovie ? '$title 🍿' : '$title $episodeNumber',
        );
  final Set<String> taken = <String>{
    for (final String name in existingNames) name.toLowerCase(),
  };
  final String suffix = extension.isEmpty ? '' : '.$extension';
  String candidate = '$base$suffix';
  int counter = 2;
  while (taken.contains(candidate.toLowerCase())) {
    candidate = '$base ($counter)$suffix';
    counter++;
    if (counter > 99) break;
  }
  return candidate;
}

/// The neutral file name of one HLS segment, kept beside the playlist.
String hlsSegmentName(int index) =>
    'seg_${index.toString().padLeft(5, '0')}.ts';

/// The segment slots that already hold a complete file.
///
/// A resumed HLS download fetches only the missing segments; the completed
/// ones are never requested again.
Set<int> completedHlsSegments(
  Iterable<String> fileNames,
  int count, {
  Map<String, int> sizes = const <String, int>{},
}) {
  final Set<String> present = <String>{...fileNames};
  final Set<int> done = <int>{};
  for (int index = 0; index < count; index++) {
    final String name = hlsSegmentName(index);
    if (!present.contains(name)) continue;
    final int? size = sizes[name];
    if (size != null && size <= 0) continue;
    done.add(index);
  }
  return done;
}

/// A short, stable signature of a media playlist. It changes when the source
/// publishes different segments, which tells the engine that a half-finished
/// folder belongs to another rendition and must be thrown away.
String hlsPlaylistSignature(List<Uri> segments, Uri? init) {
  int hash = 0x811c9dc5;
  void feed(String value) {
    for (final int unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
  }

  feed(init?.toString() ?? '');
  feed('|');
  feed(segments.length.toString());
  if (segments.isNotEmpty) {
    feed(segments.first.toString());
    feed(segments.last.toString());
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// Where a finished episode is stored: the shared library when the user asked
/// for it, otherwise the app's own folder.
bool publishesToLibrary(bool showInGallery) => showInGallery;

/// The type of the finished file, for the album and the player.
String downloadExtensionFor({required bool hls, required bool hasInit}) =>
    hls ? (hasInit ? 'mp4' : 'ts') : 'mp4';

/// The episode label of a work: «الحلقة 7», or the film mark.
String downloadEpisodeBadge({
  required AnimeType type,
  required int episodeNumber,
  required String Function(int) episodeLabel,
}) => type == AnimeType.movie ? '🍿' : episodeLabel(episodeNumber);
