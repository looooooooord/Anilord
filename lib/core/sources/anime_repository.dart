import 'dart:async';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/settings/adult_content.dart';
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
import 'package:anilord/core/sources/stream_resolver.dart';
import 'package:anilord/core/sources/support/content_cache.dart';
import 'package:anilord/core/sources/support/cover_placeholder.dart';
import 'package:anilord/core/sources/support/recommendations.dart';
import 'package:anilord/core/sources/support/source_network.dart';
import 'package:anilord/core/sources/support/source_timing.dart';
import 'package:anilord/core/sources/support/title_normalization.dart';
import 'package:flutter/foundation.dart';

/// The single entry point the interface uses for every catalogue.
///
/// Calls fan out to the catalogues in parallel. Each call has its own
/// timeout, its own error handling and one retry, so a failing or slow
/// catalogue never blocks, delays or empties the results of the others.
class AnimeRepository {
  AnimeRepository({
    required List<AnimeSource> sources,
    ContentCache? cache,
    SourceNetwork? network,
    this.timeout = const Duration(seconds: 10),
    ContentGate Function()? gate,
    this.onFeedSource,
  }) : _sources = List<AnimeSource>.unmodifiable(sources),
       _gateOf = gate ?? (() => ContentGate.open),
       _contentCache = cache ?? ContentCache(),
       _network = network ?? SourceNetwork();

  final List<AnimeSource> _sources;
  final ContentGate Function() _gateOf;
  final ContentCache _contentCache;
  final SourceNetwork _network;
  final Duration timeout;

  /// Reports one catalogue's first-page feed answer for diagnostics. The id
  /// stays inside the app and is never shown to the user.
  final void Function(String sourceId, bool ok, int items)? onFeedSource;

  /// Cache namespace/key scope: enabled sources plus the +18 gate state, so a
  /// disabled source or a hidden work can never be served from a stale key.
  String get _scopeKey {
    final List<String> ids = <String>[
      for (final AnimeSource s in _sources) s.id,
    ]..sort();
    return '${ids.join(',')}|${gate.hidesAdult ? 'adultHidden' : 'adultOpen'}';
  }

  String _sourceNamespace(String sourceId) => 'source:$sourceId';

  String _detailsCacheKey(AnimeRef ref) =>
      'details|${ref.key}|${ref.path ?? ''}|${gate.hidesAdult}';

  String _episodesCacheKey(AnimeRef ref) =>
      'episodes|${ref.key}|${ref.path ?? ''}|${gate.hidesAdult}';

  String _recCacheKey(AnimeRef ref) =>
      'rec|${ref.key}|${ref.path ?? ''}|${gate.hidesAdult}';

  String _searchCacheKey(String query, AnimeFilters filters) =>
      '${query.trim()}|${filters.toJson()}|$_scopeKey';

  /// The account's content gate, read on every use so a toggle applies at
  /// once instead of waiting for a new repository.
  ContentGate get gate => _gateOf();

  /// The one resolver every player and download reads streams from.
  late final StreamResolver resolver = StreamResolver(load: servers);

  late _Feed<LatestEpisode> _latest = _newLatestFeed();

  late _Feed<AnimeSummary> _featured = _newFeaturedFeed();

  _Feed<AnimeSummary>? _searchFeed;
  String _searchKey = '';

  _Feed<LatestEpisode> _newLatestFeed() => _Feed<LatestEpisode>(
    this,
    (source, page) => source.getLatestEpisodes(page),
    feedKey: 'latest|$_scopeKey',
    latest: true,
    dateOf: (item) => item.releasedAt,
    keyOf: (item) => item.episodeRef.opaque,
    visible: (item) => gate.allows(genres: item.genres, title: item.animeTitle),
  );

  _Feed<AnimeSummary> _newFeaturedFeed() => _Feed<AnimeSummary>(
    this,
    (source, page) => source.getFeatured(page),
    feedKey: 'featured|$_scopeKey',
    keyOf: (item) => item.ref.opaque,
    visible: (item) => gate.allows(genres: item.genres, title: item.title),
  );

  /// Drops every in-memory answer and page cursor, so the next request reads
  /// the catalogues afresh. Used by «مسح ذاكرة التخزين المؤقت».
  void clearCaches() {
    _contentCache.clearMemory();
    unawaited(_contentCache.clear());
    _network.reset();
    resolver.clear();
    CoverPlaceholderDetector.instance.reset();
    _latest = _newLatestFeed();
    _featured = _newFeaturedFeed();
    _searchFeed = null;
    _searchKey = '';
  }

  /// Writes the main in-memory collection sizes to the hidden diagnostics log.
  void logCollectionSizes() {
    final Map<String, int> cover = CoverPlaceholderDetector.instance.sizes;
    DiagnosticsLog.instance.event(
      'memory',
      'cache entries=${_contentCache.memoryEntryCount}/'
          '${_contentCache.diskEntryCount} bytes=${_contentCache.estimatedMemoryBytes} '
          'indexWrites=${_contentCache.indexWriteCount} '
          'coverFailed=${cover['failed']} coverTiny=${cover['tinyOrBlank']} '
          'coverUrls=${cover['trackedUrls']}',
    );
  }

  /// Cancels every in-flight request that carries [tag] and lets the tag be
  /// used again afterwards.
  void cancelTag(String tag) {
    _network.cancelTag(tag);
    _network.releaseTag(tag);
  }

