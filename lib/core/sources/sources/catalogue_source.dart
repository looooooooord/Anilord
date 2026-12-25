import 'package:anilord/core/sources/anime_source.dart';
import 'package:anilord/core/sources/extractors/video_extractors.dart';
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
import 'package:anilord/core/sources/support/cover_placeholder.dart';
import 'package:anilord/core/sources/support/duration_parse.dart';
import 'package:anilord/core/sources/support/episode_number.dart';
import 'package:anilord/core/sources/support/json_x.dart';
import 'package:anilord/core/sources/support/search_index.dart';
import 'package:anilord/core/sources/support/search_match.dart';
import 'package:anilord/core/sources/support/title_normalization.dart';
import 'package:flutter/foundation.dart';

/// One mirror as published by an episode's document.
typedef _ServerEntry = ({
  bool visible,
  bool openBrowser,
  String name,
  String link,
  String? quality,
  String? directLink,
});

/// The catalogue that indexes titles and stores their episodes.
///
/// Search and popularity pages come from its public index; episodes and mirror
/// links come from its document store. Every step mirrors the original
/// catalogue: the same credentials, the same documents, the same extraction.
class CatalogueSource implements AnimeSource {
  CatalogueSource(this._index, this._firestore, this._extraction);

  static const String _id = 'catalogue';
  static const int _pageSize = 30;
  static const int _featuredPageSize = 24;

  /// How many mirrors are read at the same time.
  static const int _resolveBatch = 4;

  final SearchIndexClient _index;
  final FirestoreClient _firestore;
  final VideoExtraction _extraction;

  @override
  String get id => _id;

  @override
  FilterCapabilities get filterCapabilities =>
      const FilterCapabilities(genres: true, sort: true);

  /// Episode stills this catalogue serves instead of real episode artwork.
  static const List<String> _episodePlaceholders = <String>[
    'episode-placeholder',
    'no_episode',
    'noepisode',
    'default-episode',
  ];

