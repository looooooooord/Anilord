import 'dart:math' as math;

/// One encryption key a media playlist points at.
class HlsKey {
  const HlsKey({required this.uri, this.iv});

  final Uri uri;
  final String? iv;

  String get line {
    final StringBuffer buffer = StringBuffer('#EXT-X-KEY:METHOD=AES-128,URI="');
    buffer.write('key.bin');
    if (iv != null && iv!.isNotEmpty) buffer.write('",IV=$iv');
    buffer.write('"');
    return buffer.toString();
  }
}

/// A parsed media playlist, ready to be fetched segment by segment.
class HlsMedia {
  const HlsMedia({
    required this.segments,
    required this.keys,
    required this.keyForSegment,
    required this.initSegment,
    required this.targetDuration,
    this.duration = Duration.zero,
    this.hasByteRanges = false,
  });

  final List<Uri> segments;

  /// The key index of each segment, `-1` when the segment is clear.
  final List<int> keyForSegment;
  final List<HlsKey> keys;
  final Uri? initSegment;
  final double targetDuration;

  /// The summed `#EXTINF` of every segment, zero when the playlist omits it.
  final Duration duration;

  /// Byte-range playlists need the segments re-indexed; they are declined.
  final bool hasByteRanges;

  bool get isSupported => segments.isNotEmpty && !hasByteRanges;
}

/// Reads the `#EXT-X-STREAM-INF` variants of a master playlist.
class HlsVariant {
  const HlsVariant({
    required this.uri,
    required this.height,
    required this.bandwidth,
  });

  final Uri uri;
  final int height;
  final int bandwidth;
}

List<HlsVariant> parseHlsVariants(String text, Uri base) {
  final List<HlsVariant> variants = <HlsVariant>[];
  final List<String> lines = text.split('\n');
  for (int index = 0; index < lines.length; index++) {
    final String line = lines[index].trim();
    if (!line.startsWith('#EXT-X-STREAM-INF')) continue;
    int height = 0;
    int bandwidth = 0;
    final RegExpMatch? heightMatch = RegExp(
      r'RESOLUTION=\d+x(\d+)',
      caseSensitive: false,
    ).firstMatch(line);
    if (heightMatch != null) {
      height = int.tryParse(heightMatch.group(1) ?? '') ?? 0;
    }
    final RegExpMatch? bandwidthMatch = RegExp(
      r'BANDWIDTH=(\d+)',
      caseSensitive: false,
    ).firstMatch(line);
    if (bandwidthMatch != null) {
      bandwidth = int.tryParse(bandwidthMatch.group(1) ?? '') ?? 0;
    }
    String? target;
    for (int next = index + 1; next < lines.length; next++) {
      final String candidate = lines[next].trim();
      if (candidate.isEmpty || candidate.startsWith('#')) continue;
      target = candidate;
      break;
    }
    if (target == null) continue;
    variants.add(
      HlsVariant(
        uri: base.resolve(target),
        height: height,
        bandwidth: bandwidth,
      ),
    );
  }
  return variants;
}

/// The variant closest to [wanted], preferring the nearest lower resolution.
HlsVariant? pickHlsVariant(List<HlsVariant> variants, int wanted) {
  if (variants.isEmpty) return null;
  final List<HlsVariant> sorted = <HlsVariant>[...variants]
    ..sort((HlsVariant a, HlsVariant b) => a.height.compareTo(b.height));
  HlsVariant? lower;
  for (final HlsVariant variant in sorted) {
    if (variant.height == 0) continue;
    if (variant.height <= wanted) lower = variant;
  }
  if (lower != null) return lower;
  return sorted.first;
}