  /// Lets a cancelled tag be used again by a later subscription.
  void releaseTag(String tag) => _network.releaseTag(tag);

  /// Releases a cancelled search tag from the shared request gate.
  void releaseSearchTag(String tag) => _network.releaseTag(tag);

  /// Cancels a superseded search: its in-flight HTTP calls are aborted and its
  /// queued work never starts.
  void cancelSearchTag(String tag) => cancelTag(tag);

  /// Flushes the content cache index early (app pause).
  Future<void> flushCache() => _contentCache.flush();

  /// Cache size on disk, measured off the main isolate.
  Future<int> cacheSizeBytes() => _contentCache.diskSizeBytes();

  /// Clears every cached content entry (memory + disk) and returns bytes freed.
  Future<int> clearCacheAndMeasure() async {
    final int freed = await _contentCache.clearAllAndMeasure();
    clearCaches();
    return freed;
  }

  /// Purges every cached record that belongs to a removed catalogue, in
  /// memory and on disk, without touching the live catalogues' caches.
  Future<void> purgeSourceCache(String sourceId) async {
    await _contentCache.clear(namespace: _sourceNamespace(sourceId));
    await _contentCache.purgeContaining(sourceId);
    resolver.clear();
    _searchFeed = null;
    _searchKey = '';
    _latest = _newLatestFeed();
    _featured = _newFeaturedFeed();
  }

  /// The catalogues behind this repository.
  List<AnimeSource> get sources => _sources;

  Future<PagedResult<LatestEpisode>> latestEpisodes({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final PagedResult<LatestEpisode>? cached = await cachedLatest();
      if (cached != null && cached.items.isNotEmpty) {
        final CacheRecord<List<LatestEpisode>>? fresh = await
            _readLatestCache();
        if (fresh != null &&
            fresh.isFresh(ContentCacheKind.latest, DateTime.now())) {
          return cached;
        }
      }
    }
    final PagedResult<LatestEpisode> result = await _latest.load(next: false);
    if (result.items.isNotEmpty) {
      unawaited(_writeLatestCache(result));
      return result;
    }
    // A failed live request still leaves the last usable page, so a temporary
    // outage is not reported as an empty feed.
    final PagedResult<LatestEpisode>? fallback = await cachedLatest();
    return fallback ?? result;
  }

  Future<void> _writeLatestCache(PagedResult<LatestEpisode> snapshot) =>
      _contentCache.write(
        'feed',
        'latest|$_scopeKey',
        snapshot.items,
        (Object value) => <String, Object?>{
          'items': <Map<String, Object?>>[
            for (final LatestEpisode item in value as List<LatestEpisode>)
              item.toJson(),
          ],
        },
      );

  Future<CacheRecord<List<LatestEpisode>>?> _readLatestCache() =>
      _contentCache.read<List<LatestEpisode>>(
        'feed',
        'latest|$_scopeKey',
        (Map<String, Object?> json) => <LatestEpisode>[
          for (final Object? item
              in (json['items'] as List? ?? const <Object?>[]))
            if (item is Map)
              LatestEpisode.fromJson(item.cast<String, Object?>()),
        ],
      );

  /// The newest episodes, emitted once per catalogue the moment it answers.
  ///
  /// The first page saved by the previous session is emitted before any
  /// request, then replaced by the live answer, so the list paints at once.
  Stream<PagedResult<LatestEpisode>> latestBatches({String? cancelTag}) async* {
    if (cancelTag != null) _network.releaseTag(cancelTag);
    try {
      final PagedResult<LatestEpisode>? cached = await cachedLatest();
      if (cached != null) yield cached;
      yield* _latest.batches(
        cancelTag: cancelTag,
        onFirstPage: (PagedResult<LatestEpisode> snapshot) =>
            _contentCache.write('feed', 'latest|$_scopeKey', <String, Object?>{
              'items': <Map<String, Object?>>[
                for (final LatestEpisode item in snapshot.items) item.toJson(),
              ],
            }, (Object value) => value as Map<String, Object?>),
      );
    } finally {
      if (cancelTag != null) _network.releaseTag(cancelTag);
    }
  }

  /// The first page of the latest feed stored by an earlier session.
  Future<PagedResult<LatestEpisode>?> cachedLatest() async {
    final CacheRecord<List<LatestEpisode>>? record = await _readLatestCache();
    if (record == null ||
        !record.isUsable(ContentCacheKind.latest, DateTime.now())) {
      return null;
    }
    final List<LatestEpisode> items = <LatestEpisode>[
      for (final LatestEpisode item in record.value)
        if (gate.allows(genres: item.genres, title: item.animeTitle)) item,
    ];
    if (items.isEmpty) return null;
    return PagedResult<LatestEpisode>(items: items, hasNextPage: true);
  }

  Future<PagedResult<LatestEpisode>> nextLatestEpisodes({String? cancelTag}) =>
      _latest.load(next: true, cancelTag: cancelTag);

  bool get hasMoreLatestEpisodes => _latest.hasMore;

  Future<PagedResult<AnimeSummary>> featured() async {
    final CacheRecord<List<AnimeSummary>>? fresh = await _contentCache
        .readFresh(
          'feed',
          'featured|$_scopeKey',
          (Map<String, Object?> json) => <AnimeSummary>[
            for (final Object? item
                in (json['items'] as List? ?? const <Object?>[]))
              if (item is Map)
                AnimeSummary.fromJson(item.cast<String, Object?>()),
          ],
          ContentCacheKind.featured,
        );
    if (fresh != null) {
      return PagedResult<AnimeSummary>(
        items: gate.filter(fresh.value),
        hasNextPage: true,
      );
    }
    return _featured.load(next: false);
  }

