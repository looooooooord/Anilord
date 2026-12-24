import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
import 'package:anilord/core/sources/support/cover_placeholder.dart';
import 'package:anilord/core/sources/support/episode_number.dart';
import 'package:anilord/core/sources/support/json_x.dart';
import 'package:anilord/core/sources/support/search_match.dart';
import 'package:anilord/core/sources/support/title_normalization.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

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

  @override
  bool isRealCover(String? url) {
    final String clean = url?.trim() ?? '';
    if (clean.isEmpty) return false;
    return !CoverPlaceholderDetector.instance.isKnownBad(clean, sourceId: id);
  }

  String _encodeId(int showId) => '${catalogue.prefix}:$showId';

  int? _showIdOf(String id) {
    if (!id.startsWith('${catalogue.prefix}:')) return null;
    return int.tryParse(id.substring(catalogue.prefix.length + 1));
  }

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) async {
    if (page > 0) return const PagedResult.empty();
    final String path = catalogue == CartoonCatalogue.spaceToonGo
        ? '/api/sp/recentEpisodes'
        : '/api/recentEpisodes';
    final raw = await _request(path);
    final List<Map<String, dynamic>> rows = _asList(raw);
    if (rows.isEmpty) return const PagedResult.empty();

    // The show listing carries genres, rating and type the recent feed lacks;
    // its cache answers instantly, and a failure never hides the feed.
    final Map<int, AnimeSummary> summaries = <int, AnimeSummary>{};
    try {
      for (final Map<String, dynamic> show in await _catalogue()) {
        final int? showId = show.integer('id');
        if (showId != null) {
          try {
            summaries[showId] = _mapShow(show);
          } on Object {
            // One bad show row must not hide the rest.
          }
        }
      }
    } on Object {
      // Recent episodes still render without the extra metadata.
    }

    final items = <LatestEpisode>[];
    for (final map in rows) {
      final showId =
          map.integer('tv_series_id') ??
          map.integer('show_id') ??
          map.integer('series_id');
      final title =
          map.str('name') ??
          map.str('show_name') ??
          map.str('title') ??
          (showId == null ? null : summaries[showId]?.title);
      if (showId == null || title == null) continue;
      final episodeId =
          map.str('id') ??
          map.integer('id')?.toString() ??
          map.str('episode_id') ??
          '';
      final animeId = _encodeId(showId);
      final AnimeSummary? summary = summaries[showId];
      final String? rawCover =
          map.str('cover_full_path') ??
          map.str('cover') ??
          map.str('thumbnail') ??
          map.str('thumb');
      final String cover =
          _mediaUrl(rawCover, 'thumbnails') ?? summary?.coverUrl ?? '';
      final bool isMovie =
          map.integer('is_movie') == 1 ||
          summary?.type == AnimeType.movie ||
          detectAnimeType(title: title) == AnimeType.movie;
      final int? declared =
          map.integer('number') ??
          map.integer('episode_number') ??
          map.integer('order_id');
      items.add(
        LatestEpisode(
          animeRef: AnimeRef(sourceId: id, key: animeId, path: animeId),
          animeTitle: title,
          episodeRef: EpisodeRef(
            sourceId: id,
            animeKey: animeId,
            animePath: animeId,
            key: episodeId,
          ),
          episodeNumber: resolveEpisodeNumber(
            declared: declared,
            title:
                map.str('pref') ?? map.str('episode_name') ?? map.str('title'),
            key: episodeId,
            fallbackIndex: items.length + 1,
          ),
          coverUrl: cover,
          genres: <String>[
            ...?summary?.genres,
            ..._splitGenres(map.str('tags')),
          ],
          rating: _normalizeRating(map.dbl('rating')) ?? summary?.rating,
          releasedAt: _parseDate(
            map['created_at'] ?? map['publish_date'] ?? map['date'],
          ),
          isMovie: isMovie,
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
    final List<Map<String, dynamic>> matched = shows
        .where((show) {
          if (trimmed.isEmpty) return true;
          return matchesSearch(
            '${_titleOf(show)} ${_genresOf(show).join(' ')}',
            trimmed,
          );
        })
        .toList(growable: false);
    if (trimmed.isNotEmpty) {
      final List<int> ranks = <int>[
        for (final Map<String, dynamic> show in matched)
          searchRank(_titleOf(show), trimmed),
      ];
      final List<int> order = List<int>.generate(matched.length, (int i) => i)
        ..sort((int a, int b) {
          final int byRank = ranks[b].compareTo(ranks[a]);
          return byRank != 0 ? byRank : a.compareTo(b);
        });
      final List<Map<String, dynamic>> ranked = <Map<String, dynamic>>[
        for (final int index in order) matched[index],
      ];
      return _page(_sortShows(ranked, filters.sort), page);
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
                catalogue == CartoonCatalogue.spaceToonGo
                    ? 'pref'
                    : 'description',
              ) ??
              show.str('story') ??
              show.str('pref') ??
              show.str('description'),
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
    final List<String> paths = catalogue == CartoonCatalogue.spaceToonGo
        ? <String>[
            '/api/sp/episodes?id=$showId',
            '/api/sp/episode?showId=$showId',
          ]
        : <String>[
            '/api/episodes?id=$showId',
            '/api/episodes?showId=$showId',
            '/api/episodes?show_id=$showId',
          ];
    List<Map<String, dynamic>> rows = const <Map<String, dynamic>>[];
    Object? lastError;
    for (final String path in paths) {
      try {
        rows = _asList(await _request(path));
        if (rows.isNotEmpty) break;
      } on Object catch (error) {
        lastError = error;
        // Fall through to the next accepted query shape.
      }
    }
    if (rows.isEmpty) {
      if (lastError != null) throw lastError;
      return const [];
    }

    final episodes = <Episode>[];
    for (final map in rows) {
      final episodeId =
          map.str('id') ??
          map.integer('id')?.toString() ??
          map.str('episode_id');
      if (episodeId == null) continue;
      final season = map.str('season');
      final rawTitle = catalogue == CartoonCatalogue.spaceToonGo
          ? map.str('pref') ?? map.str('title')
          : map.str('title') ?? map.str('pref');
      final title = season != null && rawTitle != null
          ? '$season · $rawTitle'
          : rawTitle;
      final String? thumbnail =
          _mediaUrl(
            map.str('cover_full_path') ??
                map.str('thumbnail') ??
                map.str('thumb') ??
                map.str('cover'),
            'thumbnails',
          ) ??
          (catalogue == CartoonCatalogue.spaceToonGo
              ? null
              : _asset(map.str('thumbnail'), 'thumbnails')) ??
          _mediaUrl(map.str('cover_full_path'), 'thumbnails');
      episodes.add(
        Episode(
          ref: EpisodeRef(
            sourceId: id,
            animeKey: ref.key,
            animePath: ref.path,
            key: episodeId,
          ),
          number: resolveEpisodeNumber(
            declared:
                map.integer('number') ??
                map.integer('episode_number') ??
                map.integer('order_id'),
            title: rawTitle,
            key: episodeId,
            fallbackIndex: episodes.length + 1,
          ),
          title: title,
          thumbnailUrl: thumbnail,
          releasedAt: _parseDate(
            map['created_at'] ?? map['publish_date'] ?? map['date'],
          ),
          introStartSeconds:
              map.integer('intro_start') ?? map.integer('opening_start'),
          introEndSeconds:
              map.integer('intro_end') ?? map.integer('opening_end'),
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
      final Object? decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return null;
      final DateTime? fetchedAt = DateTime.tryParse(
        decoded['fetchedAt']?.toString() ?? '',
      );
      _cacheStale =
          fetchedAt == null ||
          DateTime.now().difference(fetchedAt) > const Duration(hours: 24);
      return _asList(decoded['shows']);
    } on Object {
      return null;
    }
  }

  Future<void> _writeCache(List<Map<String, dynamic>> shows) async {
    try {
      final File? file = await _cacheFile();
      if (file == null) return;
      await file.writeAsString(
        jsonEncode(<String, Object?>{
          'fetchedAt': DateTime.now().toIso8601String(),
          'shows': shows,
        }),
        flush: true,
      );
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
    final shows = _asList(raw)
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
        if (response.statusCode == 429) {
          // Throttling is final for the gate; retrying a mirror would just
          // multiply the burst. The shared gate backs off instead.
          throw DioException(
            requestOptions: response.requestOptions,
            response: response,
            type: DioExceptionType.badResponse,
          );
        }
        if (response.statusCode != 200 || text == null || text.isEmpty) {
          failure = const NetworkFailure();
          continue;
        }
        _lastBase = base;
        // Remember the host that answered so later requests skip the dead
        // one, and its referer matches the stream host's expectation.
        if (_bases.first != base) {
          _bases
            ..remove(base)
            ..insert(0, base);
        }
        return CartoonyCrypto.decode(text);
      } on DioException catch (error) {
        if (error.type == DioExceptionType.cancel) rethrow;
        failure = error;
        final int status = error.response?.statusCode ?? 0;
        if (status == 429 || status == 403) break;
        continue;
      } on FormatException catch (error) {
        // A malformed envelope is a parse error, not a reason to hammer
        // another host with the same request.
        failure = error;
        break;
      } on Object catch (error) {
        failure = error;
        continue;
      }
    }
    final error = failure;
    if (error != null) throw error;
    throw const NetworkFailure();
  }

  PagedResult<AnimeSummary> _page(List<Map<String, dynamic>> shows, int page) {
    final start = page * _pageSize;
    if (start >= shows.length) {
      return const PagedResult(items: <AnimeSummary>[], hasNextPage: false);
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
      return const PagedResult(items: <AnimeSummary>[], hasNextPage: false);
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
      (catalogue == CartoonCatalogue.spaceToonGo
          ? show.str('name')
          : show.str('title')) ??
      '';

  List<String> _genresOf(Map<String, dynamic> show) {
    final values = <String>[
      if (catalogue == CartoonCatalogue.spaceToonGo)
        show.str('planet_name') ?? '',
      show.str(
            catalogue == CartoonCatalogue.spaceToonGo ? 'tags' : 'category',
          ) ??
          '',
    ];
    return values
        .expand((value) => value.split(','))
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList(growable: false);
  }

  String? _asset(String? name, String folder) => _mediaUrl(name, folder);

  String? _mediaUrl(String? name, String folder) {
    if (name == null) return null;
    final String value = name.trim();
    if (value.isEmpty) return null;
    final String base = _lastBase.isNotEmpty ? _lastBase : _bases.first;
    if (value.startsWith('http://') || value.startsWith('https://')) {
      return value;
    }
    if (value.startsWith('/')) return '$base$value';
    if (value.startsWith('assets/')) return '$base/$value';
    return '$base/assets/img/$folder/$value';
  }

  static List<String> _splitGenres(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <String>[];
    return raw
        .split(RegExp(r'[,،|/]'))
        .map((String item) => item.trim())
        .where((String item) => item.isNotEmpty)
        .toList(growable: false);
  }

  static double? _normalizeRating(double? rating) {
    if (rating == null || rating <= 0) return null;
    final double value = rating > 10
        ? rating / 10
        : (rating <= 5 ? rating * 2 : rating);
    return (value.clamp(0, 10) * 2).round() / 2;
  }

  static DateTime? _parseDate(Object? value) {
    if (value == null) return null;
    if (value is num) {
      final int number = value.toInt();
      if (number <= 0) return null;
      return DateTime.fromMillisecondsSinceEpoch(
        number > 100000000000 ? number : number * 1000,
      );
    }
    if (value is String) {
      final String text = value.trim();
      if (text.isEmpty) return null;
      final int? number = int.tryParse(text);
      if (number != null && number > 100000000) {
        return _parseDate(number);
      }
      return DateTime.tryParse(text);
    }
    if (value is Map) {
      final Map<String, dynamic> map = value.cast<String, dynamic>();
      for (final String key in <String>['seconds', '_seconds', 'date']) {
        final DateTime? parsed = _parseDate(map[key]);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  AnimeSummary _mapShow(Map<String, dynamic> show) {
    final showId = show.integer('id');
    final animeId = showId == null ? '' : _encodeId(showId);
    final title = _titleOf(show);
    final isMovie = catalogue == CartoonCatalogue.spaceToonGo
        ? show.integer('is_movie') == 1
        : (show.str('category') ?? '').contains('فيلم');
    final double? rating = _normalizeRating(show.dbl('rating'));
    final yearText = show.str('release_year') ?? '';
    final year = yearText.length >= 4
        ? int.tryParse(yearText.substring(0, 4))
        : int.tryParse(yearText);
    final poster = catalogue == CartoonCatalogue.spaceToonGo
        ? _mediaUrl(
            show.str('cover_full_path') ??
                show.str('poster_cover') ??
                show.str('cover'),
            'posters',
          )
        : _asset(show.str('poster_cover') ?? show.str('cover'), 'posters');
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
              ? _mediaUrl(
                  show.str('trailer_cover_full_path') ??
                      show.str('banner') ??
                      show.str('poster_banner'),
                  'posters',
                )
              : _asset(
                  show.str('poster_banner') ?? show.str('banner'),
                  'posters',
                )) ??
          poster,
      genres: _genresOf(show),
      type: detectAnimeType(
        sourceType: isMovie ? AnimeType.movie : AnimeType.tv,
        title: title,
      ),
      year: year == 0 ? null : year,
      status: completion,
      rating: rating,
      dubbed: isDubbedTitle(title),
    );
  }

  void _log(String step, Object error) {
    if (!kDebugMode) return;
    debugPrint('[${catalogue.label}:$step] ${error.runtimeType}');
  }
}

/// Reads a list of rows from either a bare array or the envelope objects the
/// cartoon catalogues use (`data`, `items`, `episodes`, `tvshows`, `shows`).
List<Map<String, dynamic>> _asList(Object? raw, {int depth = 0}) {
  if (raw is List) {
    return <Map<String, dynamic>>[
      for (final Object? item in raw)
        if (item is Map) item.cast<String, dynamic>(),
    ];
  }
  if (raw is Map && depth < 3) {
    final Map<String, dynamic> map = raw.cast<String, dynamic>();
    for (final String key in <String>[
      'data',
      'items',
      'episodes',
      'tvshows',
      'shows',
      'result',
      'results',
    ]) {
      final Object? nested = map[key];
      if (nested != null) {
        final List<Map<String, dynamic>> rows = _asList(
          nested,
          depth: depth + 1,
        );
        if (rows.isNotEmpty) return rows;
      }
    }
  }
  return const <Map<String, dynamic>>[];
}
