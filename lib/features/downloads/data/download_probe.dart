import 'dart:async';
import 'dart:math' as math;

import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/stream_resolver.dart';
import 'package:anilord/features/downloads/data/hls_playlist.dart';
import 'package:anilord/features/downloads/data/mp4_duration.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// How sure a value is: read exactly from the source or the stream, estimated
/// from a bitrate, or still unknown.
enum EstimateCertainty { exact, estimated, unknown }

/// Where a value came from, kept so the hidden diagnostics page can explain it.
enum EstimateOrigin {
  episodeField,
  streamHeader,
  containerProbe,
  playlist,
  bitrateDerivation,
  unknown,
}

/// One rendition the source actually publishes, with what it will cost.
@immutable
class ProbedQuality {
  const ProbedQuality({
    required this.height,
    required this.label,
    this.bytes,
    this.approximate = false,
    this.duration,
    this.durationEstimated = false,
    this.sizeOrigin = EstimateOrigin.unknown,
    this.durationOrigin = EstimateOrigin.unknown,
  });

  /// The vertical resolution, `0` when the source names no height.
  final int height;
  final String label;

  /// The expected size, null when the host publishes neither a length nor a
  /// bitrate.
  final int? bytes;

  /// True when the size comes from a bitrate and the length, so it is a close
  /// estimate rather than the exact file size.
  final bool approximate;

  /// The length of this rendition, when it is known per rendition.
  final Duration? duration;

  /// True when the duration was derived rather than read.
  final bool durationEstimated;

  final EstimateOrigin sizeOrigin;
  final EstimateOrigin durationOrigin;

  EstimateCertainty get sizeCertainty => bytes == null
      ? EstimateCertainty.unknown
      : approximate
      ? EstimateCertainty.estimated
      : EstimateCertainty.exact;

  EstimateCertainty get durationCertainty => duration == null
      ? EstimateCertainty.unknown
      : durationEstimated
      ? EstimateCertainty.estimated
      : EstimateCertainty.exact;

  ProbedQuality copyWith({
    int? height,
    String? label,
    int? bytes,
    bool? approximate,
    Duration? duration,
    bool? durationEstimated,
    EstimateOrigin? sizeOrigin,
    EstimateOrigin? durationOrigin,
  }) => ProbedQuality(
    height: height ?? this.height,
    label: label ?? this.label,
    bytes: bytes ?? this.bytes,
    approximate: approximate ?? this.approximate,
    duration: duration ?? this.duration,
    durationEstimated: durationEstimated ?? this.durationEstimated,
    sizeOrigin: sizeOrigin ?? this.sizeOrigin,
    durationOrigin: durationOrigin ?? this.durationOrigin,
  );
}

/// What the download popup shows before anything is queued.
@immutable
class DownloadEstimate {
  const DownloadEstimate({
    required this.qualities,
    this.duration,
    this.durationEstimated = false,
    this.durationOrigin = EstimateOrigin.unknown,
  });

  static const DownloadEstimate empty = DownloadEstimate(
    qualities: <ProbedQuality>[],
  );

  /// Every rendition, highest first, one entry per height.
  final List<ProbedQuality> qualities;

  /// The episode length, from the episode itself or from probing.
  final Duration? duration;
  final bool durationEstimated;
  final EstimateOrigin durationOrigin;

  EstimateCertainty get durationCertainty => duration == null
      ? EstimateCertainty.unknown
      : durationEstimated
      ? EstimateCertainty.estimated
      : EstimateCertainty.exact;

  bool get isEmpty => qualities.isEmpty;

  List<int> get heights => <int>[
    for (final ProbedQuality quality in qualities)
      if (quality.height > 0) quality.height,
  ];

  /// The exact quality only, null when this episode does not publish it.
  ProbedQuality? exact(int height) {
    for (final ProbedQuality quality in qualities) {
      if (quality.height == height) return quality;
    }
    return null;
  }