  Future<void> _writeFeaturedCache(List<AnimeSummary> items) =>
      _contentCache.write(
        'feed',
        'featured|$_scopeKey',
        items,
        (Object value) => <String, Object?>{
          'items': <Map<String, Object?>>[
            for (final AnimeSummary item in value as List<AnimeSummary>)
              item.toJson(),
          ],
        },
      );

  Future<CacheRecord<List<AnimeSummary>>?> _readFeaturedCache() =>
      _contentCache.read<List<AnimeSummary>>(
        'feed',
        'featured|$_scopeKey',
        (Map<String, Object?> json) => <AnimeSummary>[
          for (final Object? item
              in (json['items'] as List? ?? const <Object?>[]))
            if (item is Map)
              AnimeSummary.fromJson(item.cast<String, Object?>()),
        ],
      );

  /// The featured titles, emitted once per catalogue the moment it answers,
  /// after the first page saved by the previous session.
  Stream<PagedResult<AnimeSummary>> featuredBatches({String? cancelTag}) async* {
    if (cancelTag != null) _network.releaseTag(cancelTag);
    try {
      final PagedResult<AnimeSummary>? cached = await cachedFeatured();
      if (cached != null) yield cached;
      yield* _featured.batches(
        cancelTag: cancelTag,
        onFirstPage: (PagedResult<AnimeSummary> snapshot) =>
            _writeFeaturedCache(snapshot.items),
      );
    } finally {
      if (cancelTag != null) _network.releaseTag(cancelTag);
    }
  }

  /// The first page of the featured feed stored by an earlier session.
  Future<PagedResult<AnimeSummary>?> cachedFeatured() async {
    final CacheRecord<List<AnimeSummary>>? record = await _readFeaturedCache();
    if (record == null ||
        !record.isUsable(ContentCacheKind.featured, DateTime.now())) {
      return null;
    }
    final List<AnimeSummary> items = gate.filter(record.value);
    if (items.isEmpty) return null;
    return PagedResult<AnimeSummary>(items: items, hasNextPage: true);
  }

  Future<PagedResult<AnimeSummary>> nextFeatured({String? cancelTag}) =>
      _featured.load(next: true, cancelTag: cancelTag);

  bool get hasMoreFeatured => _featured.hasMore;

  Future<PagedResult<AnimeSummary>> search(
    String query,
    AnimeFilters filters,
  ) async {
    final key = '${query.trim()}|${filters.toJson()}';
    final List<AnimeSummary>? cached = await cachedSearchAsync(query, filters);
    if (cached != null) {
      return PagedResult<AnimeSummary>(items: cached, hasNextPage: false);
    }
    _ensureSearchFeed(key, query, filters);
    final PagedResult<AnimeSummary> result = await _searchFeed!.load(
      next: false,
    );
    if (result.items.isNotEmpty) {
      unawaited(_writeSearchCache(query, filters, result.items));
    }
    return result;
  }

  void _ensureSearchFeed(String key, String query, AnimeFilters filters) {
    if (key != _searchKey || _searchFeed == null) {
      _searchKey = key;
      _searchFeed = _Feed<AnimeSummary>(
        this,
        (source, page) => source.search(query, filters, page),
        feedKey: 'search|$key|$_scopeKey',
        keyOf: (item) => item.ref.opaque,
        visible: (item) => gate.allows(genres: item.genres, title: item.title),
      );
    }
  }

  /// The same query, streamed: the first catalogue to answer is shown at
  /// once and the later ones are appended as they arrive.
  Stream<PagedResult<AnimeSummary>> searchBatches(
    String query,
    AnimeFilters filters,
  ) {
    final key = '${query.trim()}|${filters.toJson()}';
    _ensureSearchFeed(key, query, filters);
    return _searchFeed!.batches(
      onFirstPage: (PagedResult<AnimeSummary> snapshot) async {
        if (snapshot.items.isNotEmpty) {
          await _writeSearchCache(query, filters, snapshot.items);
        }
      },
    );
  }

  Future<PagedResult<AnimeSummary>> nextSearch() {
    final feed = _searchFeed;
    if (feed == null) {
      return Future<PagedResult<AnimeSummary>>.value(const PagedResult.empty());
    }
    return feed.load(next: true);
  }

  bool get hasMoreSearch => _searchFeed?.hasMore ?? false;

  /// One title picked at random from the effective catalogues.
  ///
  /// It walks the featured pages so the pool is wider than a single screen,
  /// applies the active filters to each candidate, and never returns one of
  /// [exclude] (the titles shown by the previous shuffles).
  Future<AnimeSummary?> randomTitle({
    AnimeFilters filters = const AnimeFilters(),
    Set<String> exclude = const <String>{},
    int pages = 3,
  }) async {
    final List<AnimeSummary> pool = <AnimeSummary>[];
    final Set<String> seen = <String>{};
    for (var page = 0; page < pages; page++) {
      final PagedResult<AnimeSummary> result = page == 0
          ? await featured()
          : await nextFeatured();
      for (final AnimeSummary item in result.items) {
        if (!seen.add(item.ref.opaque)) continue;
        if (exclude.contains(item.ref.opaque)) continue;
        if (!filters.matches(
          item,
          const FilterCapabilities(genres: true, sort: true),
        )) {
          continue;
        }
        if (!gate.allows(genres: item.genres, title: item.title)) continue;
        pool.add(item);
      }
      if (!result.hasNextPage) break;
    }
    if (pool.isEmpty) return null;
    return pool[DateTime.now().microsecondsSinceEpoch % pool.length];
  }

