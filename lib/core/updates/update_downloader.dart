import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import 'package:anilord/core/updates/update_manifest.dart';

/// How far a package download has got. Both values are bytes; [total] is 0
/// while the server has not stated the size.
typedef UpdateProgress = void Function(int received, int total);

/// Downloads a release package with progress, cancellation and resumption.
///
/// A cancelled download keeps its partial file, so resuming sends a `Range`
/// request from the last byte written instead of starting over.
class UpdateDownloader {
  UpdateDownloader({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(minutes: 3),
              followRedirects: true,
              maxRedirects: 8,
              validateStatus: (int? status) =>
                  status != null && status >= 200 && status < 400,
              headers: const <String, String>{'Accept': '*/*'},
            ),
          );

  final Dio _dio;
  CancelToken? _cancel;

  bool get isDownloading => _cancel != null;

  /// Stops the active download; the partial file stays on disk.
  void cancel() {
    _cancel?.cancel('cancelled');
  }

  /// Downloads [asset] into [target], resuming what is already there.
  Future<File> download(
    UpdateAsset asset, {
    required File target,
    required UpdateProgress onProgress,
  }) async {
    await target.parent.create(recursive: true);

    final CancelToken cancel = CancelToken();
    _cancel = cancel;

    int written = 0;
    RandomAccessFile? file;
    try {
      int start = 0;
      if (await target.exists()) start = await target.length();

      final Response<ResponseBody> response = await _dio.get<ResponseBody>(
        asset.url,
        options: Options(
          responseType: ResponseType.stream,
          headers: start > 0 ? <String, String>{'Range': 'bytes=$start-'} : null,
          validateStatus: (int? status) =>
              status != null && status >= 200 && status < 400,
        ),
        cancelToken: cancel,
      );

      // A server that ignores `Range` answers 200 with the whole file: start
      // again from zero so the bytes are never stitched twice.
      final bool resumed = (response.statusCode ?? 200) == 206 && start > 0;
      if (!resumed) start = 0;
      written = start;

      final int? declared = int.tryParse(
        response.headers.value(Headers.contentLengthHeader) ?? '',
      );
      final int total = declared == null || declared <= 0
          ? asset.size
          : declared + start;
      onProgress(written, total);

      file = await target.open(
        mode: resumed ? FileMode.append : FileMode.write,
      );
      final Stream<dynamic>? body = response.data?.stream;
      if (body == null) throw const FileSystemException('empty response');
      await for (final dynamic chunk in body) {
        final List<int> bytes = chunk as List<int>;
        file.writeFromSync(bytes);
        written += bytes.length;
        onProgress(written, total);
      }
      return target;
    } finally {
      await file?.close();
      if (identical(_cancel, cancel)) _cancel = null;
    }
  }

  /// The SHA-256 hex digest of [file].
  static Future<String> digestOf(File file) async {
    final Digest digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  /// Deletes the packages in [directory] that are not [keep], and any package
  /// older than [maxAge]. Used before a download and after an install.
  static Future<void> cleanUp(
    Directory directory, {
    String? keep,
    Duration maxAge = const Duration(days: 2),
  }) async {
    if (!await directory.exists()) return;
    final DateTime now = DateTime.now();
    await for (final FileSystemEntity entity in directory.list()) {
      if (entity is! File) continue;
      if (keep != null && entity.path.endsWith(keep)) continue;
      try {
        final DateTime changed = (await entity.stat()).modified;
        if (now.difference(changed) < maxAge && keep != null) {
          // A recent download of another architecture may still be in use.
          continue;
        }
        await entity.delete();
      } on FileSystemException {
        // A file another process holds is retried on the next download.
      }
    }
  }
}
