import 'dart:async';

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
import 'package:anilord/core/sources/support/feed_cache.dart';
import 'package:anilord/core/sources/support/recommendations.dart';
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
    FeedCache? feedCache,
    this.timeout = const Duration(seconds: 15),
    ContentGate Function()? gate,
  }) : _sources = List<AnimeSource>.unmodifiable(sources),
       _gateOf = gate ?? (() => ContentGate.open),
       _feedCache = feedCache ?? FeedCache();

  final List<AnimeSource> _sources;
  final ContentGate Function() _gateOf;
  final FeedCache _feedCache;
  final Duration timeout;

  /// The account's content gate, read on every use so a toggle applies at
  /// once instead of waiting for a new repository.
  ContentGate get gate => _gateOf();

  /// The one resolver every player and download reads streams from.
  late final StreamResolver resolver = StreamResolver(load: servers);

  static const Duration _cacheTtl = Duration(minutes: 10);
  static const int _cacheLimit = 200;
  final Map<String, _CacheEntry> _cache = <String, _CacheEntry>{};

  late _Feed<LatestEpisode> _latest = _newLatestFeed();

  late _Feed<AnimeSummary> _featured = _newFeaturedFeed();

  _Feed<AnimeSummary>? _searchFeed;
  String _searchKey = '';

  _Feed<LatestEpisode> _newLatestFeed() => _Feed<LatestEpisode>(
    this,
    (source, page) => source.getLatestEpisodes(page),
    latest: true,
    dateOf: (item) => item.releasedAt,
    visible: (item) => gate.allows(genres: item.genres, title: item.animeTitle),
  );

  _Feed<AnimeSummary> _newFeaturedFeed() => _Feed<AnimeSummary>(
    this,
    (source, page) => source.getFeatured(page),
    visible: (item) => gate.allows(genres: item.genres, title: item.title),
  );

  /// Drops every in-memory answer and page cursor, so the next request reads
  /// the catalogues afresh. Used by «مسح ذاكرة التخزين المؤقت».
  void clearCaches() {
    _cache.clear();
    resolver.clear();
    _latest = _newLatestFeed();
    _featured = _newFeaturedFeed();
    _searchFeed = null;
    _searchKey = '';
  }

  /// The catalogues behind this repository.
  List<AnimeSource> get sources => _sources;

  Future<PagedResult<LatestEpisode>> latestEpisodes() =>
      _latest.load(next: false);

  /// The newest episodes, emitted once per catalogue the moment it answers.
  ///
  /// The first page saved by the previous session is emitted before any
  /// request, then replaced by the live answer, so the list paints at once.
  Stream<PagedResult<LatestEpisode>> latestBatches() async* {
    final PagedResult<LatestEpisode>? cached = await cachedLatest();
    if (cached != null) yield cached;
    yield* _latest.batches(
      onFirstPage: (PagedResult<LatestEpisode> snapshot) =>
          _feedCache.write('latest', <Map<String, Object?>>[
            for (final LatestEpisode item in snapshot.items) item.toJson(),
          ]),
    );
  }

  /// The first page of the latest feed stored by an earlier session.
  Future<PagedResult<LatestEpisode>?> cachedLatest() async {
    final rows = await _feedCache.read('latest');
    if (rows == null || rows.isEmpty) return null;
    final List<LatestEpisode> items = <LatestEpisode>[];
    for (final row in rows) {
      final LatestEpisode item = LatestEpisode.fromJson(row);
      if (gate.allows(genres: item.genres, title: item.animeTitle)) {
        items.add(item);
      }
    }
    return PagedResult<LatestEpisode>(items: items, hasNextPage: true);
  }

  Future<PagedResult<LatestEpisode>> nextLatestEpisodes() =>
      _latest.load(next: true);

  bool get hasMoreLatestEpisodes => _latest.hasMore;

  Future<PagedResult<AnimeSummary>> featured() => _featured.load(next: false);

  /// The featured titles, emitted once per catalogue the moment it answers,
  /// after the first page saved by the previous session.
  Stream<PagedResult<AnimeSummary>> featuredBatches() async* {
    final PagedResult<AnimeSummary>? cached = await cachedFeatured();
    if (cached != null) yield cached;
    yield* _featured.batches(
      onFirstPage: (PagedResult<AnimeSummary> snapshot) =>
          _feedCache.write('featured', <Map<String, Object?>>[
            for (final AnimeSummary item in snapshot.items) item.toJson(),
          ]),
    );
  }

  /// The first page of the featured feed stored by an earlier session.
  Future<PagedResult<AnimeSummary>?> cachedFeatured() async {
    final rows = await _feedCache.read('featured');
    if (rows == null || rows.isEmpty) return null;
    return PagedResult<AnimeSummary>(
      items: gate.filter(<AnimeSummary>[
        for (final row in rows) AnimeSummary.fromJson(row),
      ]),
      hasNextPage: true,
    );
  }

  Future<PagedResult<AnimeSummary>> nextFeatured() =>
      _featured.load(next: true);

  bool get hasMoreFeatured => _featured.hasMore;

  Future<PagedResult<AnimeSummary>> search(String query, AnimeFilters filters) {
    final key = '${query.trim()}|${filters.toJson()}';
    if (key != _searchKey || _searchFeed == null) {
      _searchKey = key;
      _searchFeed = _Feed<AnimeSummary>(
        this,
        (source, page) => source.search(query, filters, page),
        visible: (item) => gate.allows(genres: item.genres, title: item.title),
      );
    }
    return _searchFeed!.load(next: false);
  }

  /// The same query, streamed: the first catalogue to answer is shown at
  /// once and the later ones are appended as they arrive.
  Stream<PagedResult<AnimeSummary>> searchBatches(
    String query,
    AnimeFilters filters,
  ) {
    final key = '${query.trim()}|${filters.toJson()}';
    if (key != _searchKey || _searchFeed == null) {
      _searchKey = key;
      _searchFeed = _Feed<AnimeSummary>(
        this,
        (source, page) => source.search(query, filters, page),
        visible: (item) => gate.allows(genres: item.genres, title: item.title),
      );
    }
    return _searchFeed!.batches();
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
  Future<AnimeDetails> details(AnimeRef ref) async {
    final source = _sourceOf(ref.sourceId);
    if (source == null) throw const NotFoundFailure();
    final key = 'details|${ref.sourceId}|${ref.key}';
    final cached = _cached<AnimeDetails>(key);
    if (cached != null) return cached;
    final details = await _attemptOrThrow(
      source,
      () => source.getDetails(ref),
      'details',
    );
    // A deep link, a notification or an old route can carry any handle: the
    // gate answers before the page is allowed to exist.
    if (gate.hidesSummary(details.summary)) {
      throw const RestrictedContentFailure();
    }
    final allowed = details.related.isEmpty
        ? details
        : details.copyWith(related: gate.filter(details.related));
    _store(key, allowed);
    return allowed;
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

  /// Cached first-page results for one query, if present and fresh.
  List<AnimeSummary>? cachedSearch(String query, AnimeFilters filters) {
    final String key = 'search|${query.trim()}|${filters.toJson()}';
    return _cached<List<AnimeSummary>>(key);
  }

  /// One event per source, as soon as that source answers or fails. Each
  /// source is independent and has a short timeout; the slowest source never
  /// holds back the others.
  Stream<SearchSourceEvent> searchEvents(String query, AnimeFilters filters) {
    final List<AnimeSource> active = _sources;
    final StreamController<SearchSourceEvent> controller =
        StreamController<SearchSourceEvent>();
    if (active.isEmpty) {
      unawaited(controller.close());
      return controller.stream;
    }
    final String cacheKey = 'search|${query.trim()}|${filters.toJson()}';
    final Map<String, List<AnimeSummary>> bySource =
        <String, List<AnimeSummary>>{};
    var remaining = active.length;
    for (final AnimeSource source in active) {
      unawaited(() async {
        SearchSourceEvent event;
        try {
          final PagedResult<AnimeSummary> result = await timedSource(
            source.id,
            'search',
            () => source.search(query, filters, 0),
          ).timeout(const Duration(seconds: 6));
          final List<AnimeSummary> items = gate
              .filter(result.items)
              .toList(growable: false);
          bySource[source.id] = items;
          event = SearchSourceEvent(source.id, items: items);
        } on Object catch (error) {
          _log(source, 'search', error);
          event = SearchSourceEvent.failure(source.id);
        }
        remaining--;
        if (!controller.isClosed) controller.add(event);
        if (remaining == 0) {
          final List<AnimeSummary> merged = <AnimeSummary>[
            for (final List<AnimeSummary> items in bySource.values) ...items,
          ];
          if (merged.isNotEmpty) _store(cacheKey, merged);
          await controller.close();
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
    String query,
  ) async {
    try {
      final PagedResult<AnimeSummary> result = await timedSource(
        source.id,
        'related',
        () => source.search(query, const AnimeFilters(), 0),
      ).timeout(const Duration(seconds: 5));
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
  Stream<RecommendationsSnapshot> recommendationBatches(AnimeRef ref) async* {
    final AnimeSource? source = _sourceOf(ref.sourceId);
    if (source == null) return;

    final String memoryKey = 'rec|${ref.opaque}';
    final String diskKey =
        'rec_${ref.sourceId}_${ref.key.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_')}';
    List<AnimeSummary> cached =
        _cached<List<AnimeSummary>>(memoryKey) ?? const <AnimeSummary>[];
    if (cached.isEmpty) {
      final rows = await _feedCache.read(diskKey);
      if (rows != null && rows.isNotEmpty) {
        cached = gate.filter(<AnimeSummary>[
          for (final row in rows) AnimeSummary.fromJson(row),
        ]);
      }
    }
    if (cached.isNotEmpty) {
      yield RecommendationsSnapshot(items: cached, done: false);
    }

    final AnimeDetails details;
    try {
      details = await this.details(ref);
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
        queries.map((String query) => _quickSearch(source, query)),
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
      _store(memoryKey, finalItems);
      unawaited(
        _feedCache.write(diskKey, <Map<String, Object?>>[
          for (final AnimeSummary item in finalItems) item.toJson(),
        ]),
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
  Future<List<Episode>> episodes(AnimeRef ref) async {
    final source = _sourceOf(ref.sourceId);
    if (source == null) throw const NotFoundFailure();
    final key = 'episodes|${ref.sourceId}|${ref.key}';
    final cached = _cached<List<Episode>>(key);
    if (cached != null) return cached;
    final episodes = await _attemptOrThrow(
      source,
      () => source.getEpisodes(ref),
      'episodes',
    );
    _store(key, episodes);
    return episodes;
  }

  /// Reads the mirrors of [ref] from its own catalogue, ordered by
  /// reliability and quality; the interface numbers them.
  Future<List<VideoServer>> servers(EpisodeRef ref) async {
    final source = _sourceOf(ref.sourceId);
    if (source == null) throw const NotFoundFailure();
    final servers = await _attemptOrThrow(
      source,
      () => source.getServers(ref),
      'servers',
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
  }) => resolver.resolve(ref, refresh: refresh);

  AnimeSource? _sourceOf(String sourceId) {
    for (final source in _sources) {
      if (source.id == sourceId) return source;
    }
    return null;
  }

  /// Runs one catalogue call with a timeout and one retry. Returns null so a
  /// feed can skip the catalogue silently.
  Future<T?> _attempt<T extends Object>(
    AnimeSource source,
    Future<T> Function() call,
    String step,
  ) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await timedSource(source.id, step, call).timeout(timeout);
      } on Object catch (error) {
        _log(source, step, error);
        if (attempt == 0) await _backoff();
      }
    }
    return null;
  }

  /// Runs one catalogue call with a timeout and one retry, then reports the
  /// failure as one of the generic, localised types.
  Future<T> _attemptOrThrow<T extends Object>(
    AnimeSource source,
    Future<T> Function() call,
    String step,
  ) async {
    Object? error;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await timedSource(source.id, step, call).timeout(timeout);
      } on Object catch (failure) {
        error = failure;
        _log(source, step, failure);
        if (attempt == 0) await _backoff();
      }
    }
    throw animeFailureFrom(error!);
  }

  Future<void> _backoff() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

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

  T? _cached<T extends Object>(String key) {
    final entry = _cache[key];
    if (entry == null) return null;
    if (DateTime.now().difference(entry.storedAt) > _cacheTtl) {
      _cache.remove(key);
      return null;
    }
    final value = entry.value;
    return value is T ? value : null;
  }

  void _store(String key, Object value) {
    final now = DateTime.now();
    _cache.removeWhere(
      (entryKey, entry) => now.difference(entry.storedAt) > _cacheTtl,
    );
    if (_cache.length >= _cacheLimit) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = _CacheEntry(value, now);
  }

  void _log(AnimeSource source, String step, Object error) {
    if (!kDebugMode) return;
    debugPrint('[source:${source.id}] $step failed with ${error.runtimeType}');
  }
}

class _CacheEntry {
  const _CacheEntry(this.value, this.storedAt);

  final Object value;
  final DateTime storedAt;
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
    this.latest = false,
    this.dateOf,
    this.visible,
  });

  final AnimeRepository _repository;
  final Future<PagedResult<T>> Function(AnimeSource source, int page) _fetch;

  /// Items the content gate keeps out of the feed.
  final bool Function(T item)? visible;

  /// Latest feeds order by release date when every item has one.
  final bool latest;
  final DateTime? Function(T item)? dateOf;

  final Map<String, int> _cursors = <String, int>{};
  final Map<String, bool> _hasMore = <String, bool>{};
  final Map<String, List<T>> _lists = <String, List<T>>{};

  bool _hasMoreAny = false;

  bool get hasMore => _hasMoreAny;

  Future<PagedResult<T>> load({required bool next}) async {
    await Future.wait(
      _repository.sources.map((source) {
        final sourceId = source.id;
        if (next && _hasMore[sourceId] == false) {
          return Future<void>.value();
        }
        final page = next ? (_cursors[sourceId] ?? 0) + 1 : 0;
        return _run(source, page);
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
  }) {
    final controller = StreamController<PagedResult<T>>();
    final int total = _repository.sources.length;
    if (total == 0) {
      unawaited(controller.close());
      return controller.stream;
    }
    var remaining = total;
    for (final source in _repository.sources) {
      unawaited(
        _run(source, 0).whenComplete(() {
          remaining--;
          if (controller.isClosed) return;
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
  Future<void> _run(AnimeSource source, int page) async {
    final sourceId = source.id;
    final result = await _repository._attempt(
      source,
      () => _fetch(source, page),
      'feed',
    );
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
    _lists[sourceId] = page == 0
        ? <T>[...items]
        : <T>[...?_lists[sourceId], ...items];
  }

  PagedResult<T> _snapshot() {
    final items = latest && _allDated() ? _sortByDate() : _interleave();
    return PagedResult<T>(items: items, hasNextPage: _hasMoreAny);
  }

  bool _allDated() {
    final dateOf = this.dateOf;
    if (dateOf == null) return false;
    final items = <T>[for (final list in _lists.values) ...list];
    if (items.isEmpty) return false;
    return items.every((item) => dateOf(item) != null);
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
    final entries = <({int position, DateTime date, T item})>[];
    var position = 0;
    for (final item in _interleave()) {
      final date = dateOf(item);
      if (date == null) continue;
      entries.add((position: position++, date: date, item: item));
    }
    entries.sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      if (byDate != 0) return byDate;
      return a.position.compareTo(b.position);
    });
    return <T>[for (final entry in entries) entry.item];
  }
}