  /// Reads the details of [ref] from its own catalogue.
  ///
  /// A fresh cache entry answers immediately. A stale one answers immediately
  /// too and refreshes quietly in the background.
  Future<AnimeDetails> details(AnimeRef ref, {String? cancelTag}) async {
    final source = _sourceOf(ref.sourceId);
    if (source == null) throw const NotFoundFailure();
    final String namespace = _sourceNamespace(ref.sourceId);
    final String cacheKey = _detailsCacheKey(ref);
    final CacheRecord<AnimeDetails>? cached = await _contentCache
        .read<AnimeDetails>(namespace, cacheKey, AnimeDetails.fromJson);
    if (cached != null &&
        cached.isUsable(ContentCacheKind.details, DateTime.now())) {
      if (gate.hidesSummary(cached.value.summary)) {
        throw const RestrictedContentFailure();
      }
      if (!cached.isFresh(ContentCacheKind.details, DateTime.now())) {
        unawaited(
          _refreshDetails(source, ref, namespace, cacheKey, cancelTag),
        );
      }
      return cached.value;
    }
    final AnimeDetails details = await _attemptOrThrow(
      source,
      () => source.getDetails(ref),
      'details',
      cancelTag: cancelTag,
    );
    return _acceptDetails(details, namespace, cacheKey);
  }

  Future<AnimeDetails> _acceptDetails(
    AnimeDetails details,
    String namespace,
    String cacheKey,
  ) async {
    // A deep link, a notification or an old route can carry any handle: the
    // gate answers before the page is allowed to exist.
    if (gate.hidesSummary(details.summary)) {
      throw const RestrictedContentFailure();
    }
    final AnimeDetails allowed = details.related.isEmpty
        ? details
        : details.copyWith(related: gate.filter(details.related));
    unawaited(
      _contentCache.write(
        namespace,
        cacheKey,
        allowed,
        (Object value) => (value as AnimeDetails).toJson(),
      ),
    );
    return allowed;
  }

  Future<void> _refreshDetails(
    AnimeSource source,
    AnimeRef ref,
    String namespace,
    String cacheKey,
    String? cancelTag,
  ) async {
    try {
      final AnimeDetails fresh = await _attemptOrThrow(
        source,
        () => source.getDetails(ref),
        'details',
        cancelTag: cancelTag,
      );
      await _acceptDetails(fresh, namespace, cacheKey);
    } on Object catch (error) {
      _log(source, 'details', error);
    }
  }

  /// Titles that belong with [subject] when its own catalogue published no
  /// related list: the strict recommendation ranking (franchise first, then
  /// same-source genre overlap above the threshold). Nothing unrelated is
  /// used as filler.
  Future<List<AnimeSummary>> similarTitles(
    AnimeSummary subject, {
    int limit = 10,
  }) async {
    final List<AnimeSummary> pool;
    try {
      pool = (await featured()).items;
    } on Object {
      return const <AnimeSummary>[];
    }
    final RecommendationGroups groups = buildRecommendationGroups(
      subject: AnimeDetails(summary: subject),
      sameSourceCandidates: pool,
      otherSourceCandidates: const <AnimeSummary>[],
      gate: gate,
      limit: limit,
    );
    return groups.merged;
  }

  /// Cached first-page results for one query, if present and fresh in memory.
  List<AnimeSummary>? cachedSearch(String query, AnimeFilters filters) {
    final String key = _searchCacheKey(query, filters);
    final List<AnimeSummary>? memory = _contentCache
        .peekMemory<List<AnimeSummary>>('search', key);
    if (memory != null) return gate.filter(memory).toList(growable: false);
    return null;
  }

  /// Cached first-page results for one query, memory first, then disk.
  Future<List<AnimeSummary>?> cachedSearchAsync(
    String query,
    AnimeFilters filters,
  ) async {
    final String key = _searchCacheKey(query, filters);
    final CacheRecord<List<AnimeSummary>>? record = await _contentCache
        .readFresh<List<AnimeSummary>>(
          'search',
          key,
          _decodeSummaries,
          ContentCacheKind.search,
        );
    if (record == null) return null;
    final List<AnimeSummary> items = gate
        .filter(record.value)
        .toList(growable: false);
    return items.isEmpty ? null : items;
  }

  static List<AnimeSummary> _decodeSummaries(
    Map<String, Object?> json,
  ) => <AnimeSummary>[
    for (final Object? item in (json['items'] as List? ?? const <Object?>[]))
      if (item is Map) AnimeSummary.fromJson(item.cast<String, Object?>()),
  ];

  Future<void> _writeSearchCache(
    String query,
    AnimeFilters filters,
    List<AnimeSummary> items,
  ) => _contentCache.write(
    'search',
    _searchCacheKey(query, filters),
    <AnimeSummary>[...items],
    (Object value) => <String, Object?>{
      'items': <Map<String, Object?>>[
        for (final AnimeSummary item in value as List<AnimeSummary>)
          item.toJson(),
      ],
    },
  );

