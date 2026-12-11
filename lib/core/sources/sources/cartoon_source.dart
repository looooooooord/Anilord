import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/sources/anime_source.dart';
import 'package:anilord/core/sources/failures/anime_failure.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/sources/sources/cartoon_crypto.dart';
import 'package:anilord/core/sources/support/arabic_text.dart';
import 'package:anilord/core/sources/support/episode_number.dart';
import 'package:anilord/core/sources/support/json_x.dart';
import 'package:anilord/core/sources/support/search_match.dart';

/// The two public cartoon catalogues published by the site.
enum CartoonCatalogue {
  /// «سبيستون غو» — the Spacetoon Go library.
  spaceToonGo(slug: 'sp', label: 'سبيستون غو', prefix: 'csp'),

  /// «كرتون أيام زمان» — classic cartoons.
  classic(slug: 'tg', label: 'كرتون أيام زمان', prefix: 'ctg');

  const CartoonCatalogue({
    required this.slug,
    required this.label,
    required this.prefix,
  });

  /// Path segment used by the endpoints and by the stored identifier.
  final String slug;

  /// User-facing catalogue name; only read in debug logs.
  final String label;

  /// Prefix that marks identifiers owned by this catalogue.
  final String prefix;
}

/// One public cartoon catalogue behind the unified contract.
///
/// The endpoints answer with an encrypted JSON envelope and serve HLS
/// streams. Two instances exist, one per public catalogue, so each behaves
/// as an independent catalogue in the app.
class CartoonSource implements AnimeSource {
  CartoonSource(
    this._dio, {
    required this.catalogue,
    List<String> bases = defaultBases,
    Map<String, String> headers = const <String, String>{},
  }) : _bases = bases.isEmpty ? defaultBases : List<String>.of(bases),
       _headers = Map<String, String>.unmodifiable(headers);

  /// Hosts used when the remote configuration does not name any.
  static const List<String> defaultBases = <String>[
    'https://cartoony.net',
    'https://carateen.tv',
  ];

  static const int _pageSize = 24;

  final Dio _dio;
  final CartoonCatalogue catalogue;

  /// Host order: the configured base first, then its mirrors. The host that
  /// answered last is moved to the front for every following request.
  final List<String> _bases;
  final Map<String, String> _headers;

  List<Map<String, dynamic>>? _shows;
  Future<List<Map<String, dynamic>>>? _pending;
  final Map<String, String> _qualities = <String, String>{};

  /// Host that answered the last request; its referer is required by the
  /// stream host before it serves playlists or segments.
  late String _lastBase = _bases.first;

  @override
  String get id => 'cartoon-${catalogue.slug}';

  /// Source name, debug logs only.
  String get label => catalogue.label;

  @override
  FilterCapabilities get filterCapabilities => const FilterCapabilities.none();

  String _encodeId(int showId) => '${catalogue.prefix}:$showId';

