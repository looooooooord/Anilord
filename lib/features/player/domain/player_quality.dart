import 'package:anilord/core/sources/models/video_stream.dart';

/// The rules that keep a *server* and a *quality* apart.
///
/// A server is a host that publishes renditions. A quality is one resolution
/// inside the selected server. The panel must never list a host as a quality,
/// never show one label twice, and never invent a value the source did not
/// publish: when every rendition has no usable label, the only choice is
/// «Auto».
abstract final class PlayerQuality {
  /// The renditions of one server, highest first, one per distinct label.
  ///
  /// Unlabelled renditions are kept only when the server publishes nothing
  /// else, so they never compete with real labels.
  static List<VideoStream> ordered(List<VideoStream> streams) {
    final List<VideoStream> sorted = <VideoStream>[...streams]..sort(_compare);
    final bool hasLabelled = sorted.any(hasLabel);
    final Set<String> seen = <String>{};
    final List<VideoStream> result = <VideoStream>[];
    for (final VideoStream stream in sorted) {
      if (!hasLabel(stream)) {
        if (hasLabelled) continue;
        if (seen.contains('')) continue;
        seen.add('');
        result.add(stream);
        continue;
      }
      final String key = stream.quality.trim().toLowerCase();
      if (!seen.add(key)) continue;
      result.add(stream);
    }
    return result;
  }

  /// A rendition that names a resolution, as opposed to a bare file or a
  /// host name that happens to carry a digit.
  static bool hasLabel(VideoStream stream) =>
      stream.quality.trim().isNotEmpty && stream.qualityRank >= 144;

  /// What the panel prints for one rendition.
  static String label(VideoStream stream, String autoLabel) =>
      hasLabel(stream) ? stream.quality.trim() : autoLabel;

  /// The value line of the quality section.
  static String valueLabel(VideoStream? stream, String autoLabel) =>
      stream == null ? autoLabel : label(stream, autoLabel);

  static int _compare(VideoStream a, VideoStream b) {
    final int rank = b.qualityRank.compareTo(a.qualityRank);
    if (rank != 0) return rank;
    // An unlabelled rendition always sorts last.
    final bool aLabel = hasLabel(a);
    final bool bLabel = hasLabel(b);
    if (aLabel != bLabel) return aLabel ? -1 : 1;
    return a.format.index.compareTo(b.format.index);
  }
}

/// One row of the quality panel, so the UI and its test read the same data.
class QualityChoice {
  const QualityChoice({
    required this.stream,
    required this.label,
    required this.selected,
  });

  final VideoStream stream;
  final String label;
  final bool selected;
}
