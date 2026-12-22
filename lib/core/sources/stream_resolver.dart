import 'dart:async';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/sources/support/source_http.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// A rendition that was verified to answer like media, not like a page.
///
/// [url] is the final address after every redirect, [headers] carry the
/// referer, origin, user agent and any cookie the host handed out, and
/// [length] / [supportsRanges] let the downloader split the transfer.
@immutable
class ResolvedStream {
  const ResolvedStream({
    required this.url,
    required this.quality,
    required this.format,
    required this.headers,
    this.subtitles = const <VideoSubtitle>[],
    this.contentType = '',
    this.length = 0,
    this.supportsRanges = false,
  });

  final String url;
  final String quality;
  final VideoFormat format;
  final Map<String, String> headers;
  final List<VideoSubtitle> subtitles;
  final String contentType;
  final int length;
  final bool supportsRanges;

  int get qualityRank {
    final String? digits = RegExp(r'\d+').firstMatch(quality)?.group(0);
    return int.tryParse(digits ?? '') ?? 0;
  }

  bool get isHls =>
      format == VideoFormat.hls || url.toLowerCase().contains('.m3u8');

  VideoStream toVideoStream() => VideoStream(
    url: url,
    quality: quality,
    format: format,
    headers: headers,
    subtitles: subtitles,
  );

  ResolvedStream withHeaders(Map<String, String> updated) => ResolvedStream(
    url: url,
    quality: quality,
    format: format,
    headers: updated,
    subtitles: subtitles,
    contentType: contentType,
    length: length,
    supportsRanges: supportsRanges,
  );
}

/// One mirror whose renditions all passed the probe, ordered best first.
@immutable
class ResolvedServer {
  const ResolvedServer({required this.streams});

  final List<ResolvedStream> streams;

  bool get isEmpty => streams.isEmpty;

  ResolvedStream? get best {
    if (streams.isEmpty) return null;
    return streams.reduce(
      (ResolvedStream a, ResolvedStream b) =>
          b.qualityRank > a.qualityRank ? b : a,
    );
  }

  VideoServer toVideoServer() => VideoServer(
    streams: <VideoStream>[for (final s in streams) s.toVideoStream()],
  );
}

/// The one place streams are resolved, probed and cached.
///
/// Both the player and the downloader call [resolve], so a rendition that
/// plays is exactly the rendition that downloads. Every candidate is followed
/// to its final address and probed with a tiny ranged request; the ones that
/// do not answer as media are dropped instead of being handed to the player.
class StreamResolver {
  StreamResolver({
    required Future<List<VideoServer>> Function(EpisodeRef) load,
    Dio? dio,
  }) : _load = load, // ignore: prefer_initializing_formals
       _dio = dio ?? SourceHttp.mediaClient();

  final Future<List<VideoServer>> Function(EpisodeRef) _load;
  final Dio _dio;

  static const Duration _cacheTtl = Duration(minutes: 4);
  static const Duration _probeTimeout = Duration(seconds: 3);
  static const int _streamsPerServer = 4;
  static const int _serversLimit = 6;
  static const int _cacheLimit = 24;

  /// After the first mirror answers, the others get this short window to
  /// answer too. Without it the player waits for the slowest mirror.
  static const Duration _firstAnswerGrace = Duration(milliseconds: 700);

  final Map<String, _CachedServers> _cache = <String, _CachedServers>{};
  final Map<String, Future<List<ResolvedServer>>> _inflight =
      <String, Future<List<ResolvedServer>>>{};

  /// Resolves and probes every server of [ref].
  ///
  /// [refresh] bypasses the short cache after a signed URL expired. Concurrent
  /// callers share one probe pass, and the answer is cached for a few minutes.
  Future<List<ResolvedServer>> resolve(EpisodeRef ref, {bool refresh = false}) {
    final String key = ref.opaque;
    if (!refresh) {
      final _CachedServers? cached = _cache[key];
      if (cached != null &&
          DateTime.now().difference(cached.storedAt) < _cacheTtl) {
        return Future<List<ResolvedServer>>.value(cached.servers);
      }
      final Future<List<ResolvedServer>>? pending = _inflight[key];
      if (pending != null) return pending;
    }

    // The builder answers as soon as one mirror is verified and keeps probing
    // the rest; it caches the early answer and the complete one itself.
    final Future<List<ResolvedServer>> work = _build(ref, key);
    _inflight[key] = work;
    return work.whenComplete(() => _inflight.remove(key));
  }

  /// Drops every cached answer, used when the sources change.
  void clear() {
    _cache.clear();
    _inflight.clear();
  }