  /// The exact height, then the nearest lower one, then the nearest above.
  ProbedQuality? pick(int height) {
    if (qualities.isEmpty) return null;
    ProbedQuality? exactQuality;
    ProbedQuality? lower;
    ProbedQuality? higher;
    for (final ProbedQuality quality in qualities) {
      if (quality.height == height) exactQuality = quality;
      if (quality.height < height &&
          (lower == null || quality.height > lower.height)) {
        lower = quality;
      }
      if (quality.height > height &&
          (higher == null || quality.height < higher.height)) {
        higher = quality;
      }
    }
    return exactQuality ?? lower ?? higher ?? qualities.first;
  }

  /// The size the footer adds up; null when nothing is known yet.
  int? get totalBytes {
    int? total;
    for (final ProbedQuality quality in qualities) {
      final int? bytes = quality.bytes;
      if (bytes == null) continue;
      total = (total ?? 0) + bytes;
    }
    return total;
  }

  /// Add-only merge used while a resolution is still running: every height
  /// already shown stays, with its known values refined by the newer snapshot.
  DownloadEstimate mergedWith(DownloadEstimate other) {
    final Map<int, ProbedQuality> byHeight = <int, ProbedQuality>{};
    for (final ProbedQuality quality in qualities) {
      byHeight[quality.height] = quality;
    }
    for (final ProbedQuality incoming in other.qualities) {
      final ProbedQuality? existing = byHeight[incoming.height];
      byHeight[incoming.height] = existing == null
          ? incoming
          : _mergeQuality(existing, incoming);
    }
    final List<ProbedQuality> merged = byHeight.values.toList(growable: false)
      ..sort((ProbedQuality a, ProbedQuality b) => b.height.compareTo(a.height));
    final Duration? chosenDuration = _betterDuration(
      duration,
      durationEstimated,
      other.duration,
      other.durationEstimated,
    );
    final bool exact =
        duration != null && !durationEstimated ||
        other.duration != null && !other.durationEstimated;
    return DownloadEstimate(
      qualities: merged,
      duration: chosenDuration,
      durationEstimated: !exact,
      durationOrigin: duration == other.duration && duration != null
          ? (durationEstimated ? other.durationOrigin : durationOrigin)
          : chosenDuration == duration && duration != null
          ? durationOrigin
          : other.durationOrigin,
    );
  }

  /// A completed resolution is authoritative about which heights exist, so a
  /// rendition it no longer lists disappears; every value it knows wins.
  DownloadEstimate replacedBy(DownloadEstimate complete) {
    final Map<int, ProbedQuality> byHeight = <int, ProbedQuality>{};
    for (final ProbedQuality quality in complete.qualities) {
      byHeight[quality.height] = quality;
    }
    for (final ProbedQuality old in qualities) {
      final ProbedQuality? fresh = byHeight[old.height];
      if (fresh != null) continue;
      // Keep the old entry only when the complete answer failed to carry any
      // rendition at all; an authoritative empty set means nothing resolved.
      if (complete.qualities.isEmpty) byHeight[old.height] = old;
    }
    final List<ProbedQuality> merged = byHeight.values.toList(growable: false)
      ..sort((ProbedQuality a, ProbedQuality b) => b.height.compareTo(a.height));
    return DownloadEstimate(
      qualities: merged,
      duration: complete.duration ?? duration,
      durationEstimated: complete.duration != null
          ? complete.durationEstimated
          : durationEstimated,
      durationOrigin: complete.duration != null
          ? complete.durationOrigin
          : durationOrigin,
    );
  }
}

