import 'dart:async';

import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/sources/anime_repository.dart';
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
import 'package:anilord/core/sources/support/source_network.dart';
import 'package:anilord/features/notifications/domain/notification_check.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSource implements AnimeSource {
  _FakeSource(
    this.id, {
    this.fail = false,
    this.hang = false,
    this.title = 'Title',
    this.related = const <AnimeSummary>[],
  });

  @override
  final String id;
  final bool fail;
  final bool hang;
  final String title;
  final List<AnimeSummary> related;

  AnimeSummary get _summary => AnimeSummary(
    ref: AnimeRef(sourceId: id, key: 'a1'),
    title: title,
    coverUrl: '',
  );
  LatestEpisode get _episode => LatestEpisode(
    animeRef: _summary.ref,
    animeTitle: title,
    episodeRef: EpisodeRef(sourceId: id, animeKey: 'a1', key: 'e1'),
    episodeNumber: 1,
    coverUrl: 'https://img.test/c.jpg',
    releasedAt: DateTime(2026, 12, 20),
  );

  Future<T> _answer<T>(T value) async {
    if (hang) await Completer<T>().future;
    if (fail) throw const NetworkFailure();
    return value;
  }

  @override
  FilterCapabilities get filterCapabilities => const FilterCapabilities();

  @override
  bool isRealCover(String? url) => url != null && url.isNotEmpty;

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) => _answer(
    PagedResult<LatestEpisode>(
      items: <LatestEpisode>[_episode],
      hasNextPage: false,
    ),
  );

  @override
  Future<PagedResult<AnimeSummary>> getFeatured(int page) => _answer(
    PagedResult<AnimeSummary>(
      items: <AnimeSummary>[_summary],
      hasNextPage: false,
    ),
  );

  @override
  Future<PagedResult<AnimeSummary>> search(
    String query,
    AnimeFilters filters,
    int page,
  ) => _answer(
    PagedResult<AnimeSummary>(
      items: <AnimeSummary>[_summary],
      hasNextPage: false,
    ),
  );

  @override
  Future<AnimeDetails> getDetails(AnimeRef ref) =>
      _answer(AnimeDetails(summary: _summary, related: related));

  @override
  Future<List<Episode>> getEpisodes(AnimeRef ref) => _answer(<Episode>[
    Episode(
      ref: EpisodeRef(sourceId: id, animeKey: 'a1', key: 'e1'),
      number: 1,
    ),
  ]);

  @override
  Future<List<VideoServer>> getServers(EpisodeRef ref) => _answer(<VideoServer>[
    const VideoServer(
      streams: <VideoStream>[
        VideoStream(
          url: 'https://media.test/v.mp4',
          quality: '720p',
          format: VideoFormat.mp4,
        ),
      ],
    ),
  ]);
}

