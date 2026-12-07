import 'dart:math' as math;

/// A neutral identity for a playlist or a file: the origin never reaches the
/// storage or the diagnostics log, only this number does.
String stableId(String value) {
  int hash = 0x811c9dc5;
  for (final int unit in value.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// One byte range of a file.
class ByteRange {
  const ByteRange(this.start, this.end);

  final int start;

  /// Inclusive.
  final int end;

  int get length => end - start + 1;
}

/// Splits a file into one range per connection. The leftover bytes go to the
/// last range so the ranges cover the file exactly once.
List<ByteRange> planChunks({
  required int total,
  required int workers,
  int minimumChunk = 2 * 1024 * 1024,
}) {
  if (total <= 0) return const <ByteRange>[];
  final int count = math.max(1, math.min(workers, total ~/ minimumChunk));
  final int chunk = (total / count).ceil();
  final List<ByteRange> ranges = <ByteRange>[];
  for (int index = 0; index < count; index++) {
    final int start = index * chunk;
    if (start >= total) break;
    final int end = math.min(total, start + chunk) - 1;
    ranges.add(ByteRange(start, end));
  }
  return ranges;
}

/// What was verified about a file before it was paused: the validators the
/// host published, its length, and the chunks that fully arrived.
///
/// The state is stored with the download, so a resume after a pause, a killed
/// app or a reboot continues where it stopped instead of starting over. A file
/// whose validators changed on the host cannot be resumed and says so.
class Mp4Resume {
  const Mp4Resume({
    required this.length,
    required this.chunkCount,
    this.etag,
    this.lastModified,
    this.done = const <int>{},
  });

  final int length;
  final int chunkCount;
  final String? etag;
  final String? lastModified;
  final Set<int> done;

  int get doneChunks => done.length;

  int get doneBytes {
    if (chunkCount == 0) return 0;
    final List<ByteRange> ranges = planChunks(
      total: length,
      workers: chunkCount,
      minimumChunk: 1,
    );
    int bytes = 0;
    for (final int index in done) {
      if (index >= 0 && index < ranges.length) bytes += ranges[index].length;
    }
    return bytes;
  }

  bool get isComplete => done.length >= chunkCount;

  /// Whether the bytes on disk still belong to the file the host publishes
  /// now. Weak validators are still compared: a changed ETag or a changed
  /// length means the old chunks must not be stitched into the new file.
  bool matches({
    required int length,
    required int chunkCount,
    String? etag,
    String? lastModified,
  }) {
    if (this.length != length || this.chunkCount != chunkCount) return false;
    if (this.etag != null && etag != null && this.etag != etag) return false;
    if (this.lastModified != null &&
        lastModified != null &&
        this.lastModified != lastModified) {
      return false;
    }
    return true;
  }

  Mp4Resume withChunk(int index) => Mp4Resume(
    length: length,
    chunkCount: chunkCount,
    etag: etag,
    lastModified: lastModified,
    done: <int>{...done, index},
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'length': length,
    'chunkCount': chunkCount,
    'etag': etag,
    'lastModified': lastModified,
    'done': done.toList()..sort(),
  };

  static Mp4Resume? fromJson(Map<String, Object?>? json) {
    if (json == null) return null;
    final Object? rawDone = json['done'];
    return Mp4Resume(
      length: (json['length'] as num?)?.toInt() ?? 0,
      chunkCount: (json['chunkCount'] as num?)?.toInt() ?? 0,
      etag: json['etag'] as String?,
      lastModified: json['lastModified'] as String?,
      done: <int>{
        if (rawDone is List)
          for (final Object? value in rawDone)
            if (value is num) value.toInt(),
      },
    );
  }
}

/// The resume headers for a ranged request: the range itself, and `If-Range`
/// so the host answers 200 when the file changed instead of mixing two
/// versions.
Map<String, String> rangedHeaders({
  required ByteRange range,
  String? etag,
  String? lastModified,
}) {
  final String? validator = etag ?? lastModified;
  return <String, String>{
    'Range': 'bytes=${range.start}-${range.end}',
    if (validator != null && validator.isNotEmpty) 'If-Range': validator,
  };
}

/// The resume state of an HLS episode: which segments fully arrived, how large
/// each one is, and the identity of the playlist they came from.
///
/// A segment counts only when its file is at least as large as the published
/// one; a short or corrupt segment is dropped and fetched again alone.
class HlsResume {
  const HlsResume({
    required this.playlistId,
    required this.segmentCount,
    this.sizes = const <int, int>{},
    this.done = const <int>{},
    this.bytes = 0,
  });

  final String playlistId;
  final int segmentCount;

  /// The size each finished segment must have on disk.
  final Map<int, int> sizes;
  final Set<int> done;

  /// The bytes written so far, for the progress and the space check.
  final int bytes;

  bool matches({required String playlistId, required int segmentCount}) =>
      this.playlistId == playlistId && this.segmentCount == segmentCount;

  List<int> get pending => <int>[
    for (int index = 0; index < segmentCount; index++)
      if (!done.contains(index)) index,
  ];

  HlsResume withSegment(int index, int size) => HlsResume(
    playlistId: playlistId,
    segmentCount: segmentCount,
    sizes: <int, int>{...sizes, index: size},
    done: <int>{...done, index},
    bytes: bytes + size,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'playlistId': playlistId,
    'segmentCount': segmentCount,
    'sizes': <String, int>{
      for (final MapEntry<int, int> entry in sizes.entries)
        '${entry.key}': entry.value,
    },
    'done': done.toList()..sort(),
    'bytes': bytes,
  };

  static HlsResume? fromJson(Map<String, Object?>? json) {
    if (json == null) return null;
    final Object? rawDone = json['done'];
    final Object? rawSizes = json['sizes'];
    return HlsResume(
      playlistId: json['playlistId'] as String? ?? '',
      segmentCount: (json['segmentCount'] as num?)?.toInt() ?? 0,
      sizes: <int, int>{
        if (rawSizes is Map)
          for (final MapEntry<Object?, Object?> entry in rawSizes.entries)
            if (int.tryParse(entry.key.toString()) != null &&
                entry.value is num)
              int.parse(entry.key.toString()): (entry.value as num).toInt(),
      },
      done: <int>{
        if (rawDone is List)
          for (final Object? value in rawDone)
            if (value is num) value.toInt(),
      },
      bytes: (json['bytes'] as num?)?.toInt() ?? 0,
    );
  }
}