ProbedQuality _mergeQuality(ProbedQuality a, ProbedQuality b) {
  final bool keepA =
      a.bytes != null &&
      (a.sizeCertainty == EstimateCertainty.exact ||
          b.bytes == null ||
          (b.sizeCertainty == EstimateCertainty.estimated &&
              a.sizeCertainty == EstimateCertainty.estimated &&
              a.bytes! >= b.bytes!));
  final ProbedQuality sizeWinner = a.bytes == null
      ? b
      : b.bytes == null
      ? a
      : keepA
      ? a
      : b;
  final Duration? duration = _betterDuration(
    a.duration,
    a.durationEstimated,
    b.duration,
    b.durationEstimated,
  );
  final bool tieA = a.duration == duration && a.duration != null;
  final bool tieB = b.duration == duration && b.duration != null;
  final bool durationFromA =
      tieA &&
      (a.durationEstimated == b.durationEstimated
          ? !b.durationEstimated || !tieB
          : !a.durationEstimated || !tieB);
  return ProbedQuality(
    height: a.height,
    label: a.label,
    bytes: sizeWinner.bytes,
    approximate: sizeWinner.bytes == null
        ? false
        : sizeWinner.approximate,
    duration: duration,
    durationEstimated: durationFromA
        ? a.durationEstimated
        : duration != null
        ? b.durationEstimated
        : false,
    sizeOrigin: sizeWinner.sizeOrigin,
    durationOrigin: durationFromA
        ? a.durationOrigin
        : duration != null
        ? b.durationOrigin
        : EstimateOrigin.unknown,
  );
}

Duration? _betterDuration(
  Duration? a,
  bool aEstimated,
  Duration? b,
  bool bEstimated,
) {
  if (a == null) return b;
  if (b == null) return a;
  if (aEstimated == bEstimated) return a;
  return aEstimated ? b : a;
}

/// The bitrate a resolution normally uses, in bits per second, when the stream
/// itself does not publish one. Used only for derived values, always marked as
/// estimates.
int nominalBitrateBps(int height) {
  if (height >= 2160) return 18000000;
  if (height >= 1080) return 4500000;
  if (height >= 720) return 2500000;
  if (height >= 480) return 1200000;
  if (height >= 360) return 700000;
  return 500000;
}

/// Size from duration and bitrate, marked as an estimate by the caller.
int deriveBytesForDuration(Duration duration, int bitrateBps) {
  if (duration <= Duration.zero || bitrateBps <= 0) return 0;
  return (bitrateBps / 8 * duration.inMilliseconds / 1000).round();
}

/// Duration from size and bitrate, marked as an estimate by the caller.
Duration deriveDurationForBytes(int bytes, int bitrateBps) {
  if (bytes <= 0 || bitrateBps <= 0) return Duration.zero;
  final double seconds = bytes * 8 / bitrateBps;
  return Duration(milliseconds: (seconds * 1000).round());
}

/// Reads the renditions of an episode and what each one costs, without
/// downloading anything.
///
/// Values come in this order and are combined:
/// 1. source metadata (the episode's own duration field),
/// 2. lightweight stream probing: the resolved `Content-Length` for a plain
///    file, the MP4 container header for the duration, and the HLS playlists
///    for the summed segment length and the variant bandwidth,
/// 3. derivation from the other value with the quality's bitrate.
///
/// Every value carries a certainty flag and its origin. Probing is limited to
/// three stream workers, shares facts per stream with a short TTL and can be
/// cancelled when the popup closes.
class DownloadProbe {
  DownloadProbe({required AnimeRepository repository, Dio? dio})
    : _repository = repository, // ignore: prefer_initializing_formals
      _dio = dio ?? Dio();

  final AnimeRepository _repository;
  final Dio _dio;

  static const Duration _cacheTtl = Duration(minutes: 10);
  static const Duration _factTtl = Duration(minutes: 10);
  static const int _cacheLimit = 60;
  static const int _factLimit = 120;
  static const Duration _timeout = Duration(seconds: 8);
  static const int _workers = 3;

  final Map<String, _CachedEstimate> _cache = <String, _CachedEstimate>{};
  final Map<String, _CachedFacts> _facts = <String, _CachedFacts>{};
  final Map<String, Future<DownloadEstimate>> _inflight =
      <String, Future<DownloadEstimate>>{};

