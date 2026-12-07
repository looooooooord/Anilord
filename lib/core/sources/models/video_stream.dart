import 'package:flutter/foundation.dart';

import 'package:anilord/core/sources/models/enums.dart';

/// A subtitle track published beside a stream.
@immutable
class VideoSubtitle {
  const VideoSubtitle({required this.url, required this.language});

  final String url;

  /// Language label as published, e.g. `العربية`.
  final String language;

  Map<String, Object?> toJson() => <String, Object?>{
    'url': url,
    'language': language,
  };

  static VideoSubtitle fromJson(Map<String, Object?> json) => VideoSubtitle(
    url: json['url'] as String? ?? '',
    language: json['language'] as String? ?? '',
  );

  @override
  bool operator ==(Object other) =>
      other is VideoSubtitle && other.url == url && other.language == language;

  @override
  int get hashCode => Object.hash(url, language);
}

/// One playable rendition of an episode.
@immutable
class VideoStream {
  const VideoStream({
    required this.url,
    required this.quality,
    required this.format,
    this.headers = const <String, String>{},
    this.subtitles = const <VideoSubtitle>[],
    this.introStart,
    this.introEnd,
  });

  final String url;

  /// Quality label, e.g. `1080p` or `auto`.
  final String quality;
  final VideoFormat format;

  /// Headers the media host requires (referer, origin, user agent).
  final Map<String, String> headers;
  final List<VideoSubtitle> subtitles;

  /// Where the opening credits run, when the source publishes it. Never
  /// guessed: a source that says nothing leaves both null and the seek bar
  /// draws no marker.
  final Duration? introStart;
  final Duration? introEnd;

  /// The published intro range, or null when there is no usable one.
  ({Duration start, Duration end})? get introRange {
    final Duration? start = introStart;
    final Duration? end = introEnd;
    if (start == null || end == null) return null;
    if (end <= start) return null;
    return (start: start, end: end);
  }

  /// Number of pixels the quality label advertises, `0` when it names none.
  int get qualityRank => rankOf(quality);

  /// Reads a height out of any label a source may use — `480`, `480p`, `HD`,
  /// `FHD`, `4K`, or text containing one of them — so settings and streams can
  /// be compared without knowing each source's wording.
  static int rankOf(String label) {
    final String text = label.toLowerCase();
    final int digits =
        int.tryParse(RegExp(r'\d+').firstMatch(text)?.group(0) ?? '') ?? 0;
    if (digits >= 360) return digits;
    if (text.contains('8k')) return 4320;
    if (text.contains('4k') || text.contains('uhd')) return 2160;
    if (text.contains('fhd') || text.contains('full hd')) return 1080;
    if (text.contains('hd')) return 720;
    if (text.contains('sd')) return 480;
    return digits;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'url': url,
    'quality': quality,
    'format': format.name,
    'headers': headers,
    'subtitles': [for (final subtitle in subtitles) subtitle.toJson()],
    'introStart': introStart?.inMilliseconds,
    'introEnd': introEnd?.inMilliseconds,
  };

  static VideoStream fromJson(Map<String, Object?> json) => VideoStream(
    url: json['url'] as String? ?? '',
    quality: json['quality'] as String? ?? '',
    format: VideoFormat.values.firstWhere(
      (format) => format.name == json['format'],
      orElse: () => VideoFormat.other,
    ),
    headers: <String, String>{
      for (final entry in (json['headers'] as Map? ?? const {}).entries)
        entry.key.toString(): entry.value.toString(),
    },
    subtitles: <VideoSubtitle>[
      for (final item in (json['subtitles'] as List? ?? const <Object?>[]))
        if (item is Map) VideoSubtitle.fromJson(item.cast<String, Object?>()),
    ],
    introStart: json['introStart'] is num
        ? Duration(milliseconds: (json['introStart'] as num).toInt())
        : null,
    introEnd: json['introEnd'] is num
        ? Duration(milliseconds: (json['introEnd'] as num).toInt())
        : null,
  );

  @override
  bool operator ==(Object other) =>
      other is VideoStream &&
      other.url == url &&
      other.quality == quality &&
      other.format == format &&
      mapEquals(other.headers, headers) &&
      listEquals(other.subtitles, subtitles);

  @override
  int get hashCode => Object.hash(
    url,
    quality,
    format,
    Object.hashAllUnordered(headers.entries.map((e) => e.key + e.value)),
    Object.hashAll(subtitles),
  );
}

/// A mirror of one episode: every rendition that mirror publishes.
@immutable
class VideoServer {
  const VideoServer({required this.streams});

  final List<VideoStream> streams;

  bool get isEmpty => streams.isEmpty;

  /// The rendition the player should try first.
  VideoStream? get best {
    if (streams.isEmpty) return null;
    final sorted = [...streams]
      ..sort((a, b) => b.qualityRank.compareTo(a.qualityRank));
    return sorted.first;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'streams': [for (final stream in streams) stream.toJson()],
  };

  static VideoServer fromJson(Map<String, Object?> json) => VideoServer(
    streams: <VideoStream>[
      for (final item in (json['streams'] as List? ?? const <Object?>[]))
        if (item is Map) VideoStream.fromJson(item.cast<String, Object?>()),
    ],
  );

  @override
  bool operator ==(Object other) =>
      other is VideoServer && listEquals(other.streams, streams);

  @override
  int get hashCode => Object.hashAll(streams);
}