  @override
  bool isRealCover(String? url) {
    final String clean = url?.trim() ?? '';
    if (clean.isEmpty) return false;
    final String lower = clean.toLowerCase();
    for (final String pattern in _episodePlaceholders) {
      if (lower.contains(pattern)) return false;
    }
    return !CoverPlaceholderDetector.instance.isKnownBad(clean, sourceId: id);
  }

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) async {
    final body = await _index.query(
      index: 'recent',
      params: <String, Object?>{
        'page': page,
        'hitsPerPage': _pageSize,
        'attributesToRetrieve': latestAttributes,
      },
    );
    final hits = body.list('hits');
    final items = <LatestEpisode>[];
    for (final hit in hits) {
      if (hit is! Map) continue;
      try {
        items.add(_mapLatest(hit.cast<String, dynamic>()));
      } on Object {
        // A malformed record must not hide the rest of the feed.
        continue;
      }
    }
    return PagedResult(items: items, hasNextPage: hits.length >= _pageSize);
  }

  @override
  Future<PagedResult<AnimeSummary>> getFeatured(int page) async {
    final body = await _index.query(
      index: 'best_mal_ranked',
      params: <String, Object?>{
        'page': page,
        'hitsPerPage': _featuredPageSize,
        'attributesToRetrieve': seriesAttributes,
      },
    );
    final hits = body.list('hits');
    final items = <AnimeSummary>[];
    for (final hit in hits) {
      if (hit is! Map) continue;
      try {
        items.add(_mapSummary(hit.cast<String, dynamic>()));
      } on Object {
        continue;
      }
    }
    return PagedResult(
      items: items,
      hasNextPage: hits.length >= _featuredPageSize,
    );
  }

  @override
  Future<PagedResult<AnimeSummary>> search(
    String query,
    AnimeFilters filters,
    int page,
  ) async {
    final index = switch (filters.sort) {
      AnimeSort.newest => 'series_date_created',
      AnimeSort.topRated => 'series_fav_count_desc',
      AnimeSort.alphabetical => 'series_name_asc',
    };
    Map<String, dynamic> body = await _index.query(
      index: index,
      params: <String, Object?>{
        'query': query,
        'page': page,
        'hitsPerPage': _pageSize,
        'typoTolerance': true,
        'attributesToRetrieve': seriesAttributes,
        if (filters.genres.isNotEmpty)
          'facetFilters': <String>[
            for (final genre in filters.genres) 'tags:$genre',
          ],
      },
    );
    var hits = body.list('hits');
    if (hits.isEmpty && query.trim().isNotEmpty) {
      // The index keeps Arabic as published; the folded form catches a query
      // typed with another hamza, ta marbuta or Arabic-Indic digits.
      final String folded = searchNormalize(query);
      if (folded.isNotEmpty && folded != query) {
        body = await _index.query(
          index: index,
          params: <String, Object?>{
            'query': folded,
            'page': page,
            'hitsPerPage': _pageSize,
            'typoTolerance': true,
            'attributesToRetrieve': seriesAttributes,
            if (filters.genres.isNotEmpty)
              'facetFilters': <String>[
                for (final genre in filters.genres) 'tags:$genre',
              ],
          },
        );
        hits = body.list('hits');
      }
    }
    if (hits.isEmpty && filters.sort == AnimeSort.topRated) {
      // The popularity replica is empty on some deployments; search the main
      // index instead so the highest-rated order never looks broken.
      body = await _index.query(
        index: 'series',
        params: <String, Object?>{
          'query': query,
          'page': page,
          'hitsPerPage': _pageSize,
          'attributesToRetrieve': seriesAttributes,
          if (filters.genres.isNotEmpty)
            'facetFilters': <String>[
              for (final genre in filters.genres) 'tags:$genre',
            ],
        },
      );
      hits = body.list('hits');
    }
    final items = <AnimeSummary>[];
    for (final hit in hits) {
      if (hit is! Map) continue;
      try {
        final summary = _mapSummary(hit.cast<String, dynamic>());
        if (filters.matches(summary, filterCapabilities)) items.add(summary);
      } on Object {
        continue;
      }
    }
    return PagedResult(items: items, hasNextPage: hits.length >= _pageSize);
  }

  @override
  Future<AnimeDetails> getDetails(AnimeRef ref) async {
    // Algolia combines several facet filters with AND, and a document carries
    // either `objectID` or `anime_id` — never both — so they are asked for one
    // at a time instead of together.
    Map<String, dynamic>? source;
    for (final String field in <String>['objectID', 'anime_id']) {
      final body = await _index.query(
        index: 'series',
        params: <String, Object?>{
          'page': 0,
          'hitsPerPage': 1,
          'attributesToRetrieve': seriesAttributes,
          'facetFilters': <String>['$field:${ref.key}'],
        },
      );
      final Object? hit = body.list('hits').firstOrNull;
      if (hit is Map) {
        source = hit.cast<String, dynamic>();
        break;
      }
    }
    if (source == null) {
      final fallback = await _index.query(
        index: 'series',
        params: <String, Object?>{
          'query': ref.key,
          'page': 0,
          'hitsPerPage': 1,
          'attributesToRetrieve': seriesAttributes,
        },
      );
      final Object? hit = fallback.list('hits').firstOrNull;
      if (hit is Map) source = hit.cast<String, dynamic>();
    }
    if (source == null) throw const NotFoundFailure();
    return _mapDetails(source);
  }

  /// Resolves the catalogue's own `related_anime_ids` into summaries. This is
  /// the most reliable relation signal and is tried before any title match.
  Future<List<AnimeSummary>> _relatedOf(
    Map<String, dynamic> hit,
    AnimeSummary subject,
  ) async {
    final List<String> ids = <String>[];
    for (final Object? raw in hit.list('related_anime_ids')) {
      if (raw is Map) {
        final Map<String, dynamic> map = raw.cast<String, dynamic>();
        final String? id =
            map.str('objectID') ??
            map.str('anime_id') ??
            map.str('id') ??
            map.str('name');
        if (id != null) ids.add(id);
      } else if (raw != null) {
        final String value = raw.toString().trim();
        if (value.isNotEmpty) ids.add(value);
      }
    }
    if (ids.isEmpty) return const <AnimeSummary>[];
    final List<String> unique = <String>[];
    final Set<String> seen = <String>{};
    for (final String id in ids) {
      if (seen.add(id)) unique.add(id);
      if (unique.length >= 8) break;
    }

    Future<AnimeSummary?> load(String id) async {
      for (final String field in <String>['objectID', 'anime_id']) {
        try {
          final body = await _index.query(
            index: 'series',
            params: <String, Object?>{
              'page': 0,
              'hitsPerPage': 1,
              'attributesToRetrieve': seriesAttributes,
              'facetFilters': <String>['$field:$id'],
            },
          );
          final Object? hit = body.list('hits').firstOrNull;
          if (hit is Map) {
            final AnimeSummary summary = _mapSummary(
              hit.cast<String, dynamic>(),
            );
            if (summary.ref == subject.ref) return null;
            return summary;
          }
        } on Object catch (error) {
          _log('related', error);
          break;
        }
      }
      return null;
    }

    final List<AnimeSummary?> loaded = await Future.wait(unique.map(load));
    final List<AnimeSummary> related = <AnimeSummary>[];
    final Set<String> refs = <String>{subject.ref.opaque};
    for (final AnimeSummary? item in loaded) {
      if (item == null || !refs.add(item.ref.opaque)) continue;
      related.add(item);
    }
    return related;
  }

  @override
  Future<List<Episode>> getEpisodes(AnimeRef ref) async {
    final path = ref.path ?? 'anime_list/${ref.key}';
    final documents = <Map<String, dynamic>>[];

    try {
      final summary = await _firestore.get(path, 'episodes_summery/summery');
      final raw = summary.list('episodes');
      for (final item in raw) {
        if (item is Map) documents.add(item.cast<String, dynamic>());
      }
    } on Object catch (error) {
      _log('episode-summary', error);
    }

    if (documents.isEmpty) {
      try {
        documents.addAll(await _firestore.query('$path/episodes'));
      } on Object catch (error) {
        _log('episodes', error);
      }
    }
    if (documents.isEmpty) return const [];

    final parsed = await compute(_parseEpisodeDocuments, <String, Object?>{
      'documents': documents,
      'sourceId': id,
      'animeKey': ref.key,
      'animePath': path,
    });
    final episodes =
        <Episode>[
          for (final document in parsed)
            Episode.fromJson(document.cast<String, dynamic>()),
        ]..sort((a, b) {
          final byNumber = a.number.compareTo(b.number);
          if (byNumber != 0) return byNumber;
          final left = a.releasedAt;
          final right = b.releasedAt;
          if (left == null || right == null) return 0;
          return left.compareTo(right);
        });
    return episodes;
  }

  @override
  Future<List<VideoServer>> getServers(EpisodeRef ref) async {
    final path = ref.animePath ?? 'anime_list/${ref.animeKey}';
    final documents = <Map<String, dynamic>>[];

    try {
      final summary = await _firestore.get(
        path,
        'episodes/${ref.key}/servers2/all_servers',
      );
      final raw = summary.list('servers');
      for (final item in raw) {
        if (item is Map) documents.add(item.cast<String, dynamic>());
      }
    } on Object catch (error) {
      _log('server-summary', error);
    }

    if (documents.isEmpty) {
      try {
        documents.addAll(
          await _firestore.query('$path/episodes/${ref.key}/servers'),
        );
      } on Object catch (error) {
        _log('servers', error);
      }
    }
    if (documents.isEmpty) throw const NoServersFailure();

    final entries = <_ServerEntry>[];
    for (final document in documents) {
      final entry = (
        visible: document.boolean('visible') ?? true,
        openBrowser: document.boolean('open_browser') ?? false,
        name: document.str('name') ?? '',
        link: document.str('link') ?? '',
        quality: document.str('quality'),
        directLink: document.str('direct_link'),
      );
      if (!entry.visible) continue;
      final String target = entry.link.isEmpty
          ? (entry.directLink ?? '')
          : entry.link;
      if (target.isEmpty) continue;
      entries.add(entry);
    }
    entries.sort((a, b) {
      final byFlavor = _flavorRank(a).compareTo(_flavorRank(b));
      if (byFlavor != 0) return byFlavor;
      return _qualityRank(b.quality).compareTo(_qualityRank(a.quality));
    });

    // Every published mirror is read at the same time, in small batches so a
    // long list never floods the hosts. Reading them one by one made the
    // server list and the first frame arrive late.
    final servers = <VideoServer>[];
    for (int start = 0; start < entries.length; start += _resolveBatch) {
      final int end = (start + _resolveBatch).clamp(0, entries.length);
      final List<List<VideoStream>> batch = await Future.wait(
        <Future<List<VideoStream>>>[
          for (final entry in entries.sublist(start, end))
            _resolveSafely(_classify(entry), entry),
        ],
      );
      for (final streams in batch) {
        if (streams.isEmpty) continue;
        servers.add(VideoServer(streams: streams));
      }
    }
    if (servers.isEmpty) throw const NoServersFailure();
    return servers;
  }

  AnimeSummary _mapSummary(Map<String, dynamic> hit) {
    final details = hit.obj('details');
    final poster = hit.obj('poster');
    final itemId =
        hit.str('anime_id') ?? hit.str('objectID') ?? hit.str('name');
    if (itemId == null) throw const NotFoundFailure();
    // Artwork is published at several sizes; the widest one is kept.
    final cover =
        poster.str('large') ??
        hit.str('aniList_poster') ??
        hit.str('poster_url_aniList') ??
        hit.str('cover_uri') ??
        hit.str('poster_uri') ??
        poster.str('medium') ??
        '';
    final banner =
        hit.str('banner_uri') ??
        hit.str('aniList_banner') ??
        hit.str('banner_url_aniList') ??
        poster.str('banner') ??
        (cover.isEmpty ? null : cover);
    // The index nests the score as `{rate, totalRatingsCount}`; some mirrors
    // keep a plain number beside it.
    final rating = _ratingOf(hit);
    final episodes =
        details.integer('eps_num') ??
        details.integer('episodes') ??
        hit.integer('episodes');
    final alternative =
        details.str('english_title') ??
        hit.str('english_title') ??
        hit.obj('alternative_titles').str('en') ??
        hit.list('other_names').asStringList().firstOrNull;

    final String title =
        hit.str('name') ??
        hit.str('english_title') ??
        details.str('english_title') ??
        itemId;
    final Object? rawDubbed = hit['dubbed'];
    final bool dubbed =
        rawDubbed == true ||
        (rawDubbed is num && rawDubbed != 0) ||
        (rawDubbed is String &&
            rawDubbed.trim().isNotEmpty &&
            rawDubbed.toLowerCase() != 'false' &&
            rawDubbed != '0') ||
        isDubbedTitle(title);

    return AnimeSummary(
      ref: AnimeRef(
        sourceId: id,
        key: itemId,
        path: _canonicalPath(hit.str('doc_ref'), hit.str('path'), itemId),
      ),
      title: title,
      alternativeTitle: alternative,
      coverUrl: cover,
      bannerUrl: banner,
      genres: hit.list('tags').asStringList(),
      rating: _saneRating(rating),
      status: AnimeStatus.fromRaw(details.str('state') ?? hit.str('status')),
      type: detectAnimeType(
        sourceType: AnimeType.fromRaw(details.str('type') ?? hit.str('type')),
        title: title,
      ),
      year: details.integer('year') ?? hit.integer('year'),
      totalEpisodes: episodes,
      dubbed: dubbed,
    );
  }

  Future<AnimeDetails> _mapDetails(Map<String, dynamic> hit) async {
    final summary = _mapSummary(hit);
    final details = hit.obj('details');
    final synopsis = cleanHtml(
      hit.str('story') ?? details.str('description') ?? summary.title,
    );
    final episodes =
        details.integer('eps_num') ??
        details.integer('episodes') ??
        hit.integer('episodes');
    final minutes = details.integer('duration') ?? hit.integer('duration');
    final studio = details.list('studio').asStringList();

    List<AnimeSummary> related = const <AnimeSummary>[];
    try {
      related = await _relatedOf(hit, summary);
    } on Object {
      related = const <AnimeSummary>[];
    }

    return AnimeDetails(
      summary: summary,
      synopsis: synopsis,
      studio: studio.isEmpty ? null : studio.first,
      season: details.str('season_name') ?? details.str('season'),
      episodeDuration: minutes == null ? null : Duration(minutes: minutes),
      totalEpisodes: episodes,
      related: related,
    );
  }

  LatestEpisode _mapLatest(Map<String, dynamic> hit) {
    final highlight = hit.obj('_highlightResult');

    String? pick(String key) {
      final direct = hit.str(key);
      if (direct != null) return direct;
      final raw = highlight?[key];
      if (raw is Map) {
        final value = raw.cast<String, dynamic>().str('value');
        if (value != null) {
          return value.replaceAll(RegExp(r'</?em>'), '').trim();
        }
      }
      return null;
    }

    final animeId = pick('anime_id') ?? pick('objectID') ?? pick('name') ?? '';
    if (animeId.isEmpty) throw const NotFoundFailure();
    final title = pick('name') ?? pick('title') ?? animeId;
    final episodeId = pick('episode_id') ?? '';
    final episodeName = pick('episode_name') ?? pick('title');
    // Some records reuse the show's row id as `episode_id`; the title or a
    // declared number is always more trustworthy than digits inside that key.
    final episodeNumber =
        resolveEpisodeNumber(
          declared:
              _firstNumber(pick('episode_number')) ??
              _firstNumber(pick('number')),
          title: episodeName,
          key: episodeId,
        ) ??
        0;
    final path = _canonicalPath(pick('doc_ref'), pick('path'), animeId);
    final poster = hit.obj('poster');
    final cover =
        pick('poster_uri') ??
        pick('poster_url_aniList') ??
        pick('thumb_uri') ??
        pick('cover_uri') ??
        poster.str('large') ??
        poster.str('medium') ??
        '';
    final List<String> genres = <String>[
      ...hit.list('tags').asStringList(),
      ...hit.list('genres').asStringList(),
    ];
    final String? typeText = pick('type');
    final AnimeType type = detectAnimeType(
      sourceType: typeText == null ? null : AnimeType.fromRaw(typeText),
      title: title,
    );

    return LatestEpisode(
      animeRef: AnimeRef(sourceId: id, key: animeId, path: path),
      animeTitle: title,
      episodeRef: EpisodeRef(
        sourceId: id,
        animeKey: animeId,
        animePath: path,
        key: episodeId.isEmpty ? '${animeId}_$episodeNumber' : episodeId,
      ),
      episodeNumber: episodeNumber,
      coverUrl: cover,
      genres: genres,
      rating: _saneRating(_ratingOf(hit)),
      releasedAt: _parseTimestamp(hit['date'] ?? highlight?['date']),
      isMovie: type == AnimeType.movie,
    );
  }

  static int? resolveEpisodeNumber({
    int? declared,
    String? title,
    String? key,
    int? fallbackIndex,
  }) {
    if (declared != null && declared > 0) return declared;
    final String? cleanTitle = title?.trim();
    if (cleanTitle != null && cleanTitle.isNotEmpty) {
      final RegExpMatch? labelled = RegExp(
        r'(?:الحلق[هة]|حلق[هة]|episode|ep|e)\s*[.:#-]?\s*(\d{1,4})',
        caseSensitive: false,
      ).firstMatch(normalizeDigits(cleanTitle));
      if (labelled != null) {
        final int? value = int.tryParse(labelled.group(1)!);
        if (value != null && value > 0) return value;
      }
    }
    final String? cleanKey = key?.trim();
    if (cleanKey != null && cleanKey.isNotEmpty) {
      final int? fromKey = int.tryParse(normalizeDigits(cleanKey));
      if (fromKey != null && fromKey > 0) return fromKey;
    }
    final int? fromTitle = episodeNumberFromTitle(cleanTitle);
    if (fromTitle != null) return fromTitle;
    return fallbackIndex;
  }

  static int? _firstNumber(String? value) {
    if (value == null) return null;
    final match = RegExp(r'\d+').firstMatch(value);
    if (match == null) return null;
    return int.tryParse(match.group(0)!);
  }

  static DateTime? _parseTimestamp(Object? value) {
    if (value == null) return null;
    if (value is num) return _fromEpoch(value.toInt());
    if (value is String) {
      final String text = value.trim();
      if (text.isEmpty) return null;
      final int? epoch = int.tryParse(text);
      if (epoch != null && epoch > 100000000) return _fromEpoch(epoch);
      return DateTime.tryParse(text);
    }
    if (value is Map) {
      final Map<String, dynamic> map = value.cast<String, dynamic>();
      for (final String key in <String>['_seconds', 'seconds', 'epoch']) {
        final Object? seconds = map[key];
        if (seconds is num) return _fromEpoch(seconds.toInt());
        if (seconds is String) {
          final int? parsed = int.tryParse(seconds);
          if (parsed != null) return _fromEpoch(parsed);
        }
        if (seconds is Map) {
          final String? inner = seconds.cast<String, dynamic>().str('value');
          final int? parsed = int.tryParse(inner ?? '');
          if (parsed != null) return _fromEpoch(parsed);
        }
      }
      for (final String key in <String>[
        'timestampValue',
        'date',
        'iso',
        'value',
      ]) {
        final DateTime? parsed = _parseTimestamp(map[key]);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  /// Accepts seconds and milliseconds since the epoch.
  static DateTime? _fromEpoch(int value) {
    if (value <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(
      value > 100000000000 ? value : value * 1000,
    );
  }

  /// The referer and origin one link expects: its own site.
  static Map<String, String> _headersFor(String url) {
    final Uri? uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return const <String, String>{};
    final String origin = '${uri.scheme}://${uri.host}';
    return <String, String>{'Referer': '$origin/', 'Origin': origin};
  }

  /// Reads one mirror, and reports a broken one as an empty answer so the
  /// rest of the batch still lands.
  Future<List<VideoStream>> _resolveSafely(
    _Flavor flavor,
    _ServerEntry entry,
  ) async {
    try {
      return await _resolve(flavor, entry);
    } on Object catch (error) {
      _log('server-link', error);
      return const <VideoStream>[];
    }
  }

  Future<List<VideoStream>> _resolve(_Flavor flavor, _ServerEntry entry) async {
    final quality = entry.quality;
    switch (flavor) {
      case _Flavor.pixelDrain:
        final stream = await _extraction.pixelDrain(
          entry.link,
          quality: quality,
        );
        if (stream == null) return const [];
        return <VideoStream>[stream];
      case _Flavor.mediaFire:
        final stream = await _extraction.mediaFire(
          entry.link,
          quality: quality,
        );
        if (stream == null) return const [];
        return <VideoStream>[stream];
      case _Flavor.direct:
        final target = entry.link.isNotEmpty ? entry.link : entry.directLink;
        if (target == null || target.isEmpty) return const [];
        // Headers are built from the link's own host. A foreign referer made
        // hosts reject the rendition, so the episode never started.
        final Map<String, String> headers = _headersFor(target);
        if (target.contains('.m3u8')) {
          final variants = await _extraction.hlsLadder(
            target,
            headers: headers,
            quality: quality,
          );
          if (variants.isNotEmpty) return variants;
        }
        return <VideoStream>[_extraction.direct(target, quality: quality)];
      case _Flavor.browser:
        return const [];
    }
  }

  static String _canonicalPath(String? docRef, String? path, String key) =>
      canonicalAnimePath(docRef: docRef, path: path, key: key);

  /// The score a hit publishes, from the nested map or the flat field.
  static double? _ratingOf(Map<String, dynamic> hit) {
    final raw = hit['rating'];
    if (raw is Map) {
      final rate = raw['rate'];
      if (rate is num) return rate.toDouble();
    }
    if (raw is num) return raw.toDouble();
    return hit.dbl('average_rate');
  }

  static double? _saneRating(double? rating) {
    if (rating == null || rating <= 0) return null;
    if (rating > 10) return (rating / 10).clamp(0, 10).toDouble();
    return (rating * 2).round() / 2;
  }

  static int _qualityRank(String? quality) {
    final digits = RegExp(r'\d+').firstMatch(quality ?? '')?.group(0);
    return int.tryParse(digits ?? '') ?? 0;
  }

  static int _flavorRank(_ServerEntry entry) {
    final link = entry.link.toLowerCase();
    if (link.contains('pixeldrain')) return 0;
    if (link.contains('mediafire')) return 1;
    if (link.contains('.m3u8')) return 2;
    if (link.contains('.mp4')) return 3;
    return 4;
  }

  static _Flavor _classify(_ServerEntry entry) {
    final link = entry.link.toLowerCase();
    if (link.contains('pixeldrain')) return _Flavor.pixelDrain;
    if (link.contains('mediafire')) return _Flavor.mediaFire;
    if (link.contains('streamtape')) return _Flavor.browser;
    if (link.contains('firestream')) return _Flavor.browser;
    if (link.isEmpty || entry.name.toLowerCase() == 'browser') {
      return _Flavor.browser;
    }
    return _Flavor.direct;
  }

  /// Test seams: parse saved responses without touching the network.
  @visibleForTesting
  LatestEpisode parseLatestForTest(Map<String, dynamic> hit) => _mapLatest(hit);

  @visibleForTesting
  AnimeSummary parseSummaryForTest(Map<String, dynamic> hit) =>
      _mapSummary(hit);

  @visibleForTesting
  static DateTime? parseTimestampForTest(Object? value) =>
      _parseTimestamp(value);

  void _log(String step, Object error) {
    if (!kDebugMode) return;
    debugPrint('[catalogue:$step] ${error.runtimeType}');
  }
}

/// The Firestore path of one title, whatever the index published.
///
/// A good share of the catalogue's records carry their document reference with
/// a leading slash (`/anime_list/…`), which Firestore rejects as a document
/// path and which silently hid every episode of those titles. The clean
/// `path` field is preferred, the slashes are always trimmed, and a bare key is
/// expanded into the `anime_list` collection.
String canonicalAnimePath({String? docRef, String? path, required String key}) {
  String clean = (path ?? '').trim();
  if (clean.isEmpty) clean = (docRef ?? '').trim();
  clean = clean.replaceFirst(RegExp(r'^/+'), '');
  clean = clean.replaceFirst(RegExp(r'/+$'), '');
  if (clean.isEmpty) return 'anime_list/$key';
  if (!clean.contains('/')) return 'anime_list/$clean';
  return clean;
}

enum _Flavor { pixelDrain, mediaFire, direct, browser }

/// Maps raw episode documents into model JSON. Runs off the UI thread.
List<Map<String, Object?>> _parseEpisodeDocuments(Map<String, Object?> args) {
  final documents = (args['documents'] as List)
      .whereType<Map<String, dynamic>>()
      .toList();
  final sourceId = args['sourceId'] as String;
  final animeKey = args['animeKey'] as String;
  final animePath = args['animePath'] as String;

  final episodes = <Map<String, Object?>>[];
  for (var i = 0; i < documents.length; i++) {
    final document = documents[i];
    final id =
        document.str('doc_id') ??
        document.str('id') ??
        document.str('episode_id') ??
        document.str('objectID');
    if (id == null) continue;
    // The number the source declares, then the one its own title carries,
    // then its key, and the list position only as the last resort.
    final String? rawTitle =
        document.str('title') ??
        document.str('name') ??
        document.str('episode_name');
    final number = resolveEpisodeNumber(
      declared:
          document.integer('episode_number') ?? document.integer('number'),
      title: rawTitle,
      key: id,
      fallbackIndex: i + 1,
    );
    final episode = Episode(
      ref: EpisodeRef(
        sourceId: sourceId,
        animeKey: animeKey,
        animePath: animePath,
        key: id,
      ),
      number: number,
      title: rawTitle,
      thumbnailUrl:
          document.str('image_url') ??
          document.str('image_uri') ??
          document.str('thumbnail') ??
          document.str('thumb_uri') ??
          document.str('image') ??
          document.str('cover_uri'),
      releasedAt: DateTime.tryParse(
        document.str('created_at') ??
            document.str('released_at') ??
            document.str('date') ??
            '',
      ),
      introStartSeconds:
          document.integer('intro_start') ?? document.integer('opening_start'),
      introEndSeconds:
          document.integer('intro_end') ?? document.integer('opening_end'),
      duration: parseSourceDuration(
        document['duration_seconds'] ??
            document['episode_duration'] ??
            document['runtime'] ??
            document['duration'],
      ),
    );
    episodes.add(episode.toJson());
  }
  return episodes;
}