  Future<List<ResolvedServer>> _build(EpisodeRef ref, String key) async {
    List<VideoServer> servers;
    try {
      servers = await _load(ref);
    } on Object catch (error) {
      _log('servers', error);
      return const <ResolvedServer>[];
    }

    final List<VideoServer> limited = servers
        .where((VideoServer server) => !server.isEmpty)
        .take(_serversLimit)
        .toList(growable: false);
    if (limited.isEmpty) return const <ResolvedServer>[];

    final List<ResolvedServer?> slots = List<ResolvedServer?>.filled(
      limited.length,
      null,
    );
    final Completer<List<ResolvedServer>> answer =
        Completer<List<ResolvedServer>>();
    int remaining = limited.length;
    Timer? grace;

    List<ResolvedServer> ready() => <ResolvedServer>[
      for (final ResolvedServer? server in slots)
        if (server != null && !server.isEmpty) server,
    ];

    void settle() {
      if (answer.isCompleted) return;
      final List<ResolvedServer> now = ready();
      if (now.isEmpty) return;
      grace ??= Timer(_firstAnswerGrace, () {
        if (answer.isCompleted) return;
        final List<ResolvedServer> early = ready();
        if (early.isNotEmpty) {
          _store(key, early);
          answer.complete(early);
        }
      });
    }

    for (int index = 0; index < limited.length; index++) {
      final int slot = index;
      unawaited(
        _resolveServer(limited[index])
            .then((ResolvedServer server) => slots[slot] = server)
            .catchError((Object error) {
              _log('server', error);
              return const ResolvedServer(streams: <ResolvedStream>[]);
            })
            .whenComplete(() {
              remaining--;
              if (remaining > 0) {
                settle();
                return;
              }
              grace?.cancel();
              final List<ResolvedServer> full = ready();
              if (full.isNotEmpty) _store(key, full);
              if (!answer.isCompleted) answer.complete(full);
            }),
      );
    }
    return answer.future;
  }

  Future<ResolvedServer> _resolveServer(VideoServer server) async {
    final List<VideoStream> ordered = <VideoStream>[...server.streams]
      ..sort(
        (VideoStream a, VideoStream b) =>
            b.qualityRank.compareTo(a.qualityRank),
      );

    final List<ResolvedStream?> probes = await Future.wait(
      ordered.take(_streamsPerServer).map(_probe),
    );
    return ResolvedServer(
      streams: <ResolvedStream>[
        for (final ResolvedStream? stream in probes) ?stream,
      ],
    );
  }

  /// Confirms [stream] is a final media address and captures its headers,
  /// length and range support. Returns null when the host answers with a page,
  /// an error, or nothing at all.
  Future<ResolvedStream?> _probe(VideoStream stream) async {
    // A playlist rarely answers HEAD, so it is asked with a one-byte range
    // only; a plain file is asked with HEAD first and the range second. Two
    // timeouts in a row are what made servers feel slow to appear.
    if (stream.url.isEmpty) return null;
    final Uri uri = Uri.tryParse(stream.url) ?? Uri();
    if (!uri.hasScheme || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }
    final Map<String, String> headers = <String, String>{
      ...stream.headers,
      if (!_hasHeader(stream.headers, 'User-Agent'))
        'User-Agent': kSourceUserAgent,
      if (!_hasHeader(stream.headers, 'Accept'))
        'Accept':
            'video/*,application/vnd.apple.mpegurl,application/x-mpegURL,'
            'application/dash+xml,application/octet-stream,*/*',
    };

    final bool playlist = _looksLikePlaylist(stream.url);
    if (!playlist) {
      final Response<void>? head = await _head(stream.url, headers);
      if (head != null && _isMedia(head, stream.url)) {
        return _describe(head, stream);
      }
    }

    final Response<void>? ranged = await _ranged(stream.url, headers);
    if (ranged != null && _isMedia(ranged, stream.url)) {
      return _describe(ranged, stream);
    }
    return null;
  }

  static bool _looksLikePlaylist(String url) {
    final String lower = url.toLowerCase();
    return lower.contains('.m3u8') || lower.contains('.mpd');
  }

  Future<Response<void>?> _head(String url, Map<String, String> headers) async {
    try {
      return await _dio
          .head<void>(
            url,
            options: Options(
              headers: headers,
              followRedirects: true,
              maxRedirects: 6,
              receiveTimeout: _probeTimeout,
              sendTimeout: _probeTimeout,
              validateStatus: (int? status) => status != null && status < 600,
            ),
          )
          .timeout(_probeTimeout + const Duration(seconds: 1));
    } on Object catch (error) {
      _log('head', error);
      return null;
    }
  }

  /// Some hosts answer HEAD with 403/405; a one-byte ranged GET then proves
  /// the address without downloading the file.
  Future<Response<void>?> _ranged(
    String url,
    Map<String, String> headers,
  ) async {
    try {
      return await _dio
          .get<void>(
            url,
            options: Options(
              headers: <String, String>{...headers, 'Range': 'bytes=0-1'},
              followRedirects: true,
              maxRedirects: 6,
              responseType: ResponseType.stream,
              receiveTimeout: _probeTimeout,
              sendTimeout: _probeTimeout,
              validateStatus: (int? status) => status != null && status < 600,
            ),
          )
          .timeout(_probeTimeout + const Duration(seconds: 1));
    } on Object catch (error) {
      _log('range', error);
      return null;
    }
  }