  /// The cached answer for [episode], without any network request.
  DownloadEstimate? peek(Episode episode) {
    final _CachedEstimate? cached = _cache[episode.ref.opaque];
    if (cached == null) return null;
    if (DateTime.now().difference(cached.storedAt) > _cacheTtl) return null;
    return cached.value;
  }

  bool isFresh(Episode episode) {
    final _CachedEstimate? cached = _cache[episode.ref.opaque];
    if (cached == null) return false;
    return DateTime.now().difference(cached.storedAt) < _cacheTtl;
  }

  Future<DownloadEstimate> estimate(
    Episode episode, {
    bool refresh = false,
  }) async {
    final String key = episode.ref.opaque;
    if (!refresh) {
      final _CachedEstimate? cached = _cache[key];
      if (cached != null &&
          DateTime.now().difference(cached.storedAt) < _cacheTtl) {
        return cached.value;
      }
      final Future<DownloadEstimate>? pending = _inflight[key];
      if (pending != null) return pending;
    }
    final Future<DownloadEstimate> work = _build(episode);
    _inflight[key] = work;
    try {
      final DownloadEstimate value = await work;
      if (!value.isEmpty) _store(key, value);
      return value;
    } finally {
      _inflight.remove(key)?.ignore();
    }
  }

  /// Probing with progressive updates. [onPartial] receives a snapshot after
  /// each verified server lands; [cancelToken] aborts the active HTTP probes.
  Future<DownloadEstimate> probe(
    Episode episode, {
    void Function(DownloadEstimate estimate)? onPartial,
    bool refresh = false,
    CancelToken? cancelToken,
  }) async {
    final DownloadEstimate value = await _build(
      episode,
      onPartial: onPartial,
      refresh: refresh,
      cancelToken: cancelToken,
    );
    if (!value.isEmpty) _store(episode.ref.opaque, value);
    return value;
  }

  void clear() {
    _cache.clear();
    _facts.clear();
    _inflight.clear();
  }

  @visibleForTesting
  void seedCache(Episode episode, DownloadEstimate estimate) {
    _store(episode.ref.opaque, estimate);
  }

  Future<DownloadEstimate> _build(
    Episode episode, {
    void Function(DownloadEstimate)? onPartial,
    bool refresh = false,
    CancelToken? cancelToken,
  }) async {
    List<ResolvedServer> servers;
    try {
      servers = await _repository.resolvedServers(
        episode.ref,
        refresh: refresh,
        onUpdate: (List<ResolvedServer> partial, bool done) {
          if (done || onPartial == null || cancelToken?.isCancelled == true) {
            return;
          }
          final DownloadEstimate quick = assembleDownloadEstimate(
            episode: episode,
            servers: partial,
            facts: const <StreamFacts>[],
          );
          if (!quick.isEmpty) onPartial(quick);
        },
      );
    } on Object {
      return DownloadEstimate.empty;
    }
    if (cancelToken?.isCancelled == true) return DownloadEstimate.empty;

    final Map<String, ResolvedStream> unique = <String, ResolvedStream>{};
    for (final ResolvedServer server in servers) {
      for (final ResolvedStream stream in server.streams) {
        if (stream.url.isEmpty) continue;
        unique.putIfAbsent(stream.url, () => stream);
      }
    }
    final List<ResolvedStream> streams = unique.values.toList(growable: false);
    final List<StreamFacts?> facts = List<StreamFacts?>.filled(
      streams.length,
      null,
    );
    int next = 0;
    Future<void> worker() async {
      while (true) {
        if (cancelToken?.isCancelled == true) return;
        final int index = next++;
        if (index >= streams.length) return;
        facts[index] = await _streamFacts(
          streams[index],
          episode,
          cancelToken,
        );
      }
    }

    await Future.wait(<Future<void>>[
      for (int i = 0; i < math.min(_workers, streams.length); i++) worker(),
    ]);
    if (cancelToken?.isCancelled == true) return DownloadEstimate.empty;
    return assembleDownloadEstimate(
      episode: episode,
      servers: servers,
                  facts: <StreamFacts>[
        for (final StreamFacts? fact in facts) ?fact,
      ],
    );
  }

