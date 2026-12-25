import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Reads a duration out of an MP4 `moov` box that sits at the start of the
/// file. Returns null when the box is not complete in [data], when the file
/// has no duration in its header, or when the bytes are not an MP4.
Duration? parseMp4DurationFromHead(Uint8List data, {int? fileSize}) {
  if (data.length < 16) return null;
  int offset = 0;
  while (offset + 8 <= data.length) {
    final int? size32 = _u32(data, offset);
    if (size32 == null) return null;
    final String type = _type(data, offset + 4);
    int header = 8;
    int size = size32;
    if (size32 == 1) {
      final int? large = _u64(data, offset + 8);
      if (large == null) return null;
      size = large;
      header = 16;
    } else if (size32 == 0) {
      size = fileSize != null && fileSize > offset
          ? fileSize - offset
          : data.length - offset;
    }
    if (size < header) return null;
    if (type == 'moov') {
      if (offset + size > data.length) return null;
      return _durationInMoov(
        Uint8List.sublistView(data, offset + header, offset + size),
      );
    }
    if (offset + size > data.length) return null;
    offset += size;
  }
  return null;
}

/// Reads a duration out of an MP4 whose `moov` box sits at the end. [tail] is
/// the last bytes of the file; [fileSize] is the full length. The `mvhd` box is
/// found by its type marker and validated before its fields are trusted.
Duration? parseMp4DurationFromTail(Uint8List tail, {required int fileSize}) {
  if (tail.length < 24) return null;
  int? mvhdTimescale;
  int? mvhdDuration;
  final int? mehdIndex = _findType(tail, 'mehd');
  final int? mvhdIndex = _findType(tail, 'mvhd');
  if (mvhdIndex != null) {
    // The `mvhd` payload begins right after the 4-byte type; the box size is
    // the 4 bytes before it.
    final int payload = mvhdIndex + 4;
    if (payload + 4 <= tail.length) {
      final int version = tail[payload];
      if (version == 0 && payload + 20 <= tail.length) {
        mvhdTimescale = _u32(tail, payload + 12);
        mvhdDuration = _u32(tail, payload + 16);
      } else if (version == 1 && payload + 32 <= tail.length) {
        mvhdTimescale = _u32(tail, payload + 20);
        mvhdDuration = _u64(tail, payload + 24);
      }
    }
  }
  if (mvhdTimescale != null &&
      mvhdTimescale > 0 &&
      mvhdTimescale < 100000000 &&
      mvhdDuration != null &&
      mvhdDuration > 0) {
    final int seconds = mvhdDuration ~/ mvhdTimescale;
    if (seconds > 0 && seconds < 24 * 3600) {
      return Duration(seconds: seconds);
    }
  }
  if (mehdIndex != null && mvhdTimescale != null && mvhdTimescale > 0) {
    final int payload = mehdIndex + 4;
    if (payload + 4 <= tail.length) {
      final int version = tail[payload];
      final int? fragment;
      if (version == 0 && payload + 8 <= tail.length) {
        fragment = _u32(tail, payload + 4);
      } else if (version == 1 && payload + 12 <= tail.length) {
        fragment = _u64(tail, payload + 4);
      } else {
        fragment = null;
      }
      if (fragment != null && fragment > 0) {
        final int seconds = fragment ~/ mvhdTimescale;
        if (seconds > 0 && seconds < 24 * 3600) {
          return Duration(seconds: seconds);
        }
      }
    }
  }
  return null;
}

Duration? _durationInMoov(Uint8List moov) {
  int offset = 0;
  int? timescale;
  int? duration;
  int? mehdDuration;
  while (offset + 8 <= moov.length) {
    final int? size32 = _u32(moov, offset);
    if (size32 == null) break;
    final String type = _type(moov, offset + 4);
    int header = 8;
    int size = size32;
    if (size32 == 1) {
      final int? large = _u64(moov, offset + 8);
      if (large == null) break;
      size = large;
      header = 16;
    } else if (size32 == 0) {
      size = moov.length - offset;
    }
    if (size < header || offset + size > moov.length) break;
    final Uint8List body = Uint8List.sublistView(
      moov,
      offset + header,
      offset + size,
    );
    if (type == 'mvhd' && body.length >= 20) {
      final int version = body[0];
      if (version == 0 && body.length >= 20) {
        timescale = _u32(body, 12);
        duration = _u32(body, 16);
      } else if (version == 1 && body.length >= 32) {
        timescale = _u32(body, 20);
        duration = _u64(body, 24);
      }
    } else if (type == 'mvex') {
      mehdDuration = _fragmentDuration(body);
    }
    offset += size;
  }
  if (timescale == null || timescale <= 0) return null;
  final int? chosen = (duration != null && duration > 0)
      ? duration
      : mehdDuration;
  if (chosen == null || chosen <= 0) return null;
  final int seconds = chosen ~/ timescale;
  if (seconds <= 0 || seconds >= 24 * 3600) return null;
  return Duration(seconds: seconds);
}

