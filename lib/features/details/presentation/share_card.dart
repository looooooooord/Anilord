import 'dart:io';

import 'package:anilord/core/sources/support/cover_placeholder.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Saves the cover alone as the shared picture. Returns null when the cover
/// cannot be read; the caller then shares the message text only.
///
/// The fallback chain matches every other episode/work cover: the given cover,
/// then the wide artwork, then the poster. Known placeholders are skipped. The
/// title, story, episodes and rating travel in the message text, so the picture
/// stays a clean cover.
Future<File?> buildShareCard(
  String? coverUrl, {
  String? wideUrl,
  String? posterUrl,
  String? sourceId,
  String? animeKey,
}) async {
  final CoverPlaceholderDetector detector = CoverPlaceholderDetector.instance;
  final List<String> candidates = <String>[];
  for (final String? raw in <String?>[coverUrl, wideUrl, posterUrl]) {
    final String clean = raw?.trim() ?? '';
    if (clean.isEmpty || candidates.contains(clean)) continue;
    if (detector.isKnownBad(clean, sourceId: sourceId, animeKey: animeKey)) {
      continue;
    }
    candidates.add(clean);
  }
  try {
    for (final String url in candidates) {
      final List<int>? data = await _loadCoverBytes(url);
      if (data == null) continue;
      final String extension = _extensionOf(data);
      if (extension.isEmpty) continue;
      final Directory directory = await getTemporaryDirectory();
      final File file = File(
        '${directory.path}/share-${DateTime.now().millisecondsSinceEpoch}'
        '.$extension',
      );
      await file.writeAsBytes(data, flush: true);
      return file;
    }
    return null;
  } catch (_) {
    return null;
  }
}

/// The picture extension that matches the bytes, or an empty string when the
/// bytes are not a picture the gallery can open.
String _extensionOf(List<int> data) {
  bool startsWith(List<int> header) {
    if (data.length < header.length) return false;
    for (int i = 0; i < header.length; i++) {
      if (data[i] != header[i]) return false;
    }
    return true;
  }

  if (startsWith(<int>[0xFF, 0xD8, 0xFF])) return 'jpg';
  if (startsWith(<int>[0x89, 0x50, 0x4E, 0x47])) return 'png';
  if (startsWith(<int>[0x52, 0x49, 0x46, 0x46]) &&
      data.length > 11 &&
      data[8] == 0x57 &&
      data[9] == 0x45 &&
      data[10] == 0x42 &&
      data[11] == 0x50) {
    return 'webp';
  }
  return '';
}

Future<List<int>?> _loadCoverBytes(String url) async {
  if (url.trim().isEmpty) return null;
  try {
    final Response<List<int>> response = await Dio().get<List<int>>(
      url,
      options: Options(
        responseType: ResponseType.bytes,
        followRedirects: true,
        receiveTimeout: const Duration(seconds: 12),
        headers: <String, String>{'User-Agent': 'Mozilla/5.0'},
      ),
    );
    final List<int>? data = response.data;
    if (data == null || data.isEmpty) return null;
    return data;
  } on Object catch (error, stack) {
    debugPrint('Share cover load failed: $error\n$stack');
    return null;
  }
}