  Future<StreamFacts?> _streamFacts(
    ResolvedStream stream,
    Episode episode,
    CancelToken? cancelToken,
  ) async {
    final String key = stream.url;
    final _CachedFacts? cached = _facts[key];
    if (cached != null &&
        DateTime.now().difference(cached.storedAt) < _factTtl) {
      return cached.value;
    }
    StreamFacts? facts;
    try {
      final bool isHls = stream.isHls || stream.format == VideoFormat.hls;
      if (isHls) {
        facts = await _hlsFacts(stream, cancelToken);
      } else {
        int? bytes = stream.length > 0 ? stream.length : null;
        EstimateOrigin sizeOrigin = bytes == null
            ? EstimateOrigin.unknown
            : EstimateOrigin.streamHeader;
        if (bytes == null) {
          final int? length = await _contentLength(stream, cancelToken);
          if (length != null && length > 0) {
            bytes = length;
            sizeOrigin = EstimateOrigin.streamHeader;
          }
        }
        Duration? duration;
        EstimateOrigin durationOrigin = EstimateOrigin.unknown;
        if (stream.format == VideoFormat.mp4 || stream.url.toLowerCase().contains('.mp4')) {
          final Duration? probed = await probeMp4Duration(
            dio: _dio,
            url: stream.url,
            headers: stream.headers,
            fileLength: bytes ?? 0,
            cancelToken: cancelToken,
            timeout: _timeout,
          );
          if (probed != null) {
            duration = probed;
            durationOrigin = EstimateOrigin.containerProbe;
          }
        }
        facts = StreamFacts(
          height: stream.qualityRank,
          bytes: bytes,
          sizeCertainty: bytes == null
              ? EstimateCertainty.unknown
              : EstimateCertainty.exact,
          sizeOrigin: sizeOrigin,
          duration: duration,
          durationCertainty: duration == null
              ? EstimateCertainty.unknown
              : EstimateCertainty.exact,
          durationOrigin: durationOrigin,
          bandwidth: 0,
        );
      }
    } on Object {
      facts = null;
    }
    if (facts != null) _storeFacts(key, facts);
    return facts;
  }

  Future<int?> _contentLength(ResolvedStream stream, CancelToken? token) async {
    try {
      final Response<void> response = await _dio
          .head<void>(
            stream.url,
            options: Options(
              headers: stream.headers,
              followRedirects: true,
              receiveTimeout: _timeout,
              sendTimeout: _timeout,
              validateStatus: (int? status) => status != null && status < 400,
            ),
            cancelToken: token,
          )
          .timeout(_timeout + const Duration(milliseconds: 200));
      final int? length = int.tryParse(
        response.headers.value(Headers.contentLengthHeader) ?? '',
      );
      return length != null && length > 0 ? length : null;
    } on Object {
      return null;
    }
  }