int? _fragmentDuration(Uint8List mvex) {
  int offset = 0;
  while (offset + 8 <= mvex.length) {
    final int? size32 = _u32(mvex, offset);
    if (size32 == null) return null;
    final String type = _type(mvex, offset + 4);
    final int size = size32 < 8 ? mvex.length - offset : size32;
    if (size < 8 || offset + size > mvex.length) return null;
    if (type == 'mehd') {
      final int payload = offset + 8;
      if (payload + 4 > mvex.length) return null;
      final int version = mvex[payload];
      if (version == 0 && payload + 8 <= mvex.length) {
        return _u32(mvex, payload + 4);
      }
      if (version == 1 && payload + 12 <= mvex.length) {
        return _u64(mvex, payload + 4);
      }
      return null;
    }
    offset += size;
  }
  return null;
}

int? _findType(Uint8List data, String type) {
  final List<int> code = type.codeUnits;
  for (int i = 0; i + 4 <= data.length; i++) {
    if (data[i] == code[0] &&
        data[i + 1] == code[1] &&
        data[i + 2] == code[2] &&
        data[i + 3] == code[3]) {
      return i - 4 >= 0 ? i : null;
    }
  }
  return null;
}

int? _u32(Uint8List data, int offset) {
  if (offset < 0 || offset + 4 > data.length) return null;
  return (data[offset] << 24) |
      (data[offset + 1] << 16) |
      (data[offset + 2] << 8) |
      data[offset + 3];
}

int? _u64(Uint8List data, int offset) {
  final int? high = _u32(data, offset);
  final int? low = _u32(data, offset + 4);
  if (high == null || low == null) return null;
  return high * 0x100000000 + low;
}

String _type(Uint8List data, int offset) {
  if (offset < 0 || offset + 4 > data.length) return '';
  return String.fromCharCodes(data.sublist(offset, offset + 4));
}

/// Reads the container duration of a plain MP4 with two small ranged reads: the
/// head first (metadata at the start), then a bounded tail (metadata at the
/// end). A fragmented file uses its `mehd` fragment duration when present.
/// Returns null when the host does not answer ranges or the layout is unknown.
Future<Duration?> probeMp4Duration({
  required Dio dio,
  required String url,
  required Map<String, String> headers,
  int fileLength = 0,
  CancelToken? cancelToken,
  Duration timeout = const Duration(seconds: 6),
  int headBytes = 64 * 1024,
  int tailBytes = 256 * 1024,
  int knownLength = 0,
  Future<Response<Uint8List>> Function(String url, Map<String, String> headers, String range, CancelToken? token)?
  fetch,
}) async {
  final int total = fileLength > 0 ? fileLength : knownLength;
  Future<Uint8List?> range(int start, int end) async {
    if (end < start) return null;
    final String value = 'bytes=$start-$end';
    try {
      final Response<Uint8List> response;
      if (fetch != null) {
        response = await fetch(url, headers, value, cancelToken);
      } else {
        response = await dio
            .get<Uint8List>(
              url,
              options: Options(
                responseType: ResponseType.bytes,
                headers: <String, String>{
                  ...headers,
                  'Range': value,
                  'Accept': 'video/*,application/octet-stream,*/*',
                },
                validateStatus: (int? status) => status != null && status < 400,
                receiveTimeout: timeout,
                sendTimeout: timeout,
              ),
              cancelToken: cancelToken,
            )
            .timeout(timeout + const Duration(milliseconds: 200));
      }
      final int status = response.statusCode ?? 0;
      if (status != 200 && status != 206) return null;
      final List<int>? raw = response.data;
      if (raw == null || raw.isEmpty) return null;
      return raw is Uint8List ? raw : Uint8List.fromList(raw);
    } on Object {
      return null;
    }
  }

  final Uint8List? head = await range(0, math.min(headBytes - 1, total > 0 ? total - 1 : headBytes - 1));
  if (head != null) {
    final Duration? fromHead = parseMp4DurationFromHead(
      head,
      fileSize: total > 0 ? total : null,
    );
    if (fromHead != null) return fromHead;
    // The tail is only worth reading when the head did not carry a moov.
    if (total > head.length) {
      final int start = math.max(0, total - tailBytes);
      final Uint8List? tail = await range(start, total - 1);
      if (tail != null) {
        final Duration? fromTail = parseMp4DurationFromTail(
          tail,
          fileSize: total,
        );
        if (fromTail != null) return fromTail;
      }
    } else {
      final Duration? fromTail = parseMp4DurationFromTail(
        head,
        fileSize: total > 0 ? total : head.length,
      );
      if (fromTail != null) return fromTail;
    }
  }
  return null;
}
