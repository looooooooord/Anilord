import 'dart:async';

import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/anime_source.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/sources/support/content_cache.dart';
import 'package:anilord/core/sources/support/source_network.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSource implements AnimeSource {
  @override
  bool isRealCover(String? url) => url != null && url.trim().isNotEmpty;

  _FakeSource(this.id, this.pages);

  @override
  final String id;
  final Map<int, List<LatestEpisode>> pages;
  final List<int> requestedPages = <int>[];
  Completer<void>? gate;

  @override
  FilterCapabilities get filterCapabilities => const FilterCapabilities.none();

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) async {
    requestedPages.add(page);
    if (gate != null) await gate!.future;
    final List<LatestEpisode> items = pages[page] ?? const <LatestEpisode>[];
    return PagedResult(items: items, hasNextPage: pages.containsKey(page + 1));
  }

  @override
  Future<PagedResult<AnimeSummary>> getFeatured(int page) async =>
      const PagedResult<AnimeSummary>.empty();

  @override
  Future<PagedResult<AnimeSummary>> search(
    String query,
    AnimeFilters filters,
    int page,
  ) async => const PagedResult<AnimeSummary>.empty();

  @override
  Future<AnimeDetails> getDetails(AnimeRef ref) => throw UnimplementedError();

  @override
  Future<List<Episode>> getEpisodes(AnimeRef ref) async => const <Episode>[];

  @override
  Future<List<VideoServer>> getServers(EpisodeRef ref) async =>
      const <VideoServer>[];
}

LatestEpisode _item(String source, String anime, int number, DateTime? at) =>
    LatestEpisode(
      animeRef: AnimeRef(sourceId: source, key: anime),
      animeTitle: anime,
      episodeRef: EpisodeRef(
        sourceId: source,
        animeKey: anime,
        key: 'ep$number',
      ),
      episodeNumber: number,
      coverUrl: '',
      releasedAt: at,
    );

void main() {
  SourceNetwork fastNetwork() => SourceNetwork(
    policy: const SourcePolicy(
      minInterval: Duration.zero,
      burst: 0,
      maxAttempts: 1,
    ),
  );

  test(
    'first source renders, second merges, global date sort keeps undated last',
    () async {
      final _FakeSource a = _FakeSource('a', <int, List<LatestEpisode>>{
        0: <LatestEpisode>[
          _item('a', 'a1', 1, DateTime(2026, 12, 20, 10)),
          _item('a', 'a2', 1, null),
        ],
      });
      final _FakeSource b = _FakeSource('b', <int, List<LatestEpisode>>{
        0: <LatestEpisode>[_item('b', 'b1', 1, DateTime(2026, 12, 20, 12))],
      });
      b.gate = Completer<void>();
      final AnimeRepository repository = AnimeRepository(
        sources: <AnimeSource>[a, b],
        network: fastNetwork(),
        cache: ContentCache(directory: null),
      );

      final List<List<String>> snapshots = <List<String>>[];
      final Completer<void> done = Completer<void>();
      repository.latestBatches().listen((PagedResult<LatestEpisode> batch) {
        snapshots.add(<String>[
          for (final item in batch.items) item.animeTitle,
        ]);
      }, onDone: done.complete);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(snapshots, <List<String>>[
        <String>['a1', 'a2'],
      ]);
      // The second source arrives later without reordering the first snapshot.
      expect(a.requestedPages, <int>[0]);
      expect(b.requestedPages, <int>[0]);
      b.gate!.complete();
      await done.future;
      expect(snapshots.last, <String>['b1', 'a1', 'a2']);
    },
  );

  test(
    'pagination de-duplicates the same episode and appends older items',
    () async {
      final _FakeSource a = _FakeSource('a', <int, List<LatestEpisode>>{
        0: <LatestEpisode>[_item('a', 'a1', 1, DateTime(2026, 12, 20, 10))],
        1: <LatestEpisode>[
          _item('a', 'a1', 1, DateTime(2026, 12, 20, 10)),
          _item('a', 'a3', 1, DateTime(2026, 12, 19, 10)),
        ],
      });
      final AnimeRepository repository = AnimeRepository(
        sources: <AnimeSource>[a],
        network: fastNetwork(),
        cache: ContentCache(directory: null),
      );
      final PagedResult<LatestEpisode> first = await repository
          .latestEpisodes();
      expect(first.items.map((LatestEpisode e) => e.animeTitle), <String>[
        'a1',
      ]);
      final PagedResult<LatestEpisode> next = await repository
          .nextLatestEpisodes();
      expect(next.items.map((LatestEpisode e) => e.animeTitle), <String>[
        'a1',
        'a3',
      ]);
      expect(next.hasNextPage, isFalse);
    },
  );

  test('a failing source never empties the other source feed', () async {
    final _FakeSource bad = _FakeSource('bad', <int, List<LatestEpisode>>{});
    bad.gate = Completer<void>();
    final _FakeSource good = _FakeSource('good', <int, List<LatestEpisode>>{
      0: <LatestEpisode>[_item('good', 'g1', 1, DateTime(2026, 12, 20))],
    });
    final AnimeRepository repository = AnimeRepository(
      sources: <AnimeSource>[good, bad],
      network: fastNetwork(),
      cache: ContentCache(directory: null),
    );
    final List<String> seen = <String>[];
    final Completer<void> first = Completer<void>();
    repository.latestBatches().listen((PagedResult<LatestEpisode> batch) {
      for (final item in batch.items) {
        if (!seen.contains(item.animeTitle)) seen.add(item.animeTitle);
      }
      if (!first.isCompleted && batch.items.isNotEmpty) first.complete();
    });
    await first.future.timeout(const Duration(seconds: 2));
    expect(seen, <String>['g1']);
    bad.gate!.complete();
  });

  test('previous-session cache serves latest without a request', () async {
    final ContentCache cache = ContentCache(directory: null);
    final _FakeSource a = _FakeSource('a', <int, List<LatestEpisode>>{
      0: <LatestEpisode>[_item('a', 'cached', 1, DateTime(2026, 12, 20))],
    });
    final AnimeRepository first = AnimeRepository(
      sources: <AnimeSource>[a],
      network: fastNetwork(),
      cache: cache,
    );
    await first.latestEpisodes().timeout(const Duration(seconds: 2));
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final PagedResult<LatestEpisode>? cached = await first.cachedLatest();
    expect(cached, isNotNull);
    expect(cached!.items.single.animeTitle, 'cached');
    expect(a.requestedPages, <int>[0]);

    final AnimeRepository second = AnimeRepository(
      sources: <AnimeSource>[a],
      network: fastNetwork(),
      cache: cache,
    );
    final PagedResult<LatestEpisode> fromCache = await second
        .latestEpisodes()
        .timeout(const Duration(seconds: 2));
    expect(fromCache.items.single.animeTitle, 'cached');
    expect(a.requestedPages, <int>[
      0,
    ], reason: 'fresh cache avoids the network');
  });
}