  int? _showIdOf(String id) {
    if (!id.startsWith('${catalogue.prefix}:')) return null;
    return int.tryParse(id.substring(catalogue.prefix.length + 1));
  }

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) async {
    if (catalogue != CartoonCatalogue.spaceToonGo || page > 0) {
      return const PagedResult.empty();
    }
    final raw = await _request('/api/sp/recentEpisodes');
    if (raw is! List) return const PagedResult.empty();
    final items = <LatestEpisode>[];
    for (final item in raw.whereType<Map>()) {
      final map = item.cast<String, dynamic>();
      final showId = map.integer('tv_series_id');
      final title = map.str('name');
      if (showId == null || title == null) continue;
      final episodeId = map.integer('id')?.toString() ?? '';
      final animeId = _encodeId(showId);
      items.add(
        LatestEpisode(
          animeRef: AnimeRef(sourceId: id, key: animeId),
          animeTitle: title,
          episodeRef: EpisodeRef(
            sourceId: id,
            animeKey: animeId,
            key: episodeId,
          ),
          episodeNumber: resolveEpisodeNumber(
            declared: map.integer('number'),
            title: map.str('pref') ?? map.str('title'),
            key: episodeId,
            fallbackIndex: items.length + 1,
          ),
          coverUrl: map.str('cover_full_path') ?? '',
          releasedAt: DateTime.tryParse(
            map.str('created_at') ??
                map.str('publish_date') ??
                map.str('date') ??
                '',
          ),
        ),
      );
    }
    return PagedResult(items: items, hasNextPage: false);
  }

  @override
  Future<PagedResult<AnimeSummary>> getFeatured(int page) async {
    final shows = await _catalogue();
    final sorted = [...shows]
      ..sort(
        (a, b) => (b.integer('views') ?? 0).compareTo(a.integer('views') ?? 0),
      );
    return _page(sorted, page);
  }

  @override
  Future<PagedResult<AnimeSummary>> search(
    String query,
    AnimeFilters filters,
    int page,
  ) async {
    final shows = await _catalogue();
    final trimmed = query.trim();

    // The catalogue's whole listing is the index: every show is compared with
    // the folded query, so a typo, a partial word or another word order still
    // finds it. Nothing is capped; paging walks the full match list.
    // Matching and ranking the whole listing is CPU work: on a large index it
    // runs in a background isolate, so typing never stutters the field.
    final List<int> order = await _orderedIndexes(shows, trimmed);
    final List<Map<String, dynamic>> matched = <Map<String, dynamic>>[
      for (final int index in order) shows[index],
    ];
    if (trimmed.isNotEmpty) {
      return _page(_sortShows(matched, filters.sort), page);
    }

    if (filters.isActive) {
      final summaries = matched
          .map(_mapShow)
          .where((summary) => filters.matches(summary, filterCapabilities))
          .toList(growable: false);
      return _pageSummaries(_sortSummaries(summaries, filters.sort), page);
    }

    return _page(_sortShows(matched, filters.sort), page);
  }

  @override
  Future<AnimeDetails> getDetails(AnimeRef ref) async {
    final showId = _showIdOf(ref.key);
    if (showId == null) throw const NotFoundFailure();
    final shows = await _catalogue();
    for (final show in shows) {
      if (show.integer('id') != showId) continue;
      final summary = _mapShow(show);
      final related = <AnimeSummary>[];
      final key = seriesGroupKey(summary.title);
      if (key.isNotEmpty) {
        for (final other in shows) {
          if (other.integer('id') == showId) continue;
          final candidate = _mapShow(other);
          if (seriesGroupKey(candidate.title) != key) continue;
          related.add(candidate);
          if (related.length >= 10) break;
        }
      }
      return AnimeDetails(
        summary: summary,
        synopsis: cleanHtml(
          show.str(
            catalogue == CartoonCatalogue.spaceToonGo ? 'pref' : 'description',
          ),
        ),
        season: seasonLabelFromTitle(summary.title),
        totalEpisodes: catalogue == CartoonCatalogue.spaceToonGo
            ? show.integer('ep_count')
            : show.integer('episodes_count'),
        related: related,
      );
    }
    throw const NotFoundFailure();
  }

  @override
  Future<List<Episode>> getEpisodes(AnimeRef ref) async {
    final showId = _showIdOf(ref.key);
    if (showId == null) return const [];
    final path = catalogue == CartoonCatalogue.spaceToonGo
        ? '/api/sp/episodes?id=$showId'
        : '/api/episodes?id=$showId';
    final raw = await _request(path);
    if (raw is! List) return const [];

    final episodes = <Episode>[];
    for (final item in raw.whereType<Map>()) {
      final map = item.cast<String, dynamic>();
      final episodeId = map.str('id');
      if (episodeId == null) continue;
      final season = map.str('season');
      final rawTitle = catalogue == CartoonCatalogue.spaceToonGo
          ? map.str('pref')
          : map.str('title');
      final title = season != null && rawTitle != null
          ? '$season · $rawTitle'
          : rawTitle;
      final thumbnail = catalogue == CartoonCatalogue.spaceToonGo
          ? map.str('cover_full_path')
          : _asset(map.str('thumbnail'), 'thumbnails');
      episodes.add(
        Episode(
          ref: EpisodeRef(
            sourceId: id,
            animeKey: ref.key,
            animePath: ref.path,
            key: episodeId,
          ),
          number: resolveEpisodeNumber(
            declared: catalogue == CartoonCatalogue.spaceToonGo
                ? map.integer('number')
                : map.integer('order_id'),
            title: rawTitle,
            key: episodeId,
            fallbackIndex: episodes.length + 1,
          ),
          title: title,
          thumbnailUrl:
              thumbnail ??
              _asset(map.str('thumb'), 'thumbnails') ??
              map.str('cover_full_path'),
          releasedAt: DateTime.tryParse(
            map.str('created_at') ??
                map.str('publish_date') ??
                map.str('date') ??
                '',
          ),
        ),
      );
    }
    episodes.sort((a, b) {
      final byNumber = a.number.compareTo(b.number);
      if (byNumber != 0) return byNumber;
      return a.ref.key.compareTo(b.ref.key);
    });
    return episodes;
  }

  @override
  Future<List<VideoServer>> getServers(EpisodeRef ref) async {
    final showId = _showIdOf(ref.animeKey);
    if (showId == null) throw const NoServersFailure();

    final Object? payload;
    if (catalogue == CartoonCatalogue.spaceToonGo) {
      payload = await _request(
        '/api/sp/episode/link',
        body: <String, dynamic>{'episodeId': ref.key},
      );
    } else {
      payload = await _request(
        '/api/episode?episodeId=${Uri.encodeComponent(ref.key)}'
        '&showId=$showId',
      );
    }
    if (payload is! Map) throw const NoServersFailure();
    final map = payload.cast<String, dynamic>();
    final link = map.str('link') ?? map.str('streamUrl');
    if (link == null || !link.startsWith('http')) {
      throw const NoServersFailure();
    }

    final headers = <String, String>{
      ..._headers,
      'Referer': '$_lastBase/',
      'Origin': _lastBase,
      'Accept': 'application/vnd.apple.mpegurl, application/x-mpegURL, */*',
    };
    if (link.contains('.m3u8')) {
      final variants = await _playlistVariants(link);
      if (variants.isNotEmpty) {
        final streams = <VideoStream>[
          for (final variant in variants)
            VideoStream(
              url: variant.url,
              quality: variant.quality,
              format: VideoFormat.hls,
              headers: headers,
            ),
        ]..sort((a, b) => b.qualityRank.compareTo(a.qualityRank));
        return <VideoServer>[
          for (final stream in streams)
            VideoServer(streams: <VideoStream>[stream]),
        ];
      }
    }

    return <VideoServer>[
      VideoServer(
        streams: <VideoStream>[
          VideoStream(
            url: link,
            quality: _qualityForId(showId),
            format: VideoFormat.hls,
            headers: headers,
          ),
        ],
      ),
    ];
  }

  /// Reads the quality ladder published by the stream host.
  Future<List<({String quality, String url})>> _playlistVariants(
    String playlistUrl,
  ) async {
    try {
      final response = await _dio.get<String>(
        playlistUrl,
        options: Options(
          responseType: ResponseType.plain,
          headers: <String, String>{
            ..._headers,
            'Referer': '$_lastBase/',
            'Accept': '*/*',
          },
        ),
      );
      final text = response.data;
      if (response.statusCode != 200 ||
          text == null ||
          !text.contains('#EXT-X-STREAM-INF')) {
        return const <({String quality, String url})>[];
      }
      final base = Uri.tryParse(playlistUrl);
      if (base == null) return const <({String quality, String url})>[];

      final variants = <({String quality, String url})>[];
      String? pending;
      for (final rawLine in text.split('\n')) {
        final line = rawLine.trim();
        if (line.isEmpty) continue;
        if (line.startsWith('#EXT-X-STREAM-INF')) {
          pending = _qualityLabel(line);
        } else if (!line.startsWith('#') && pending != null) {
          variants.add((quality: pending, url: base.resolve(line).toString()));
          pending = null;
        }
      }
      return variants;
    } on Object catch (error) {
      _log('ladder', error);
      return const <({String quality, String url})>[];
    }
  }

  String _qualityLabel(String tag) {
    final name = RegExp(r'NAME="([^"]+)"').firstMatch(tag)?.group(1);
    if (name != null && name.trim().isNotEmpty) return name.trim();
    final height = RegExp(r'RESOLUTION=\d+x(\d+)').firstMatch(tag)?.group(1);
    if (height != null) return '${height}p';
    return 'HD';
  }

  Future<List<Map<String, dynamic>>> _catalogue() {
    final cached = _shows;
    if (cached != null) return Future<List<Map<String, dynamic>>>.value(cached);
    final pending = _pending;
    if (pending != null) return pending;

    final future = _loadCatalogueCached();
    _pending = future;
    return future
        .then((shows) {
          _shows = shows;
          return shows;
        })
        .whenComplete(() => _pending = null);
  }

  /// The complete listing, kept on disk for a day: a search in a later session
  /// answers at once from the index instead of waiting for the whole page, and
  /// a stale copy is refreshed in the background without blocking anything.
  Future<List<Map<String, dynamic>>> _loadCatalogueCached() async {
    final List<Map<String, dynamic>>? cached = await _readCache();
    if (cached != null && cached.isNotEmpty) {
      _registerQualities(cached);
      if (_cacheStale) unawaited(_refreshCache());
      return cached;
    }
    final List<Map<String, dynamic>> shows = await _loadCatalogue();
    unawaited(_writeCache(shows));
    return shows;
  }

  bool _cacheStale = false;

  Future<File?> _cacheFile() async {
    try {
      final Directory directory = await getApplicationSupportDirectory();
      return File('${directory.path}/catalogue_${catalogue.slug}.json');
    } on Object {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>?> _readCache() async {
    try {
      final File? file = await _cacheFile();
      if (file == null || !await file.exists()) return null;
      final String raw = await file.readAsString();
      // The listing is big: parsing it on the UI thread held the first frame
      // (and the feed's placeholder) still while the app opened.
      final Object? decoded = raw.length < _isolateJsonThreshold
          ? jsonDecode(raw)
          : await compute(_decodeJsonInIsolate, raw);
      if (decoded is! Map) return null;
      final DateTime? fetchedAt = DateTime.tryParse(
        decoded['fetchedAt']?.toString() ?? '',
      );
      _cacheStale =
          fetchedAt == null ||
          DateTime.now().difference(fetchedAt) > const Duration(hours: 24);
      final Object? shows = decoded['shows'];
      if (shows is! List) return null;
      return <Map<String, dynamic>>[
        for (final Object? show in shows)
          if (show is Map) show.cast<String, dynamic>(),
      ];
    } on Object {
      return null;
    }
  }

  Future<void> _writeCache(List<Map<String, dynamic>> shows) async {
    try {
      final File? file = await _cacheFile();
      if (file == null) return;
      final Map<String, Object?> payload = <String, Object?>{
        'fetchedAt': DateTime.now().toIso8601String(),
        'shows': shows,
      };
      final String encoded = shows.length < _isolateRecordThreshold
          ? jsonEncode(payload)
          : await compute(_encodeJsonInIsolate, payload);
      await file.writeAsString(encoded, flush: true);
    } on Object {
      // A cache that cannot be written only costs a request next time.
    }
  }

  Future<void> _refreshCache() async {
    try {
      final List<Map<String, dynamic>> shows = await _loadCatalogue();
      _shows = shows;
      await _writeCache(shows);
    } on Object {
      // The cached copy stays in use.
    }
  }

  void _registerQualities(List<Map<String, dynamic>> shows) {
    for (final Map<String, dynamic> show in shows) {
      final int? showId = show.integer('id');
      final String? quality = show.str('quality');
      if (showId != null && quality != null) {
        _qualities['$showId'] = quality;
      }
    }
  }

  Future<List<Map<String, dynamic>>> _loadCatalogue() async {
    final path = catalogue == CartoonCatalogue.spaceToonGo
        ? '/api/sp/tvshows'
        : '/api/tvshows';
    final raw = await _request(path);
    if (raw is! List) {
      throw const NotFoundFailure();
    }
    final shows = raw
        .whereType<Map>()
        .map((item) => item.cast<String, dynamic>())
        .where((item) => _titleOf(item).isNotEmpty)
        .toList(growable: false);
    if (shows.isEmpty) {
      throw const NotFoundFailure();
    }
    _registerQualities(shows);
    return shows;
  }

  String _qualityForId(int showId) => _qualities['$showId'] ?? '—';

  Future<Object?> _request(String path, {Map<String, dynamic>? body}) async {
    Object? failure;
    for (final base in _bases) {
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          final response = await _dio.request<String>(
            '$base$path',
            data: body,
            options: Options(
              method: body == null ? 'GET' : 'POST',
              responseType: ResponseType.plain,
              contentType: body == null ? null : Headers.jsonContentType,
              headers: <String, String>{
                ..._headers,
                'Referer': '$base/',
                'Accept': 'application/json, text/plain, */*',
              },
            ),
          );
          final text = response.data;
          if (response.statusCode == 429 && attempt == 0) {
            // The site throttles bursts of link requests; give it a moment.
            await Future<void>.delayed(const Duration(milliseconds: 900));
            continue;
          }
          if (response.statusCode != 200 || text == null || text.isEmpty) {
            failure = const NotFoundFailure();
            break;
          }
          _lastBase = base;
          // Remember the host that answered so later requests skip the dead
          // one, and its referer matches the stream host's expectation.
          if (_bases.first != base) {
            _bases
              ..remove(base)
              ..insert(0, base);
          }
          return decodeCatalogueBody(text);
        } on DioException catch (error) {
          failure = error;
          // A timeout or a dropped connection is worth one more try on the
          // same host; a refusal (403/404) is not.
          if (attempt == 0 && _retryable(error)) {
            await Future<void>.delayed(const Duration(milliseconds: 250));
            continue;
          }
          break;
        } on FormatException catch (error) {
          // A blocked challenge page or a half-served body used to end the
          // whole read; the mirror is tried next instead.
          failure = error;
          break;
        }
      }
    }
    final error = failure;
    if (error != null) throw error;
    throw const NetworkFailure();
  }

  PagedResult<AnimeSummary> _page(List<Map<String, dynamic>> shows, int page) {
    final start = page * _pageSize;
    if (start >= shows.length) {
      return PagedResult(items: const <AnimeSummary>[], hasNextPage: false);
    }
    final end = (start + _pageSize).clamp(0, shows.length);
    return PagedResult(
      items: [for (final show in shows.sublist(start, end)) _mapShow(show)],
      hasNextPage: end < shows.length,
    );
  }

  PagedResult<AnimeSummary> _pageSummaries(
    List<AnimeSummary> summaries,
    int page,
  ) {
    final start = page * _pageSize;
    if (start >= summaries.length) {
      return PagedResult(items: const <AnimeSummary>[], hasNextPage: false);
    }
    final end = (start + _pageSize).clamp(0, summaries.length);
    return PagedResult(
      items: summaries.sublist(start, end),
      hasNextPage: end < summaries.length,
    );
  }

  List<Map<String, dynamic>> _sortShows(
    List<Map<String, dynamic>> shows,
    AnimeSort sort,
  ) {
    int newest(Map<String, dynamic> a, Map<String, dynamic> b) {
      final left = DateTime.tryParse(a.str('created_at') ?? '');
      final right = DateTime.tryParse(b.str('created_at') ?? '');
      if (left == null || right == null) return 0;
      return right.compareTo(left);
    }

    final sorted = List<Map<String, dynamic>>.from(shows);
    switch (sort) {
      case AnimeSort.newest:
        sorted.sort(newest);
      case AnimeSort.topRated:
        sorted.sort(
          (a, b) =>
              (b.integer('views') ?? 0).compareTo(a.integer('views') ?? 0),
        );
      case AnimeSort.alphabetical:
        sorted.sort((a, b) => _titleOf(a).compareTo(_titleOf(b)));
    }
    return sorted;
  }

  List<AnimeSummary> _sortSummaries(
    List<AnimeSummary> summaries,
    AnimeSort sort,
  ) {
    final sorted = List<AnimeSummary>.from(summaries);
    switch (sort) {
      case AnimeSort.topRated:
        sorted.sort((a, b) => (b.rating ?? 0).compareTo(a.rating ?? 0));
      case AnimeSort.alphabetical:
        sorted.sort((a, b) => a.title.compareTo(b.title));
      case AnimeSort.newest:
        break;
    }
    return sorted;
  }

  String _titleOf(Map<String, dynamic> show) =>
      titleOfShow(show, isSpace: catalogue == CartoonCatalogue.spaceToonGo);

  List<String> _genresOf(Map<String, dynamic> show) =>
      genresOfShow(show, isSpace: catalogue == CartoonCatalogue.spaceToonGo);

  /// The listing in search order, computed off the UI thread when it is large
  /// enough to matter. The isolate receives only the plain JSON map.
  Future<List<int>> _orderedIndexes(
    List<Map<String, dynamic>> shows,
    String query,
  ) {
    final bool isSpace = catalogue == CartoonCatalogue.spaceToonGo;
    if (shows.length < _isolateThreshold) {
      return Future<List<int>>.value(
        orderedShowIndexes(shows, query, isSpace: isSpace),
      );
    }
    return compute(_orderedShowIndexesInIsolate, <String, Object?>{
      'shows': shows,
      'query': query,
      'isSpace': isSpace,
    });
  }

  String? _asset(String? name, String folder) {
    if (name == null || name.isEmpty) return null;
    if (name.startsWith('http')) return name;
    return '${_bases.first}/assets/img/$folder/$name';
  }

  AnimeSummary _mapShow(Map<String, dynamic> show) {
    final showId = show.integer('id');
    final animeId = showId == null ? '' : _encodeId(showId);
    final title = _titleOf(show);
    final isMovie = catalogue == CartoonCatalogue.spaceToonGo
        ? show.integer('is_movie') == 1
        : (show.str('category') ?? '').contains('فيلم');
    final rating = show.dbl('rating');
    final yearText = show.str('release_year') ?? '';
    final year = yearText.length >= 4
        ? int.tryParse(yearText.substring(0, 4))
        : int.tryParse(yearText);
    final poster = catalogue == CartoonCatalogue.spaceToonGo
        ? show.str('cover_full_path')
        : _asset(show.str('poster_cover'), 'posters');
    final category = show.str('category');
    final completion = catalogue == CartoonCatalogue.spaceToonGo
        ? (show.integer('is_completed') == 1
              ? AnimeStatus.completed
              : AnimeStatus.ongoing)
        : (category != null && category.contains('غير مكتمل')
              ? AnimeStatus.ongoing
              : AnimeStatus.completed);

    final alternative =
        show.str('english_title') ??
        show.str('title_en') ??
        show.str('english_name');
    final episodes = catalogue == CartoonCatalogue.spaceToonGo
        ? show.integer('ep_count')
        : show.integer('episodes_count');

    return AnimeSummary(
      ref: AnimeRef(sourceId: id, key: animeId, path: animeId),
      title: title,
      alternativeTitle: alternative,
      totalEpisodes: episodes,
      coverUrl: poster ?? '',
      bannerUrl:
          (catalogue == CartoonCatalogue.spaceToonGo
              ? show.str('trailer_cover_full_path')
              : _asset(show.str('poster_banner'), 'posters')) ??
          poster,
      genres: _genresOf(show),
      type: isMovie ? AnimeType.movie : AnimeType.tv,
      year: year == 0 ? null : year,
      status: completion,
      rating: rating == null ? null : (rating * 2).clamp(0, 10).toDouble(),
    );
  }

  void _log(String step, Object error) {
    DiagnosticsLog.instance
      ..event('source', '$step failed')
      ..error('source', error);
  }
}

