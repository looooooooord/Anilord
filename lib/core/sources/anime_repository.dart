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
import 'package:anilord/core/sources/franchise/franchise_engine.dart';
import 'package:anilord/core/sources/stream_resolver.dart';
import 'package:anilord/core/sources/support/feed_cache.dart';
import 'package:anilord/core/sources/title_affinity.dart';

/// The single entry point the interface uses for every catalogue.
///
/// Calls fan out to the catalogues in parallel. Each call has its own
/// timeout, its own error handling and one retry, so a failing or slow
/// catalogue never blocks, delays or empties the results of the others.
class AnimeRepository {
  AnimeRepository({
    required List<AnimeSource> sources,
    FeedCache? feedCache,
    FranchiseEngine? franchises,
    this.timeout = defaultTimeout,
    ContentGate Function()? gate,
  }) : _sources = List<AnimeSource>.unmodifiable(sources),
       _gateOf = gate ?? (() => ContentGate.open),
       _feedCache = feedCache ?? FeedCache(),
       franchises = franchises ?? FranchiseEngine();

  /// The longest one catalogue may take for one request. A feed that waits
  /// for a silent catalogue used to keep its loading mark on screen far
  /// longer than the reader's patience; every request is now bounded here.
  static const Duration defaultTimeout = Duration(seconds: 8);

  final List<AnimeSource> _sources;
  final ContentGate Function() _gateOf;
  final FeedCache _feedCache;
  final Duration timeout;

  /// Reads and orders titles as franchises. Search and the related shelf share
  /// this one engine, so a season reads the same in both.
  final FranchiseEngine franchises;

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
    visible: (item) =>
        gate.allows(genres: item.genres, title: item.animeTitle),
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

  /// The ids of the catalogues this repository actually reads. Anything from
  /// another id is a leftover of a configuration the reader has since turned
  /// off, and must never reach a surface.
  Set<String> get _readableSourceIds => <String>{
    for (final AnimeSource source in _sources) source.id,
  };