  bool _isMedia(Response<void> response, String url) {
    final int status = response.statusCode ?? 0;
    if (status != 200 && status != 206) return false;

    final String type = _contentType(response);
    if (type.startsWith('text/html') || type.startsWith('application/json')) {
      return false;
    }
    if (type.startsWith('video/') ||
        type.contains('mpegurl') ||
        type == 'application/dash+xml' ||
        type == 'application/octet-stream' ||
        type == 'binary/octet-stream' ||
        type == 'text/plain' ||
        type == 'application/mp4') {
      return true;
    }
    if (type.isEmpty) {
      final String lower =
          (response.realUri.toString().isEmpty
                  ? url
                  : response.realUri.toString())
              .toLowerCase();
      return lower.contains('.mp4') ||
          lower.contains('.m4v') ||
          lower.contains('.m3u8') ||
          lower.contains('.mpd') ||
          lower.contains('.ts') ||
          lower.contains('.mkv') ||
          lower.contains('.webm');
    }
    return false;
  }

  ResolvedStream _describe(Response<void> response, VideoStream stream) {
    final String finalUrl = response.realUri.toString().isEmpty
        ? stream.url
        : response.realUri.toString();
    final String type = _contentType(response);
    final int length =
        int.tryParse(
          response.headers.value(Headers.contentLengthHeader) ?? '',
        ) ??
        0;
    final String? ranges = response.headers.value('accept-ranges');
    final bool supportsRanges =
        (ranges?.toLowerCase().contains('bytes') ?? false) ||
        response.statusCode == 206;

    final Map<String, String> headers = <String, String>{...stream.headers};
    final String? cookies = _cookies(response);
    if (cookies != null && cookies.isNotEmpty) {
      final String? existing = _headerValue(headers, 'Cookie');
      headers[_headerName(headers, 'Cookie') ??
          'Cookie'] = existing == null || existing.isEmpty
          ? cookies
          : '$existing; $cookies';
    }
    headers.putIfAbsent('User-Agent', () => kSourceUserAgent);

    final VideoFormat format = _formatFor(finalUrl, type, stream.format);
    return ResolvedStream(
      url: finalUrl,
      quality: stream.quality,
      format: format,
      headers: Map<String, String>.unmodifiable(headers),
      subtitles: <VideoSubtitle>[
        for (final VideoSubtitle subtitle in stream.subtitles)
          VideoSubtitle(url: subtitle.url, language: subtitle.language),
      ],
      contentType: type,
      length: length,
      supportsRanges: supportsRanges,
    );
  }

  static VideoFormat _formatFor(
    String url,
    String contentType,
    VideoFormat fallback,
  ) {
    final String lower = url.toLowerCase();
    if (contentType.contains('mpegurl') || lower.contains('.m3u8')) {
      return VideoFormat.hls;
    }
    if (contentType == 'application/dash+xml' || lower.contains('.mpd')) {
      return VideoFormat.dash;
    }
    if (lower.contains('.mp4') || lower.contains('.m4v')) {
      return VideoFormat.mp4;
    }
    return fallback;
  }

  static String _contentType(Response<void> response) {
    final String raw = response.headers.value(Headers.contentTypeHeader) ?? '';
    return raw.split(';').first.trim().toLowerCase();
  }

  static String? _cookies(Response<void> response) {
    final List<String>? raw = response.headers.map['set-cookie'];
    if (raw == null || raw.isEmpty) return null;
    final List<String> pairs = <String>[];
    for (final String line in raw) {
      final String pair = line.split(';').first.trim();
      if (pair.contains('=')) pairs.add(pair);
    }
    if (pairs.isEmpty) return null;
    return pairs.join('; ');
  }

  static bool _hasHeader(Map<String, String> headers, String name) =>
      _headerName(headers, name) != null;

  static String? _headerName(Map<String, String> headers, String name) {
    final String lower = name.toLowerCase();
    for (final String key in headers.keys) {
      if (key.toLowerCase() == lower) return key;
    }
    return null;
  }

  static String? _headerValue(Map<String, String> headers, String name) {
    final String? key = _headerName(headers, name);
    return key == null ? null : headers[key];
  }

  void _store(String key, List<ResolvedServer> servers) {
    final DateTime now = DateTime.now();
    _cache.removeWhere(
      (String entryKey, _CachedServers value) =>
          now.difference(value.storedAt) > _cacheTtl,
    );
    if (_cache.length >= _cacheLimit) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = _CachedServers(servers, now);
  }

  static void _log(String step, Object error) {
    if (!kDebugMode) return;
    debugPrint('[resolver:$step] ${error.runtimeType}');
  }
}

class _CachedServers {
  const _CachedServers(this.servers, this.storedAt);

  final List<ResolvedServer> servers;
  final DateTime storedAt;
}