/// Above this many records the search order is computed in an isolate.
const int _isolateThreshold = 300;

/// A cached listing past this size is decoded off the UI thread.
const int _isolateJsonThreshold = 64 * 1024;

/// A listing past this many records is encoded off the UI thread.
const int _isolateRecordThreshold = 300;

Object? _decodeJsonInIsolate(String raw) => jsonDecode(raw);

String _encodeJsonInIsolate(Map<String, Object?> payload) =>
    jsonEncode(payload);

/// Whether the failure is transient enough for another try on the same host.
bool _retryable(DioException error) {
  switch (error.type) {
    case DioExceptionType.badResponse:
      final int? status = error.response?.statusCode;
      return status == null || status == 429 || status >= 500;
    case DioExceptionType.cancel:
    case DioExceptionType.badCertificate:
      return false;
    default:
      return true;
  }
}

/// Decodes an envelope off the UI thread when the body is large.
Object? decodeCatalogueBody(String text) {
  if (text.length < 64 * 1024) return CartoonyCrypto.decode(text);
  return compute(_decodeCatalogueBodyInIsolate, text);
}

Object? _decodeCatalogueBodyInIsolate(String text) =>
    CartoonyCrypto.decode(text);

/// The title a catalogue record publishes.
String titleOfShow(Map<String, dynamic> show, {required bool isSpace}) =>
    (isSpace ? show.str('name') : show.str('title')) ?? '';

