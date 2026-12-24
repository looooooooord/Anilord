import 'dart:convert';

import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/sources/support/source_http.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' as html;

/// Resolves the mirror links published by the catalogues into media streams.
///
/// Every step is kept exactly as the original catalogue performs it: album
/// pages are read to pick their largest file, file pages are fetched to read
/// the short-lived download ticket, and HLS masters are read to publish each
/// rendition instead of a single opaque link.
class VideoExtraction {
  VideoExtraction(this._dio);

  final Dio _dio;

  /// Reads a PixelDrain link: a single file, a direct API link, or an album
  /// page whose largest file is chosen.
  Future<VideoStream?> pixelDrain(String url, {String? quality}) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final segments = uri.pathSegments;
    if (segments.length < 2) return null;

    try {
      switch (segments.first) {
        case 'u':
          return _stream(
            'https://pixeldrain.com/api/file/${segments[1]}',
            quality: quality,
          );
        case 'api':
          if (segments.length >= 3 && segments[1] == 'file') {
            return _stream(url, quality: quality);
          }
          return null;
        case 'l':
          final response = await _dio.get<Map<String, dynamic>>(
            'https://pixeldrain.com/api/list/${segments[1]}',
            options: Options(
                            responseType: ResponseType.json,
            ),
          );
          final files = response.data?['files'];
          if (files is! List || files.isEmpty) return null;
          final entries = files.whereType<Map<String, dynamic>>().toList()
            ..sort(
              (a, b) => ((b['size'] as num?) ?? 0).compareTo(
                (a['size'] as num?) ?? 0,
              ),
            );
          final id = entries.first['id'];
          if (id is! String || id.isEmpty) return null;
          return _stream(
            'https://pixeldrain.com/api/file/$id',
            quality: quality,
          );
        default:
          return null;
      }
    } on Object catch (error) {
      _log('pixel-drain', error);
      return null;
    }
  }

  /// Reads a MediaFire file page and returns its direct download link.
  ///
  /// The page advertises a short-lived ticket inside the download button;
  /// requesting it lands on the page that carries the real media URL.
  Future<VideoStream?> mediaFire(String url, {String? quality}) async {
    try {
      var page = await _mediaFirePage(url);
      if (page.isEmpty) return null;

      var resolved = _mediaFireDownloadUrl(page);
      if (resolved == null) {
        final ticket = _mediaFireTicket(page);
        if (ticket != null && ticket != url) {
          page = await _mediaFirePage(ticket);
          resolved = _mediaFireDownloadUrl(page);
        }
      }
      if (resolved == null || !resolved.startsWith('http')) return null;
      return _stream(
        resolved,
        quality: quality,
        headers: const <String, String>{
          'Referer': 'https://www.mediafire.com/',
        },
      );
    } on Object catch (error) {
      _log('media-fire', error);
      return null;
    }
  }

  /// Expands an HLS master playlist into one stream per rendition.
  ///
  /// A media playlist (no `#EXT-X-STREAM-INF`) or a failed request returns an
  /// empty list and the caller keeps the original link.
  Future<List<VideoStream>> hlsLadder(
    String url, {
    Map<String, String> headers = const <String, String>{},
    String? quality,
  }) async {
    if (!url.contains('.m3u8')) return const <VideoStream>[];
    try {
      final response = await _dio.get<String>(
        url,
        options: Options(
                    responseType: ResponseType.plain,
          headers: <String, String>{
            ...headers,
            'Accept':
                'application/vnd.apple.mpegurl, application/x-mpegURL, */*',
          },
        ),
      );
      final text = response.data;
      if (response.statusCode != 200 ||
          text == null ||
          !text.contains('#EXT-X-STREAM-INF')) {
        return const <VideoStream>[];
      }
      final base = Uri.tryParse(url);
      if (base == null) return const <VideoStream>[];

      final variants = <VideoStream>[];
      String? pending;
      for (final rawLine in text.split('\n')) {
        final line = rawLine.trim();
        if (line.isEmpty) continue;
        if (line.startsWith('#EXT-X-STREAM-INF')) {
          pending = hlsQualityLabel(line);
        } else if (!line.startsWith('#') && pending != null) {
          variants.add(
            _stream(
              base.resolve(line).toString(),
              quality: pending,
              fallbackQuality: quality,
              headers: headers,
            ),
          );
          pending = null;
        }
      }
      return variants;
    } on Object catch (error) {
      _log('hls', error);
      return const <VideoStream>[];
    }
  }

  /// Wraps a plain link with the headers its host requires. The referer is
  /// the link's own site, so a host check passes.
  VideoStream direct(String url, {String? quality}) {
    final Uri? uri = Uri.tryParse(url);
    final String origin = uri == null || uri.host.isEmpty
        ? ''
        : '${uri.scheme}://${uri.host}/';
    return _stream(
      url,
      quality: quality,
      headers: origin.isEmpty
          ? const <String, String>{}
          : <String, String>{'Referer': origin},
    );
  }

  Future<String> _mediaFirePage(String url) async {
    final response = await _dio.get<String>(
      url,
      options: Options(
                responseType: ResponseType.plain,
        headers: const <String, String>{
          'User-Agent': kSourceUserAgent,
          'Referer': 'https://www.mediafire.com/',
        },
      ),
    );
    return response.data ?? '';
  }

  /// Reads the download target of a MediaFire page.
  ///
  /// The document is parsed first; the original pattern matching is kept as a
  /// fallback for pages that do not parse into a full document.
  String? _mediaFireDownloadUrl(String page) {
    if (page.isEmpty) return null;
    if (page.contains('<')) {
      final document = html.parse(page);
      final direct = document
          .querySelector('a[href^="https://download"]')
          ?.attributes['href'];
      final button = document
          .querySelector('#downloadButton')
          ?.attributes['href'];
      final href = direct ?? button;
      if (href != null && href.isNotEmpty) return _unescape(href);
    }
    final direct = RegExp(r'href="(https://download[^"]+)"').firstMatch(page);
    final button = RegExp(r'id="downloadButton"[^>]*?href="([^"]+)"')
        .firstMatch(page);
    final href = direct?.group(1) ?? button?.group(1);
    if (href == null || href.isEmpty) return null;
    return _unescape(href);
  }

  /// Reads the href of the download button, which may be protocol-relative.
  String? _mediaFireTicket(String page) {
    final marker = page.indexOf('id="downloadButton"');
    if (marker < 0) return null;
    final window = page.substring(marker > 1600 ? marker - 1600 : 0, marker);
    final matches = RegExp(r'href="([^"]+)"').allMatches(window).toList();
    if (matches.isEmpty) return null;
    final href = _unescape(matches.last.group(1)!);
    if (href.startsWith('//')) return 'https:$href';
    if (href.startsWith('/')) return 'https://www.mediafire.com$href';
    return href.startsWith('http') ? href : null;
  }

  static String _unescape(String value) =>
      value.replaceAll('&amp;', '&').replaceAll(r'\/', '/');

  static VideoStream _stream(
    String url, {
    String? quality,
    String? fallbackQuality,
    Map<String, String> headers = const <String, String>{},
  }) {
    return VideoStream(
      url: url,
      quality: (quality == null || quality.trim().isEmpty)
          ? (fallbackQuality ?? 'auto')
          : quality,
      format: VideoFormat.fromUrl(url),
      headers: headers,
    );
  }

  static void _log(String step, Object error) {
    if (!kDebugMode) return;
    debugPrint('[extractor:$step] ${error.runtimeType}');
  }
}

/// Reads the quality label published by one HLS rendition.
String hlsQualityLabel(String tag) {
  final name = RegExp(r'NAME="([^"]+)"').firstMatch(tag)?.group(1);
  if (name != null && name.trim().isNotEmpty) return name.trim();
  final height = RegExp(r'RESOLUTION=\d+x(\d+)').firstMatch(tag)?.group(1);
  if (height != null) return '${height}p';
  return 'HD';
}

/// Decodes a percent-encoded payload published by a catalogue envelope.
Object? decodePercentEncoded(String body) => Uri.decodeComponent(body);

/// Encodes headers into a stable, cacheable map form.
Map<String, String> copyHeaders(Map<String, String> headers) =>
    Map<String, String>.unmodifiable(
      (jsonDecode(jsonEncode(headers)) as Map<String, dynamic>)
          .cast<String, String>(),
    );