/// Parses a media playlist into absolute segments and keys.
HlsMedia parseHlsMedia(String text, Uri base) {
  final List<Uri> segments = <Uri>[];
  final List<int> keyForSegment = <int>[];
  final List<HlsKey> keys = <HlsKey>[];
  int currentKey = -1;
  Uri? initSegment;
  double targetDuration = 4;
  double totalSeconds = 0;
  bool byteRanges = false;

  for (final String raw in text.split('\n')) {
    final String line = raw.trim();
    if (line.isEmpty) continue;

    if (line.startsWith('#EXTINF:')) {
      final String value = line.substring(8).split(',').first;
      totalSeconds += double.tryParse(value.trim()) ?? 0;
      continue;
    }

    if (line.startsWith('#EXT-X-TARGETDURATION:')) {
      targetDuration = double.tryParse(line.split(':').last) ?? targetDuration;
      continue;
    }
    if (line.startsWith('#EXT-X-BYTERANGE:')) {
      byteRanges = true;
      continue;
    }
    if (line.startsWith('#EXT-X-KEY:')) {
      if (line.toUpperCase().contains('METHOD=NONE')) {
        currentKey = -1;
        continue;
      }
      final String? uri = _attribute(line, 'URI');
      if (uri == null || uri.isEmpty) continue;
      final String? iv = _attribute(line, 'IV');
      final HlsKey key = HlsKey(uri: base.resolve(uri), iv: iv);
      final int known = keys.indexWhere(
        (HlsKey item) => item.uri == key.uri && item.iv == key.iv,
      );
      if (known >= 0) {
        currentKey = known;
      } else {
        keys.add(key);
        currentKey = keys.length - 1;
      }
      continue;
    }
    if (line.startsWith('#EXT-X-MAP:')) {
      final String? uri = _attribute(line, 'URI');
      if (uri != null && uri.isNotEmpty) initSegment = base.resolve(uri);
      continue;
    }
    if (line.startsWith('#')) continue;

    segments.add(base.resolve(line));
    keyForSegment.add(currentKey);
  }

  return HlsMedia(
    segments: segments,
    keys: keys,
    keyForSegment: keyForSegment,
    initSegment: initSegment,
    targetDuration: math.max(1, targetDuration),
    duration: Duration(seconds: totalSeconds.round()),
    hasByteRanges: byteRanges,
  );
}

String? _attribute(String line, String name) {
  final RegExpMatch? match = RegExp(
    '$name="([^"]*)"',
    caseSensitive: false,
  ).firstMatch(line);
  if (match != null) return match.group(1);
  final RegExpMatch? bare = RegExp(
    '$name=([^,]*)',
    caseSensitive: false,
  ).firstMatch(line);
  return bare?.group(1);
}

/// Builds the offline playlist: every URI becomes a file beside it.
String buildLocalPlaylist({
  required HlsMedia media,
  required List<String> segmentFiles,
  required List<String> keyFiles,
  required String? initFile,
}) {
  final StringBuffer buffer = StringBuffer()
    ..writeln('#EXTM3U')
    ..writeln('#EXT-X-VERSION:3')
    ..writeln('#EXT-X-PLAYLIST-TYPE:VOD')
    ..writeln('#EXT-X-TARGETDURATION:${media.targetDuration.ceil()}')
    ..writeln('#EXT-X-MEDIA-SEQUENCE:0');

  if (initFile != null) {
    buffer.writeln('#EXT-X-MAP:URI="$initFile"');
  }

  int activeKey = -1;
  for (int index = 0; index < segmentFiles.length; index++) {
    final int key = index < media.keyForSegment.length
        ? media.keyForSegment[index]
        : -1;
    if (key != activeKey) {
      if (key >= 0 && key < keyFiles.length) {
        final HlsKey source = media.keys[key];
        final StringBuffer keyLine = StringBuffer(
          '#EXT-X-KEY:METHOD=AES-128,URI="${keyFiles[key]}"',
        );
        if (source.iv != null && source.iv!.isNotEmpty) {
          keyLine.write(',IV=${source.iv}');
        }
        buffer.writeln(keyLine);
      } else {
        buffer.writeln('#EXT-X-KEY:METHOD=NONE');
      }
      activeKey = key;
    }
    buffer
      ..writeln('#EXTINF:${media.targetDuration.toStringAsFixed(3)},')
      ..writeln(segmentFiles[index]);
  }

  buffer.writeln('#EXT-X-ENDLIST');
  return buffer.toString();
}