  Future<StreamFacts?> _hlsFacts(
    ResolvedStream stream,
    CancelToken? token,
  ) async {
    try {
      final Uri source = Uri.parse(stream.url);
      String text = await _text(source, stream.headers, token);
      Uri base = source;
      int height = stream.qualityRank;
      int bandwidth = 0;
      if (text.contains('#EXT-X-STREAM-INF')) {
        final List<HlsVariant> variants = parseHlsVariants(text, source);
        if (variants.isEmpty) return null;
        final HlsVariant? variant = height > 0
            ? _pickVariant(variants, height)
            : pickHlsVariant(variants, 1080);
        if (variant == null) return null;
        base = variant.uri;
        bandwidth = variant.bandwidth;
        if (variant.height > 0) height = variant.height;
        text = await _text(base, stream.headers, token);
      }
      if (height <= 0) return null;
      final Duration duration = _playlistDuration(text);
      if (duration <= Duration.zero) return null;
      int? bytes;
      if (bandwidth > 0) {
        bytes = (bandwidth / 8 * duration.inMilliseconds / 1000).round();
      }
      return StreamFacts(
        height: height,
        bytes: bytes,
        sizeCertainty: bytes == null
            ? EstimateCertainty.unknown
            : EstimateCertainty.estimated,
        sizeOrigin: bytes == null
            ? EstimateOrigin.unknown
            : EstimateOrigin.playlist,
        duration: duration,
        durationCertainty: EstimateCertainty.exact,
        durationOrigin: EstimateOrigin.playlist,
        bandwidth: bandwidth,
      );
    } on Object {
      return null;
    }
  }

  static HlsVariant? _pickVariant(List<HlsVariant> variants, int wanted) {
    for (final HlsVariant variant in variants) {
      if (variant.height == wanted) return variant;
    }
    return pickHlsVariant(variants, wanted);
  }

  /// Sums every `#EXTINF:` value of a media playlist.
  static Duration _playlistDuration(String text) {
    double seconds = 0;
    for (final String raw in text.split('\n')) {
      final String line = raw.trim();
      if (!line.startsWith('#EXTINF:')) continue;
      final String value = line.substring(8).split(',').first.trim();
      seconds += double.tryParse(value) ?? 0;
    }
    return Duration(milliseconds: (seconds * 1000).round());
  }

  Future<String> _text(
    Uri uri,
    Map<String, String> headers,
    CancelToken? token,
  ) async {
    final Response<String> response = await _dio
        .get<String>(
          uri.toString(),
          options: Options(
            responseType: ResponseType.plain,
            headers: headers,
            receiveTimeout: _timeout,
            sendTimeout: _timeout,
            validateStatus: (int? status) => status != null && status < 400,
          ),
          cancelToken: token,
        )
        .timeout(_timeout + const Duration(milliseconds: 200));
    final String? body = response.data;
    if (body == null || !body.contains('#EXTM3U')) {
      throw const FormatException('not a playlist');
    }
    return body;
  }

  void _store(String key, DownloadEstimate value) {
    final DateTime now = DateTime.now();
    _cache.removeWhere(
      (String entryKey, _CachedEstimate entry) =>
          now.difference(entry.storedAt) > _cacheTtl,
    );
    if (_cache.length >= _cacheLimit) _cache.remove(_cache.keys.first);
    _cache[key] = _CachedEstimate(value, now);
  }

  void _storeFacts(String key, StreamFacts value) {
    final DateTime now = DateTime.now();
    _facts.removeWhere(
      (String entryKey, _CachedFacts entry) =>
          now.difference(entry.storedAt) > _factTtl,
    );
    if (_facts.length >= _factLimit) _facts.remove(_facts.keys.first);
    _facts[key] = _CachedFacts(value, now);
  }
}

/// Facts of one stream probe. Public so the estimate assembly can be tested
/// with fixtures and no network.
@immutable
class StreamFacts {
  const StreamFacts({
    required this.height,
    this.bytes,
    required this.sizeCertainty,
    required this.sizeOrigin,
    this.duration,
    required this.durationCertainty,
    required this.durationOrigin,
    this.bandwidth = 0,
  });

  final int height;
  final int? bytes;
  final EstimateCertainty sizeCertainty;
  final EstimateOrigin sizeOrigin;
  final Duration? duration;
  final EstimateCertainty durationCertainty;
  final EstimateOrigin durationOrigin;
  final int bandwidth;
}

@immutable
class StreamProbeFacts {
  const StreamProbeFacts({
    required this.height,
    this.bytes,
    this.sizeCertainty = EstimateCertainty.unknown,
    this.sizeOrigin = EstimateOrigin.unknown,
    this.duration,
    this.durationCertainty = EstimateCertainty.unknown,
    this.durationOrigin = EstimateOrigin.unknown,
    this.bandwidth = 0,
  });