  /// The newest episodes, emitted once per catalogue the moment it answers.
  ///
  /// The first page saved by the previous session is emitted before any
  /// request, then replaced by the live answer, so the list paints at once.
  /// A refresh passes [fresh], which skips that saved page: a pull to refresh
  /// has to read the catalogues, not replay yesterday's answer.
  Stream<PagedResult<LatestEpisode>> latestBatches({bool fresh = false}) async* {
    if (!fresh) {
      // The saved page paints at once, but it may never hold up the network
      // read: a storage call that stalls for any reason is simply skipped.
      PagedResult<LatestEpisode>? cached;
      try {
        cached = await cachedLatest().timeout(const Duration(seconds: 2));
      } on Object {
        cached = null;
      }
      if (cached != null) yield cached;
    }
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
    final Set<String> readable = _readableSourceIds;
    var dropped = 0;
    for (final row in rows) {
      final LatestEpisode? item = _parseRow(
        () => LatestEpisode.fromJson(row),
        'latest cache',
      );
      if (item == null) {
        dropped++;
        continue;
      }
      if (!readable.contains(item.animeRef.sourceId)) continue;
      if (gate.allows(genres: item.genres, title: item.animeTitle)) {
        items.add(item);
      }
    }
    if (dropped > 0) {
      DiagnosticsLog.instance.event(
        'cache',
        'latest dropped=$dropped kept=${items.length}',
      );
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
    final Set<String> readable = _readableSourceIds;
    final List<AnimeSummary> items = <AnimeSummary>[];
    var dropped = 0;
    for (final row in rows) {
      final AnimeSummary? item = _parseRow(
        () => AnimeSummary.fromJson(row),
        'featured cache',
      );
      if (item == null) {
        dropped++;
        continue;
      }
      if (!readable.contains(item.ref.sourceId)) continue;
      items.add(item);
    }
    if (dropped > 0) {
      DiagnosticsLog.instance.event(
        'cache',
        'featured dropped=$dropped kept=${items.length}',
      );
    }
    return PagedResult<AnimeSummary>(
      items: gate.filter(items),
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
      _searchFeed = _newSearchFeed(query, filters);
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
      _searchFeed = _newSearchFeed(query, filters);
    }
    return _searchFeed!.batches();
  }

  /// One search feed: two pages per catalogue, so a franchise's seasons and
  /// films are found, ordered by the franchise engine on every answer.
  _Feed<AnimeSummary> _newSearchFeed(String query, AnimeFilters filters) =>
      _Feed<AnimeSummary>(
        this,
        (source, page) => _searchSource(source, query, filters, page),
        visible: (item) => gate.allows(genres: item.genres, title: item.title),
        firstPages: 2,
        order: (List<AnimeSummary> items) =>
            franchises.rank(items, query).flat,
      );

  /// One catalogue's answer for [query], joined with its answer for a known
  /// other name of the same work (an Arabic query also finds the romaji row).
  Future<PagedResult<AnimeSummary>> _searchSource(
    AnimeSource source,
    String query,
    AnimeFilters filters,
    int page,
  ) async {
    final PagedResult<AnimeSummary> answer = await source.search(
      query,
      filters,
      page,
    );
    final String? alias = _aliasQuery(query);
    if (alias == null) return answer;
    try {
      final PagedResult<AnimeSummary> other = await source.search(
        alias,
        filters,
        page,
      );
      final Set<String> seen = <String>{
        for (final AnimeSummary item in answer.items) item.ref.opaque,
      };
      return PagedResult<AnimeSummary>(
        items: <AnimeSummary>[
          ...answer.items,
          for (final AnimeSummary item in other.items)
            if (seen.add(item.ref.opaque)) item,
        ],
        hasNextPage: answer.hasNextPage || other.hasNextPage,
      );
    } on Object {
      return answer;
    }
  }

  /// The other name a catalogue should be asked for, or null when the query
  /// is not one the alias book knows.
  String? _aliasQuery(String query) {
    final String own = TitleKey.key(query);
    for (final String name in franchises.aliases.displayNamesOf(query)) {
      if (TitleKey.key(name) != own) return name;
    }
    return null;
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
  /// related list: another season of the same work first, then the works whose
  /// name and genres are closest to it.
  ///
  /// The pool is the featured shelf plus what every catalogue itself answers
  /// for the work's name — the other seasons of a show only exist behind that
  /// search, and the featured shelf alone gave every page the same handful of
  /// popular titles.
  Future<List<AnimeSummary>> similarTitles(
    AnimeSummary subject, {
    int limit = 10,
  }) async {
    final List<AnimeSummary> pool = <AnimeSummary>[];
    final Set<String> seenRefs = <String>{};
    void collect(Iterable<AnimeSummary> items) {
      for (final AnimeSummary item in items) {
        if (item.ref == subject.ref) continue;
        if (!gate.allows(genres: item.genres, title: item.title)) continue;
        if (!seenRefs.add(item.ref.opaque)) continue;
        pool.add(item);
      }
    }

    final String query = _similarQuery(subject.title);
    final List<String> queries = <String>[
      if (query.isNotEmpty) query,
    ];
    // The other known names of the work: an Arabic page also finds the romaji
    // shelf of the same franchise.
    for (final String name in franchises.aliases.displayNamesOf(subject.title)) {
      if (queries.length >= 2) break;
      if (!queries.any((String other) => TitleKey.key(other) == TitleKey.key(name))) {
        queries.add(name);
      }
    }
    final List<Future<void>> reads = <Future<void>>[
      () async {
        try {
          collect((await featured()).items);
        } on Object {
          // One catalogue that cannot answer leaves the rest to the others.
        }
      }(),
      for (final String ask in queries)
        for (final AnimeSource source in sources) _searchFor(source, ask, collect),
    ];
    // The shelf is a nicety on a details page: the slowest catalogue never
    // holds it back.
    await Future.wait(reads).timeout(
      const Duration(seconds: 8),
      onTimeout: () => const <void>[],
    );

    final String subjectKey = franchises.franchiseKey(subject.title);
    final Set<String> genres = subject.genres
        .map(normalizeContentWord)
        .where((String genre) => genre.isNotEmpty)
        .toSet();
    final List<({AnimeSummary item, double score})> ranked =
        <({AnimeSummary item, double score})>[];
    for (final AnimeSummary item in pool) {
      final bool sameWork =
          subjectKey.isNotEmpty &&
          franchises.franchiseKey(item.title) == subjectKey;
      final double title = sameWork
          ? 1
          : TitleAffinity.similarity(subject.title, item.title);
      final Set<String> itemGenres = item.genres
          .map(normalizeContentWord)
          .where((String genre) => genre.isNotEmpty)
          .toSet();
      final int shared = itemGenres.intersection(genres).length;
      final int union = itemGenres.union(genres).length;
      final double genre = union == 0 ? 0 : shared / union;
      // One shared tag out of many is not a suggestion: the work has to read
      // like the same name, or share a real part of its genres.
      if (!sameWork && title < 0.34 && genre < 0.34) continue;
      // The work's own catalogue knows its seasons best: its own other works
      // come first, another catalogue's version of the same name after it.
      final bool sameCatalogue = item.ref.sourceId == subject.ref.sourceId;
      ranked.add((
        item: item,
        score: (sameWork ? (sameCatalogue ? 6.0 : 3.0) : 0.0) +
            title * 3 +
            genre * 3 +
            (item.rating ?? 0) / 100,
      ));
    }
    ranked.sort((
      ({AnimeSummary item, double score}) a,
      ({AnimeSummary item, double score}) b,
    ) {
      final int byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return (b.item.rating ?? 0).compareTo(a.item.rating ?? 0);
    });

    final List<AnimeSummary> shelf = <AnimeSummary>[];
    final Set<String> titles = <String>{};
    void add(AnimeSummary item) {
      // Each catalogue's copy is its own entry: the reader can pick the source.
      if (!titles.add(item.ref.opaque)) return;
      shelf.add(item);
    }

    // First the subject's own franchise, read by the shared engine: the same
    // catalogue's seasons from season 1, then its films, specials and dubbed
    // versions; another catalogue's copies of the same franchise follow.
    if (subjectKey.isNotEmpty) {
      final List<FranchiseGroup> groups = franchises.group(<AnimeSummary>[
        subject,
        ...pool,
      ]);
      FranchiseGroup? own;
      for (final FranchiseGroup group in groups) {
        if (group.key == subjectKey) {
          own = group;
          break;
        }
      }
      if (own != null) {
        final List<AnimeSummary> entries = <AnimeSummary>[
          for (final AnimeSummary item in own.all)
            if (item.ref != subject.ref) item,
        ];
        final List<AnimeSummary> sameSource = <AnimeSummary>[
          for (final AnimeSummary item in entries)
            if (item.ref.sourceId == subject.ref.sourceId) item,
        ];
        final List<AnimeSummary> otherSources = <AnimeSummary>[
          for (final AnimeSummary item in entries)
            if (item.ref.sourceId != subject.ref.sourceId) item,
        ];
        for (final AnimeSummary item in <AnimeSummary>[
          ...sameSource,
          ...otherSources,
        ]) {
          if (shelf.length >= limit) break;
          add(item);
        }
      }
    }

    for (final ({AnimeSummary item, double score}) row in ranked) {
      if (shelf.length >= limit) break;
      add(row.item);
    }
    return shelf;
  }

  /// What to ask a catalogue for when looking for the work's other seasons:
  /// its name without the season marker.
  static String _similarQuery(String title) {
    final List<String> words = <String>[];
    for (final String part in title.split(_wordSplit)) {
      final String word = normalizeContentWord(part);
      if (word.isEmpty) continue;
      if (TitleAffinity.seasonMarkers.contains(word)) continue;
      if (RegExp(r'^[0-9]+$').hasMatch(word)) continue;
      words.add(part);
    }
    return words.take(6).join(' ');
  }

  /// One catalogue's own answer for the work's name.
  Future<void> _searchFor(
    AnimeSource source,
    String query,
    void Function(Iterable<AnimeSummary>) collect,
  ) async {
    for (var page = 0; page < 2; page++) {
      final PagedResult<AnimeSummary>? result = await _attempt(
        source,
        () => source.search(query, const AnimeFilters(), page),
        'similar',
      );
      if (result == null) return;
      collect(result.items);
      if (!result.hasNextPage) return;
    }
  }

  static final RegExp _wordSplit = RegExp(
    r'[^a-z0-9\u0621-\u064A\u0660-\u0669]+',
  );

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
  /// One catalogue call, one bounded try. A feed never retries a silent or
  /// failing catalogue inside its own read: the retry was a second full
  /// timeout, which pushed the launch past its limit. The next pull asks
  /// again.
  Future<T?> _attempt<T extends Object>(
    AnimeSource source,
    Future<T> Function() call,
    String step,
  ) async {
    try {
      return await call().timeout(timeout);
    } on Object catch (error) {
      _log(source, step, error);
      return null;
    }
  }

  /// Parses one cached row; a corrupt or old-format row is dropped instead of
  /// throwing the whole stored page away (or hanging the read).
  T? _parseRow<T extends Object>(T Function() parse, String scope) {
    try {
      return parse();
    } on Object catch (error) {
      DiagnosticsLog.instance.error('cache', error);
      return null;
    }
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
        return await call().timeout(timeout);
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
    // The catalogue is named only by its position, never by its own name.
    final int index = _sources.indexOf(source);
    DiagnosticsLog.instance
      ..event('source', 'S${index < 0 ? '?' : index + 1} $step failed')
      ..error('source', error);
  }
}

class _CacheEntry {
  const _CacheEntry(this.value, this.storedAt);

  final Object value;
  final DateTime storedAt;
}

/// Keeps one independent page cursor per catalogue and merges the results.
class _Feed<T extends Object> {
  _Feed(
    this._repository,
    this._fetch, {
    this.latest = false,
    this.dateOf,
    this.visible,
    this.firstPages = 1,
    this.order,
  });

  final AnimeRepository _repository;
  final Future<PagedResult<T>> Function(AnimeSource source, int page) _fetch;

  /// Items the content gate keeps out of the feed.
  final bool Function(T item)? visible;

  /// How many pages the first request reads per catalogue. Search reads two,
  /// so a season 2 or a film that sits on the next page is not missed.
  final int firstPages;

  /// The final reading order of the merged list, applied to every answer.
  final List<T> Function(List<T> items)? order;

  /// Latest feeds order by release date when every item has one.
  final bool latest;
  final DateTime? Function(T item)? dateOf;

  final Map<String, int> _cursors = <String, int>{};
  final Map<String, bool> _hasMore = <String, bool>{};
  final Map<String, List<T>> _lists = <String, List<T>>{};

  bool _hasMoreAny = false;

  bool get hasMore => _hasMoreAny;

  Future<PagedResult<T>> load({required bool next}) async {
    // Every read is individually bounded, so this wait can never outlive one
    // source timeout even when a catalogue never answers.
    await Future.wait(
      _repository.sources.map((source) {
        final sourceId = source.id;
        if (next && _hasMore[sourceId] == false) {
          return Future<void>.value();
        }
        final page = next ? (_cursors[sourceId] ?? 0) + 1 : 0;
        return _run(source, page).timeout(
          _repository.timeout,
          onTimeout: () {
            _hasMore[sourceId] = false;
            DiagnosticsLog.instance.event('feed', 'read timed out');
            return false;
          },
        );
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
    var answered = 0;
    Timer? window;
    Timer? guard;
    var queued = false;

    // Answers that land close together become one frame: three catalogues
    // answering in the same moment must not rebuild the list three times.
    void flush() {
      window?.cancel();
      window = null;
      if (!queued || controller.isClosed) return;
      queued = false;
      _hasMoreAny = _hasMore.values.any((value) => value);
      final PagedResult<T> snapshot = _snapshot();
      // Not one catalogue answered: the page says so instead of pretending the
      // answer was empty. One answer — even an empty one — is a real answer.
      final bool allFailed = remaining == 0 && total > 0 && answered == 0;
      if (allFailed) {
        controller.addError(const NetworkFailure(), StackTrace.current);
      } else {
        controller.add(snapshot);
      }
      if (remaining == 0) {
        guard?.cancel();
        final persist = onFirstPage;
        if (persist != null && !allFailed) unawaited(persist(snapshot));
        unawaited(controller.close());
      }
    }

    // The last resort: whatever the catalogues are doing, the first page is
    // answered after one source timeout. Without this, a catalogue that never
    // completes left the stream open and the feed waiting for ever.
    guard = Timer(
      _repository.timeout + const Duration(milliseconds: 250),
      () {
        if (controller.isClosed) return;
        DiagnosticsLog.instance.event(
          'feed',
          'deadline with remaining=$remaining',
        );
        remaining = 0;
        queued = true;
        flush();
      },
    );

    controller.onCancel = () {
      guard?.cancel();
      window?.cancel();
    };

    for (final source in _repository.sources) {
      unawaited(
        _run(source, 0).then((bool ok) {
          if (ok) answered++;
          remaining--;
          queued = true;
          if (remaining == 0) {
            flush();
            return;
          }
          window ??= Timer(const Duration(milliseconds: 300), flush);
        }),
      );
    }
    return controller.stream;
  }

  /// One catalogue, one page. Failures only stop that catalogue; the flag it
  /// returns says whether the catalogue answered at all.
  Future<bool> _run(AnimeSource source, int page) async {
    final sourceId = source.id;
    final int count = page == 0 ? firstPages : 1;
    final List<T> collected = <T>[];
    var cursor = page;
    var more = false;
    var answered = false;
    for (var index = 0; index < count; index++) {
      final PagedResult<T>? result = await _repository._attempt(
        source,
        () => _fetch(source, page + index),
        'feed',
      );
      if (result == null) break;
      answered = true;
      cursor = page + index;
      more = result.hasNextPage;
      collected.addAll(
        visible == null
            ? result.items
            : <T>[
                for (final T item in result.items)
                  if (visible!(item)) item,
              ],
      );
      if (!more) break;
    }
    if (!answered) {
      // A catalogue that failed keeps its previous items, and no further
      // page is requested from it.
      _hasMore[sourceId] = false;
      return false;
    }
    _cursors[sourceId] = cursor;
    _hasMore[sourceId] = more;
    _lists[sourceId] = page == 0
        ? <T>[...collected]
        : <T>[...?_lists[sourceId], ...collected];
    return true;
  }

  PagedResult<T> _snapshot() {
    // The first page is the one the reader sees first: it is ordered by
    // release date across every catalogue. Once a later page has been read
    // the cards already on screen keep their order and the new ones are
    // appended, so nothing moves under the finger.
    final bool firstPageOnly =
        _cursors.values.every((int cursor) => cursor <= 0);
    final List<T> merged = latest && firstPageOnly
        ? _sortedByDate()
        : _interleave();
    final List<T> Function(List<T> items)? order = this.order;
    return PagedResult<T>(
      items: order == null ? merged : order(merged),
      hasNextPage: _hasMoreAny,
    );
  }

  /// The merged list by release date, newest first.
  ///
  /// One catalogue that publishes no date used to disable the order for the
  /// whole feed, which put its oldest episodes above titles released today.
  /// An undated episode now sits after the dated ones, keeping its catalogue
  /// order, so a dateless source can never push its back catalogue to the top.
  List<T> _sortedByDate() {
    final DateTime? Function(T item)? dateOf = this.dateOf;
    final List<T> ordered = _interleave();
    if (dateOf == null) return ordered;
    bool anyDated = false;
    final List<({int position, DateTime? date, T item})> entries =
        <({int position, DateTime? date, T item})>[];
    for (int index = 0; index < ordered.length; index++) {
      final T item = ordered[index];
      final DateTime? date = dateOf(item);
      if (date != null) anyDated = true;
      entries.add((position: index, date: date, item: item));
    }
    if (!anyDated) return ordered;
    entries.sort((
      ({int position, DateTime? date, T item}) a,
      ({int position, DateTime? date, T item}) b,
    ) {
      final DateTime? left = a.date;
      final DateTime? right = b.date;
      if (left == null && right == null) {
        return a.position.compareTo(b.position);
      }
      if (left == null) return 1;
      if (right == null) return -1;
      final int byDate = right.compareTo(left);
      if (byDate != 0) return byDate;
      return a.position.compareTo(b.position);
    });
    return <T>[for (final entry in entries) entry.item];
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
}