  /// One event per source, as soon as that source answers or fails. Each
  /// source is independent and has a short timeout; the slowest source never
  /// holds back the others.
  Stream<SearchSourceEvent> searchEvents(
    String query,
    AnimeFilters filters, {
    String? cancelTag,
  }) {
    final List<AnimeSource> active = _sources;
    final StreamController<SearchSourceEvent> controller =
        StreamController<SearchSourceEvent>();
    if (active.isEmpty) {
      unawaited(controller.close());
      return controller.stream;
    }
    final Map<String, List<AnimeSummary>> bySource =
        <String, List<AnimeSummary>>{};
    if (cancelTag != null) _network.releaseTag(cancelTag);
    var remaining = active.length;
    var closed = false;
    var cancelled = false;
    controller.onCancel = () {
      closed = true;
      cancelled = true;
      if (cancelTag != null) _network.cancelTag(cancelTag);
    };
    for (final AnimeSource source in active) {
      unawaited(() async {
        SearchSourceEvent event;
        try {
          final PagedResult<AnimeSummary> result = await _network
              .run<PagedResult<AnimeSummary>>(
                sourceId: source.id,
                operation: 'search',
                dedupeKey: '${query.trim()}|${filters.toJson()}|$_scopeKey',
                cancelTag: cancelTag,
                timeout: const Duration(seconds: 6),
                run: () => timedSource(
                  source.id,
                  'search',
                  () => source.search(query, filters, 0),
                ),
              );
          final List<AnimeSummary> items = gate
              .filter(result.items)
              .toList(growable: false);
          if (cancelTag != null && _network.isTagCancelled(cancelTag)) {
            throw const RequestCancelledFailure();
          }
          bySource[source.id] = items;
          event = SearchSourceEvent(source.id, items: items);
        } on RequestCancelledFailure {
          cancelled = true;
          remaining--;
          if (remaining == 0 && !controller.isClosed) {
            await controller.close();
          }
          return;
        } on Object catch (error) {
          _log(source, 'search', error);
          event = SearchSourceEvent.failure(source.id);
        }
        remaining--;
        if (!closed && !controller.isClosed) controller.add(event);
        if (remaining == 0) {
          if (cancelTag != null) _network.releaseTag(cancelTag);
          final List<AnimeSummary> merged = <AnimeSummary>[
            for (final List<AnimeSummary> items in bySource.values) ...items,
          ];
          if (merged.isNotEmpty && !closed && !cancelled) {
            unawaited(_writeSearchCache(query, filters, merged));
          }
          if (!controller.isClosed) await controller.close();
        }
      }());
    }
    return controller.stream;
  }

  static List<String> _baseQueries(AnimeSummary summary) {
    final List<String> queries = <String>[];
    final Set<String> seen = <String>{};
    void add(String raw) {
      final String trimmed = raw.trim();
      if (trimmed.isEmpty) return;
      final String key = trimmed.toLowerCase();
      if (seen.add(key)) queries.add(trimmed);
    }

    add(parseTitle(summary.title).queryTitle);
    final String? alternative = summary.alternativeTitle;
    if (alternative != null) add(parseTitle(alternative).queryTitle);
    return queries;
  }

  Future<List<AnimeSummary>> _quickSearch(
    AnimeSource source,
    String query, {
    String? cancelTag,
  }) async {
    try {
      final PagedResult<AnimeSummary> result = await _network
          .run<PagedResult<AnimeSummary>>(
            sourceId: source.id,
            operation: 'related',
            priority: RequestPriority.prefetch,
            dedupeKey: '$query|$_scopeKey',
            cancelTag: cancelTag,
            timeout: const Duration(seconds: 5),
            run: () => timedSource(
              source.id,
              'related',
              () => source.search(query, const AnimeFilters(), 0),
            ),
          );
      return gate.filter(result.items).toList(growable: false);
    } on Object catch (error) {
      _log(source, 'related', error);
      return const <AnimeSummary>[];
    }
  }