  final int height;
  final int? bytes;
  final EstimateCertainty sizeCertainty;
  final EstimateOrigin sizeOrigin;
  final Duration? duration;
  final EstimateCertainty durationCertainty;
  final EstimateOrigin durationOrigin;
  final int bandwidth;
}

/// Combines the source's episode field, the verified stream metadata and the
/// per-stream probe facts into one estimate. Pure, so every combination of
/// known and unknown values is testable without network.
DownloadEstimate assembleDownloadEstimate({
  required Episode episode,
  required List<ResolvedServer> servers,
  required List<StreamFacts> facts,
}) {
  return assembleDownloadEstimateFromFacts(
    episodeDuration: episode.duration,
    servers: servers,
    facts: <StreamProbeFacts>[
      for (final StreamFacts fact in facts)
        StreamProbeFacts(
          height: fact.height,
          bytes: fact.bytes,
          sizeCertainty: fact.sizeCertainty,
          sizeOrigin: fact.sizeOrigin,
          duration: fact.duration,
          durationCertainty: fact.durationCertainty,
          durationOrigin: fact.durationOrigin,
          bandwidth: fact.bandwidth,
        ),
    ],
  );
}

DownloadEstimate assembleDownloadEstimateFromFacts({
  required Duration? episodeDuration,
  required List<ResolvedServer> servers,
  required List<StreamProbeFacts> facts,
}) {
  Duration? episodeLevel = episodeDuration;
  bool episodeLevelEstimated = false;
  EstimateOrigin episodeLevelOrigin = episodeDuration == null
      ? EstimateOrigin.unknown
      : EstimateOrigin.episodeField;

  final Map<int, StreamProbeFacts> byHeight = <int, StreamProbeFacts>{};
  for (final StreamProbeFacts fact in facts) {
    if (fact.height <= 0) continue;
    final StreamProbeFacts? existing = byHeight[fact.height];
    byHeight[fact.height] = existing == null
        ? fact
        : _combineFacts(existing, fact);
  }

  // Streams that were verified but not probed yet still contribute their
  // known metadata: a plain file's length, or a height with a known duration.
  if (byHeight.isEmpty) {
    for (final ResolvedServer server in servers) {
      for (final ResolvedStream stream in server.streams) {
        final int height = stream.qualityRank;
        if (height <= 0) continue;
        final bool hls = stream.isHls || stream.format == VideoFormat.hls;
        final int? bytes = !hls && stream.length > 0 ? stream.length : null;
        final StreamProbeFacts? existing = byHeight[height];
        final StreamProbeFacts next = StreamProbeFacts(
          height: height,
          bytes: bytes,
          sizeCertainty: bytes == null
              ? EstimateCertainty.unknown
              : EstimateCertainty.exact,
          sizeOrigin: bytes == null
              ? EstimateOrigin.unknown
              : EstimateOrigin.streamHeader,
        );
        byHeight[height] = existing == null
            ? next
            : _combineFacts(existing, next);
      }
    }
  }

  for (final StreamProbeFacts fact in byHeight.values) {
    final Duration? duration = fact.duration;
    if (duration == null) continue;
    final bool exact = fact.durationCertainty == EstimateCertainty.exact;
    if (episodeLevel == null ||
        (exact &&
            (episodeLevelEstimated ||
                episodeLevelOrigin == EstimateOrigin.playlist))) {
      episodeLevel = duration;
      episodeLevelEstimated = !exact;
      episodeLevelOrigin = fact.durationOrigin;
    }
  }

  final List<ProbedQuality> qualities = <ProbedQuality>[];
  for (final StreamProbeFacts fact in byHeight.values) {
    final int height = fact.height;
    final int bitrate = fact.bandwidth > 0
        ? fact.bandwidth
        : nominalBitrateBps(height);
    int? bytes = fact.bytes;
    EstimateCertainty sizeCertainty = fact.sizeCertainty;
    EstimateOrigin sizeOrigin = fact.sizeOrigin;
    if (bytes == null || bytes <= 0) {
      bytes = null;
      sizeCertainty = EstimateCertainty.unknown;
      sizeOrigin = EstimateOrigin.unknown;
    }
    Duration? duration = fact.duration;
    EstimateCertainty durationCertainty = fact.durationCertainty;
    EstimateOrigin durationOrigin = fact.durationOrigin;
    if (duration == null && episodeLevel != null) {
      duration = episodeLevel;
      durationCertainty = episodeLevelEstimated
          ? EstimateCertainty.estimated
          : EstimateCertainty.exact;
      durationOrigin = episodeLevelOrigin;
    }

    // Derivation from the other value.
    if (bytes == null && duration != null && duration > Duration.zero) {
      final int derived = deriveBytesForDuration(duration, bitrate);
      if (derived > 0) {
        bytes = derived;
        sizeCertainty = EstimateCertainty.estimated;
        sizeOrigin = EstimateOrigin.bitrateDerivation;
      }
    }
    if (duration == null && bytes != null && bytes > 0) {
      final Duration derived = deriveDurationForBytes(bytes, bitrate);
      if (derived > Duration.zero) {
        duration = derived;
        durationCertainty = EstimateCertainty.estimated;
        durationOrigin = EstimateOrigin.bitrateDerivation;
      }
    }

    qualities.add(
      ProbedQuality(
        height: height,
        label: '${height}p',
        bytes: bytes,
        approximate: sizeCertainty == EstimateCertainty.estimated,
        duration: duration,
        durationEstimated: durationCertainty == EstimateCertainty.estimated,
        sizeOrigin: sizeOrigin,
        durationOrigin: durationOrigin,
      ),
    );
  }
  qualities.sort((ProbedQuality a, ProbedQuality b) =>
      b.height.compareTo(a.height));

  return DownloadEstimate(
    qualities: qualities,
    duration: episodeLevel,
    durationEstimated: episodeLevelEstimated,
    durationOrigin: episodeLevelOrigin,
  );
}