void main() {
  for (final bool catalogueFails in <bool>[true, false]) {
    final String bad = catalogueFails ? 'catalogue' : 'cartoon-sp';
    final String good = catalogueFails ? 'cartoon-sp' : 'catalogue';
    final String direction = '$bad fails / $good survives';

    test('latest: $direction', () async {
      final AnimeRepository repository = AnimeRepository(
        sources: <AnimeSource>[
          _FakeSource(bad, fail: true),
          _FakeSource(good, title: 'Good'),
        ],
        timeout: const Duration(milliseconds: 60),
      );
      final PagedResult<LatestEpisode> result = await repository.latestEpisodes(
        forceRefresh: true,
      );
      expect(result.items.single.animeTitle, 'Good');
    });

    test('slow latest timeout: $direction', () async {
      final AnimeRepository repository = AnimeRepository(
        sources: <AnimeSource>[
          _FakeSource(bad, hang: true),
          _FakeSource(good, title: 'Good'),
        ],
        timeout: const Duration(milliseconds: 60),
        network: SourceNetwork(maxGlobalConcurrent: 4),
      );
      final PagedResult<LatestEpisode> result = await repository.latestEpisodes(
        forceRefresh: true,
      );
      expect(result.items.single.animeTitle, 'Good');
    });

    test('search: $direction', () async {
      final AnimeRepository repository = AnimeRepository(
        sources: <AnimeSource>[
          _FakeSource(bad, fail: true),
          _FakeSource(good, title: 'Good'),
        ],
        timeout: const Duration(milliseconds: 60),
      );
      final List<PagedResult<AnimeSummary>> batches = await repository
          .searchBatches('x', const AnimeFilters())
          .toList();
      expect(batches, isNotEmpty);
      expect(batches.last.items.map((AnimeSummary s) => s.title), <String>[
        'Good',
      ]);
    });

    test('details: $direction', () async {
      final AnimeRepository repository = AnimeRepository(
        sources: <AnimeSource>[
          _FakeSource(bad, fail: true),
          _FakeSource(good, title: 'Good'),
        ],
        timeout: const Duration(milliseconds: 60),
      );
      final AnimeRef goodRef = AnimeRef(sourceId: good, key: 'a1');
      final AnimeDetails details = await repository.details(goodRef);
      expect(details.summary.title, 'Good');
      await expectLater(
        repository.details(AnimeRef(sourceId: bad, key: 'a1')),
        throwsA(isA<AnimeFailure>()),
      );
    });

    test('related shelf: $direction', () async {
      final AnimeSummary sameSourceRelated = AnimeSummary(
        ref: AnimeRef(sourceId: good, key: 'rel'),
        title: 'Good',
        coverUrl: '',
      );
      final AnimeRepository repository = AnimeRepository(
        sources: <AnimeSource>[
          _FakeSource(bad, fail: true),
          _FakeSource(
            good,
            title: 'Good',
            related: <AnimeSummary>[sameSourceRelated],
          ),
        ],
        timeout: const Duration(milliseconds: 60),
      );
      final RecommendationsSnapshot last = await repository
          .recommendationBatches(AnimeRef(sourceId: good, key: 'a1'))
          .last;
      expect(
        last.items.map((AnimeSummary s) => s.ref),
        contains(sameSourceRelated.ref),
      );
    });

    test('notification check keeps the surviving feed: $direction', () async {
      final AnimeRepository repository = AnimeRepository(
        sources: <AnimeSource>[
          _FakeSource(bad, fail: true),
          _FakeSource(good, title: 'Good'),
        ],
        timeout: const Duration(milliseconds: 60),
      );
      final PagedResult<LatestEpisode> feed = await repository.latestEpisodes(
        forceRefresh: true,
      );
      final FreshEpisodes fresh = selectFreshEpisodes(
        items: feed.items,
        seen: const <String>{},
        primed: true,
        lastRunAt: DateTime(2026, 12, 21),
        now: DateTime(2026, 12, 22),
        gate: ContentGate.open,
      );
      expect(fresh.fresh, hasLength(1));
      expect(fresh.fresh.single.title, 'Good');
      expect(
        fresh.fresh.single.workId,
        AnimeRef(sourceId: good, key: 'a1').opaque,
      );
    });
  }

  test('circuit breaker for one source does not affect the other', () async {
    DateTime now = DateTime(2026, 1, 1, 12);
    final SourceNetwork network = SourceNetwork(
      policy: const SourcePolicy(
        minInterval: Duration.zero,
        burst: 0,
        maxConcurrent: 4,
        failureThreshold: 1,
        baseCooldown: Duration(minutes: 1),
        maxCooldown: Duration(minutes: 1),
        maxAttempts: 1,
      ),
      delay: (Duration d) async => now = now.add(d),
      clock: () => now,
      jitter: () => 0,
    );
    var catalogueCalls = 0;
    var dubbedCalls = 0;

    Future<String> run(String id, {required bool fail}) => network.run<String>(
      sourceId: id,
      operation: 'feed',
      run: () async {
        if (id == 'catalogue') {
          catalogueCalls++;
        } else {
          dubbedCalls++;
        }
        if (fail) throw const NetworkFailure();
        return id;
      },
    );

    await expectLater(
      run('catalogue', fail: true),
      throwsA(isA<NetworkFailure>()),
    );
    await expectLater(
      run('catalogue', fail: true),
      throwsA(isA<SourceUnavailableFailure>()),
    );
    expect(catalogueCalls, 1);

    expect(await run('cartoon-sp', fail: false), 'cartoon-sp');
    expect(dubbedCalls, 1);
    expect(await run('cartoon-sp', fail: false), 'cartoon-sp');
    expect(dubbedCalls, 2);
  });
}