  /// The «قد يعجبك أيضاً» shelf as progressive snapshots.
  ///
  /// A cached list is emitted at once. The current source is ranked first and
  /// emitted immediately; other sources are searched in parallel for dubbed,
  /// alternative versions and appended. Similar works fill only the remaining
  /// slots under six, after the franchise groups.
  Stream<RecommendationsSnapshot> recommendationBatches(
    AnimeRef ref, {
    String? cancelTag,
  }) async* {
    final AnimeSource? source = _sourceOf(ref.sourceId);
    if (source == null) return;

    final String namespace = _sourceNamespace(ref.sourceId);
    final String cacheKey = _recCacheKey(ref);
    List<AnimeSummary> cached = const <AnimeSummary>[];
    final CacheRecord<List<AnimeSummary>>? record = await _contentCache
        .read<List<AnimeSummary>>(namespace, cacheKey, _decodeSummaries);
    if (record != null &&
        record.isUsable(ContentCacheKind.recommendations, DateTime.now())) {
      cached = gate.filter(record.value).toList(growable: false);
    }
    if (cached.isNotEmpty) {
      yield RecommendationsSnapshot(items: cached, done: false);
    }

    final AnimeDetails details;
    try {
      details = await this.details(ref, cancelTag: cancelTag);
    } on Object {
      if (cached.isNotEmpty) {
        yield RecommendationsSnapshot(items: cached, done: true);
      }
      return;
    }
    final AnimeSummary subject = details.summary;
    final List<String> queries = _baseQueries(subject);

    // Fast path: source relation data plus a title search in the same source.
    final Map<String, AnimeSummary> poolByRef = <String, AnimeSummary>{};
    for (final AnimeSummary item in details.related) {
      if (item.ref == ref) continue;
      poolByRef[item.ref.opaque] = item;
    }
    if (queries.isNotEmpty) {
      final List<List<AnimeSummary>> found = await Future.wait(
        queries.map(
          (String query) => _quickSearch(source, query, cancelTag: cancelTag),
        ),
      );
      for (final List<AnimeSummary> list in found) {
        for (final AnimeSummary item in list) {
          poolByRef[item.ref.opaque] = item;
        }
      }
    }
    final List<AnimeSummary> pool = poolByRef.values.toList(growable: false);
    final List<AnimeSummary> sameSource = rankSameSourceFranchise(
      subject: details,
      candidates: pool,
      gate: gate,
      limit: 12,
    );
    final List<AnimeSummary> shown = <AnimeSummary>[...sameSource];
    if (sameSource.isNotEmpty) {
      yield RecommendationsSnapshot(
        items: List<AnimeSummary>.of(shown),
        done: false,
      );
    }

    // Other sources, in parallel: only same-franchise dubbed/alt versions.
    final List<AnimeSource> others = <AnimeSource>[
      for (final AnimeSource item in _sources)
        if (item.id != source.id) item,
    ];
    final Map<String, AnimeSummary> otherByRef = <String, AnimeSummary>{};
    if (others.isNotEmpty && queries.isNotEmpty) {
      final List<List<List<AnimeSummary>>> lists = await Future.wait(
        others.map((AnimeSource other) async {
          return Future.wait(
            queries.map((String query) => _quickSearch(other, query)),
          );
        }),
      );
      for (final List<List<AnimeSummary>> sourceLists in lists) {
        for (final List<AnimeSummary> list in sourceLists) {
          for (final AnimeSummary item in list) {
            otherByRef[item.ref.opaque] = item;
          }
        }
      }
    }
    final List<AnimeSummary> otherSources = rankOtherSourceVersions(
      subject: details,
      candidates: otherByRef.values,
      exclude: shown,
      gate: gate,
      limit: 12,
    );
    if (otherSources.isNotEmpty) {
      for (final AnimeSummary item in otherSources) {
        if (shown.every(
          (AnimeSummary shownItem) => shownItem.ref != item.ref,
        )) {
          shown.add(item);
        }
      }
      yield RecommendationsSnapshot(
        items: List<AnimeSummary>.of(shown),
        done: false,
      );
    }

    List<AnimeSummary> similar = const <AnimeSummary>[];
    if (shown.length < 6) {
      similar = rankSimilar(
        subject: details,
        candidates: pool,
        exclude: shown,
        gate: gate,
        limit: 12 - shown.length,
      );
    }
    final List<AnimeSummary> finalItems = <AnimeSummary>[...shown, ...similar];
    if (finalItems.isNotEmpty) {
      unawaited(
        _contentCache.write(
          namespace,
          cacheKey,
          finalItems,
          (Object value) => <String, Object?>{
            'items': <Map<String, Object?>>[
              for (final AnimeSummary item in value as List<AnimeSummary>)
                item.toJson(),
            ],
          },
        ),
      );
      yield RecommendationsSnapshot(items: finalItems, done: true);
    } else if (cached.isNotEmpty) {
      // A refresh that found nothing does not erase what was shown before.
      yield RecommendationsSnapshot(items: cached, done: true);
    } else {
      yield const RecommendationsSnapshot(items: <AnimeSummary>[], done: true);
    }
  }

  /// Reads the episodes of [ref] from its own catalogue.
  ///
  /// A cached list answers at once (stale-while-revalidate).
  Future<List<Episode>> episodes(AnimeRef ref, {String? cancelTag}) async {
    final source = _sourceOf(ref.sourceId);
    if (source == null) throw const NotFoundFailure();
    final String namespace = _sourceNamespace(ref.sourceId);
    final String cacheKey = _episodesCacheKey(ref);
    final CacheRecord<List<Episode>>? cached = await _contentCache
        .read<List<Episode>>(
          namespace,
          cacheKey,
          (Map<String, Object?> json) => <Episode>[
            for (final Object? item
                in (json['items'] as List? ?? const <Object?>[]))
              if (item is Map) Episode.fromJson(item.cast<String, Object?>()),
          ],
        );
    if (cached != null &&
        cached.isUsable(ContentCacheKind.episodes, DateTime.now())) {
      if (!cached.isFresh(ContentCacheKind.episodes, DateTime.now())) {
        unawaited(
          _refreshEpisodes(source, ref, namespace, cacheKey, cancelTag),
        );
      }
      return cached.value;
    }
    final List<Episode> episodes = await _attemptOrThrow(
      source,
      () => source.getEpisodes(ref),
      'episodes',
      cancelTag: cancelTag,
    );
    await _storeEpisodes(namespace, cacheKey, episodes);
    return episodes;
  }