StreamProbeFacts _combineFacts(StreamProbeFacts a, StreamProbeFacts b) {
  bool pickAForSize() {
    if (a.bytes == null) return false;
    if (b.bytes == null) return true;
    if (a.sizeCertainty != b.sizeCertainty) {
      return a.sizeCertainty == EstimateCertainty.exact;
    }
    return true;
  }

  final bool sizeA = pickAForSize();
  final bool takeAForDuration;
  if (a.duration == null) {
    takeAForDuration = false;
  } else if (b.duration == null) {
    takeAForDuration = true;
  } else if (a.durationCertainty != b.durationCertainty) {
    takeAForDuration = a.durationCertainty == EstimateCertainty.exact;
  } else {
    takeAForDuration = true;
  }
  return StreamProbeFacts(
    height: a.height,
    bytes: sizeA ? a.bytes : b.bytes,
    sizeCertainty: sizeA ? a.sizeCertainty : b.sizeCertainty,
    sizeOrigin: sizeA ? a.sizeOrigin : b.sizeOrigin,
    duration: takeAForDuration ? a.duration : b.duration,
    durationCertainty: takeAForDuration
        ? a.durationCertainty
        : b.durationCertainty,
    durationOrigin: takeAForDuration ? a.durationOrigin : b.durationOrigin,
    bandwidth: math.max(a.bandwidth, b.bandwidth),
  );
}

class _CachedEstimate {
  const _CachedEstimate(this.value, this.storedAt);

  final DownloadEstimate value;
  final DateTime storedAt;
}

class _CachedFacts {
  const _CachedFacts(this.value, this.storedAt);

  final StreamFacts value;
  final DateTime storedAt;
}