/// The genres a catalogue record publishes.
List<String> genresOfShow(Map<String, dynamic> show, {required bool isSpace}) {
  final values = <String>[
    if (isSpace) show.str('planet_name') ?? '',
    show.str(isSpace ? 'tags' : 'category') ?? '',
  ];
  return values
      .expand((value) => value.split(','))
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toSet()
      .toList(growable: false);
}

/// The listing's match order: closest title first, everything else in its own
/// catalogue order. Pure, so it can run in an isolate.
List<int> orderedShowIndexes(
  List<Map<String, dynamic>> shows,
  String query, {
  required bool isSpace,
}) {
  final String trimmed = query.trim();
  final List<int> matched = <int>[];
  final List<int> ranks = <int>[];
  for (var i = 0; i < shows.length; i++) {
    final Map<String, dynamic> show = shows[i];
    final String title = titleOfShow(show, isSpace: isSpace);
    if (trimmed.isEmpty) {
      matched.add(i);
      ranks.add(0);
      continue;
    }
    if (!matchesSearch(
      '$title ${genresOfShow(show, isSpace: isSpace).join(' ')}',
      trimmed,
    )) {
      continue;
    }
    matched.add(i);
    ranks.add(searchRank(title, trimmed));
  }
  if (trimmed.isEmpty) return matched;
  final List<int> order = List<int>.generate(matched.length, (int i) => i)
    ..sort((int a, int b) {
      final int byRank = ranks[b].compareTo(ranks[a]);
      return byRank != 0 ? byRank : a.compareTo(b);
    });
  return <int>[for (final int index in order) matched[index]];
}

List<int> _orderedShowIndexesInIsolate(Map<String, Object?> args) {
  final List<Map<String, dynamic>> shows = <Map<String, dynamic>>[
    for (final Object? show in (args['shows'] as List? ?? const <Object?>[]))
      if (show is Map) show.cast<String, dynamic>(),
  ];
  return orderedShowIndexes(
    shows,
    args['query'] as String? ?? '',
    isSpace: args['isSpace'] == true,
  );
}
