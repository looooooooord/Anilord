import 'package:anilord/features/downloads/data/download_options_hub.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:flutter/foundation.dart';

/// Why a download could not be started, as a short typed code the hidden
/// diagnostics page prints without any personal data or source name.
enum DownloadStartError {
  offline,
  noLinks,
  noSpace,
  permission,
  sourceUnavailable,
  exists,
  unknown,
}

/// One failed download start. Holds only a neutral handle and the typed reason.
@immutable
class DownloadDiagnosticEntry {
  const DownloadDiagnosticEntry({
    required this.at,
    required this.episodeId,
    required this.reason,
  });

  final DateTime at;

  /// A neutral hash of the episode reference, never a title or a URL.
  final String episodeId;
  final DownloadStartError reason;

  String line() {
    String two(int v) => v.toString().padLeft(2, '0');
    final String time =
        '${two(at.hour)}:${two(at.minute)}:${two(at.second)}';
    return '$time $episodeId ${reason.name}';
  }
}

/// The in-memory ring of the last ten download-start errors, used by the
/// hidden diagnostics page.
class DownloadDiagnostics {
  DownloadDiagnostics._();

  static final DownloadDiagnostics instance = DownloadDiagnostics._();

  static const int maxEntries = 10;
  final List<DownloadDiagnosticEntry> _entries = <DownloadDiagnosticEntry>[];

  List<DownloadDiagnosticEntry> get entries =>
      List<DownloadDiagnosticEntry>.unmodifiable(_entries);

  void recordStartError(String episodeId, DownloadStartError reason) {
    _entries.add(
      DownloadDiagnosticEntry(
        at: DateTime.now(),
        episodeId: episodeId,
        reason: reason,
      ),
    );
    while (_entries.length > maxEntries) {
      _entries.removeAt(0);
    }
  }

  void recordFailureReason(String episodeId, DownloadFailureReason reason) {
    final DownloadStartError mapped = switch (reason) {
      DownloadFailureReason.noSpace => DownloadStartError.noSpace,
      DownloadFailureReason.noLinks => DownloadStartError.noLinks,
      DownloadFailureReason.offline => DownloadStartError.offline,
      DownloadFailureReason.removed => DownloadStartError.permission,
      _ => DownloadStartError.unknown,
    };
    recordStartError(episodeId, mapped);
  }

  void clear() => _entries.clear();
}

/// Formats one stage of an options test, listing each quality with its size,
/// duration, certainty flags and origin. Shared by the diagnostics page.
String describeOptionsSnapshot(DownloadOptionsSnapshot snapshot, int elapsedMs) {
  final StringBuffer buffer = StringBuffer()
    ..write('stage=${snapshot.stage.name} ${elapsedMs}ms');
  if (snapshot.fromCache) buffer.write(' cache=1');
  if (snapshot.error != null) buffer.write(' error=${snapshot.error!.name}');
  buffer.write(' qualities=${snapshot.estimate.heights.join(',')}');
  buffer.writeln();
  final Duration? duration = snapshot.estimate.duration;
  if (duration != null) {
    buffer.writeln(
      '  duration=${duration.inSeconds}s '
      'certainty=${snapshot.estimate.durationCertainty.name} '
      'origin=${snapshot.estimate.durationOrigin.name}',
    );
  }
  for (final quality in snapshot.estimate.qualities) {
    final String size = quality.bytes == null ? '?' : '${quality.bytes}B';
    final Duration? d = quality.duration;
    buffer.writeln(
      '  ${quality.height}p size=$size '
      'certainty=${quality.sizeCertainty.name} origin=${quality.sizeOrigin.name} '
      'duration=${d == null ? '?' : '${d.inSeconds}s'} '
      'certainty=${quality.durationCertainty.name} '
      'origin=${quality.durationOrigin.name}',
    );
  }
  return buffer.toString();
}

/// Formats the current download preferences for the diagnostics page.
String describeDownloadPreferences({
  required String quality,
  required String fallback,
  required bool wifiOnly,
  required bool dataSaver,
  required int concurrent,
  required int maxSpeedMbps,
  required String storage,
  required bool deleteAfterWatch,
  required bool showInGallery,
  required bool notifications,
  required bool autoResume,
}) {
  return <String>[
    'quality=$quality',
    'fallback=$fallback',
    'wifiOnly=$wifiOnly',
    'dataSaver=$dataSaver',
    'concurrent=$concurrent',
    'maxSpeedMbps=$maxSpeedMbps',
    'storage=$storage',
    'deleteAfterWatch=$deleteAfterWatch',
    'showInGallery=$showInGallery',
    'notifications=$notifications',
    'autoResume=$autoResume',
  ].join(' ');
}