  Future<void> _storeEpisodes(
    String namespace,
    String cacheKey,
    List<Episode> episodes,
  ) => _contentCache.write(
    namespace,
    cacheKey,
    episodes,
    (Object value) => <String, Object?>{
      'items': <Map<String, Object?>>[
        for (final Episode episode in value as List<Episode>) episode.toJson(),
      ],
    },
  );

  Future<void> _refreshEpisodes(
    AnimeSource source,
    AnimeRef ref,
    String namespace,
    String cacheKey,
    String? cancelTag,
  ) async {
    try {
      final List<Episode> fresh = await _attemptOrThrow(
        source,
        () => source.getEpisodes(ref),
        'episodes',
        cancelTag: cancelTag,
      );
      await _storeEpisodes(namespace, cacheKey, fresh);
    } on Object catch (error) {
      _log(source, 'episodes', error);
    }
  }

  /// Reads the mirrors of [ref] from its own catalogue, ordered by
  /// reliability and quality; the interface numbers them.
  Future<List<VideoServer>> servers(
    EpisodeRef ref, {
    String? cancelTag,
  }) async {
    final source = _sourceOf(ref.sourceId);
    if (source == null) throw const NotFoundFailure();
    // Playback is waiting on this call, so it gets a shorter deadline and one
    // retry instead of the full feed budget.
    final servers = await _attemptOrThrow(
      source,
      () => source.getServers(ref),
      'servers',
      cancelTag: cancelTag,
      timeout: const Duration(seconds: 8),
      attempts: 2,
    );
    if (servers.isEmpty) throw const NoServersFailure();
    return [...servers]..sort(_compareServers);
  }

  /// Every mirror of [ref] whose renditions were verified as final media.
  ///
  /// [refresh] is used after a signed URL expired; the answer is cached for a
  /// few minutes otherwise.
  Future<List<ResolvedServer>> resolvedServers(
    EpisodeRef ref, {
    bool refresh = false,
    ResolvedServersUpdate? onUpdate,
    Duration? probeTimeout,
  }) => resolver.resolve(
    ref,
    refresh: refresh,
    onUpdate: onUpdate,
    probeTimeout: probeTimeout,
  );

  AnimeSource? _sourceOf(String sourceId) {
    for (final source in _sources) {
      if (source.id == sourceId) return source;
    }
    return null;
  }

  /// Runs one catalogue call through the shared request gate. Returns null so
  /// a feed can skip the catalogue silently; the gate handles retries,
  /// timeouts, rate limits and the circuit breaker.
  Future<T?> _attempt<T extends Object>(
    AnimeSource source,
    Future<T> Function() call,
    String step, {
    String? dedupeKey,
    RequestPriority priority = RequestPriority.visible,
    String? cancelTag,
    Duration? timeout,
  }) async {
    try {
      return await _network.run<T>(
        sourceId: source.id,
        operation: step,
        dedupeKey: dedupeKey,
        cancelTag: cancelTag,
        priority: priority,
        timeout: timeout ?? this.timeout,
        run: () => timedSource(source.id, step, call),
      );
    } on Object catch (error) {
      _log(source, step, error);
      return null;
    }
  }

  /// Runs one catalogue call through the shared request gate, then reports
  /// the failure as one of the generic, localised types.
  Future<T> _attemptOrThrow<T extends Object>(
    AnimeSource source,
    Future<T> Function() call,
    String step, {
    RequestPriority priority = RequestPriority.visible,
    Duration? timeout,
    int? attempts,
    String? cancelTag,
  }) async {
    try {
      return await _network.run<T>(
        sourceId: source.id,
        operation: step,
        priority: priority,
        timeout: timeout ?? this.timeout,
        attempts: attempts,
        cancelTag: cancelTag,
        run: () => timedSource(source.id, step, call),
      );
    } on Object catch (error) {
      _log(source, step, error);
      throw animeFailureFrom(error);
    }
  }

  static int _compareServers(VideoServer a, VideoServer b) {
    final left = a.best;
    final right = b.best;
    if (left == null) return 1;
    if (right == null) return -1;
    final byFormat = _formatRank(left.format)
        .compareTo(_formatRank(right.format));
    if (byFormat != 0) return byFormat;
    return right.qualityRank.compareTo(left.qualityRank);
  }

  static int _formatRank(VideoFormat format) => switch (format) {
    VideoFormat.hls => 0,
    VideoFormat.dash => 1,
    VideoFormat.mp4 => 2,
    VideoFormat.other => 3,
  };

  void _log(AnimeSource source, String step, Object error) {
    if (!kDebugMode) return;
    debugPrint('[source:${source.id}] $step failed with ${error.runtimeType}');
  }
}

/// One source's search answer. [failed] marks a source that did not answer.
class SearchSourceEvent {
  const SearchSourceEvent(this.sourceId, {this.items = const <AnimeSummary>[]})
    : failed = false;

  const SearchSourceEvent.failure(this.sourceId)
    : items = const <AnimeSummary>[],
      failed = true;

  final String sourceId;
  final List<AnimeSummary> items;
  final bool failed;
}

/// A snapshot of «قد يعجبك أيضاً»; [done] is true on the final answer.
class RecommendationsSnapshot {
  const RecommendationsSnapshot({required this.items, required this.done});

  final List<AnimeSummary> items;
  final bool done;
}

/// Keeps one independent page cursor per catalogue and merges the results.
class _Feed<T extends Object> {
  _Feed(
    this._repository,
    this._fetch, {
    this.feedKey = 'feed',
    this.latest = false,
    this.dateOf,
    this.visible,
    this.keyOf,
  });

  final AnimeRepository _repository;
  final Future<PagedResult<T>> Function(AnimeSource source, int page) _fetch;
  final String feedKey;

  /// Items the content gate keeps out of the feed.
  final bool Function(T item)? visible;

  /// Stable identity for de-duplication across pages of the same source.
  final String Function(T item)? keyOf;

  /// Latest feeds order globally by release date; undated items keep their
  /// position at the end.
  final bool latest;
  final DateTime? Function(T item)? dateOf;

  final Map<String, int> _cursors = <String, int>{};
  final Map<String, bool> _hasMore = <String, bool>{};
  final Map<String, List<T>> _lists = <String, List<T>>{};

  bool _hasMoreAny = false;

  bool get hasMore => _hasMoreAny;

  Future<PagedResult<T>> load({required bool next, String? cancelTag}) async {
    await Future.wait(
      _repository.sources.map((source) {
        final sourceId = source.id;
        if (next && _hasMore[sourceId] == false) {
          return Future<void>.value();
        }
        final page = next ? (_cursors[sourceId] ?? 0) + 1 : 0;
        return _run(source, page, cancelTag: cancelTag);
      }),
    );
    _hasMoreAny = _hasMore.values.any((value) => value);
    return _snapshot();
  }

  /// Reads the first page from every catalogue in parallel and emits the
  /// merged list each time one of them answers, so a slow or failing
  /// catalogue never holds back the others.
  Stream<PagedResult<T>> batches({
    Future<void> Function(PagedResult<T> snapshot)? onFirstPage,
    String? cancelTag,
  }) {
    final controller = StreamController<PagedResult<T>>();
    final int total = _repository.sources.length;
    if (total == 0) {
      unawaited(controller.close());
      return controller.stream;
    }
    var remaining = total;
    var closed = false;
    controller.onCancel = () {
      closed = true;
      if (cancelTag != null) _repository._network.cancelTag(cancelTag);
    };
    for (final source in _repository.sources) {
      unawaited(
        _run(source, 0, cancelTag: cancelTag).whenComplete(() {
          remaining--;
          if (controller.isClosed || closed) return;
          _hasMoreAny = _hasMore.values.any((value) => value);
          final PagedResult<T> snapshot = _snapshot();
          controller.add(snapshot);
          if (remaining == 0) {
            final persist = onFirstPage;
            if (persist != null) unawaited(persist(snapshot));
            unawaited(controller.close());
          }
        }),
      );
    }
    return controller.stream;
  }

  /// One catalogue, one page. Failures only stop that catalogue.
  Future<void> _run(AnimeSource source, int page, {String? cancelTag}) async {
    final sourceId = source.id;
    final result = await _repository._attempt(
      source,
      () => _fetch(source, page),
      'feed',
      dedupeKey: '$feedKey|$page',
      cancelTag: cancelTag,
      priority: page == 0 ? RequestPriority.visible : RequestPriority.prefetch,
    );
    if (page == 0) {
      _repository.onFeedSource?.call(
        sourceId,
        result != null,
        result?.items.length ?? 0,
      );
    }
    if (result == null) {
      // A catalogue that failed keeps its previous items, and no further
      // page is requested from it.
      _hasMore[sourceId] = false;
      return;
    }
    final List<T> items = visible == null
        ? result.items
        : <T>[
            for (final T item in result.items)
              if (visible!(item)) item,
          ];
    _cursors[sourceId] = page;
    _hasMore[sourceId] = result.hasNextPage;
    if (page == 0) {
      final Set<String> seen = <String>{};
      _lists[sourceId] = <T>[
        for (final T item in items)
          if (keyOf == null || seen.add(keyOf!(item))) item,
      ];
      return;
    }
    final List<T> existing = _lists[sourceId] ?? <T>[];
    final Set<String> seen = <String>{
      if (keyOf != null)
        for (final T item in existing) keyOf!(item),
    };
    _lists[sourceId] = <T>[
      ...existing,
      for (final T item in items)
        if (keyOf == null || seen.add(keyOf!(item))) item,
    ];
  }

  PagedResult<T> _snapshot() {
    final items = latest && dateOf != null ? _sortByDate() : _interleave();
    return PagedResult<T>(items: items, hasNextPage: _hasMoreAny);
  }

  List<T> _interleave() {
    final output = <T>[];
    var index = 0;
    var added = true;
    while (added) {
      added = false;
      for (final source in _repository.sources) {
        final list = _lists[source.id];
        if (list == null || index >= list.length) continue;
        output.add(list[index]);
        added = true;
      }
      index++;
    }
    return output;
  }

  List<T> _sortByDate() {
    final dateOf = this.dateOf!;
    final List<T> interleaved = _interleave();
    final entries = <({int position, T item})>[];
    var position = 0;
    for (final T item in interleaved) {
      entries.add((position: position++, item: item));
    }
    entries.sort((a, b) {
      final DateTime? left = dateOf(a.item);
      final DateTime? right = dateOf(b.item);
      if (left != null && right != null) {
        final int byDate = right.compareTo(left);
        if (byDate != 0) return byDate;
      } else if (left != null) {
        return -1;
      } else if (right != null) {
        return 1;
      }
      return a.position.compareTo(b.position);
    });
    return <T>[for (final entry in entries) entry.item];
  }
}
