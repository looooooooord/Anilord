import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/anime_source.dart';
import 'package:anilord/core/sources/failures/anime_failure.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:flutter_test/flutter_test.dart';

AnimeSummary _anime(String title, {List<String> genres = const <String>[]}) =>
    AnimeSummary(
      ref: AnimeRef(sourceId: 'fake', key: title, path: '/a/$title'),
      title: title,
      coverUrl: '',
      genres: genres,
    );

EpisodeRef _episodeRef(AnimeSummary anime) => EpisodeRef(
  sourceId: anime.ref.sourceId,
  animeKey: anime.ref.key,
  key: 'ep-1',
  animePath: anime.ref.path,
);

class _FakeSource implements AnimeSource {
  @override
  bool isRealCover(String? url) => url != null && url.trim().isNotEmpty;

  _FakeSource(this.items);

  final List<AnimeSummary> items;

  @override
  String get id => 'fake';

  @override
  FilterCapabilities get filterCapabilities =>
      const FilterCapabilities(genres: true, sort: true);

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) async =>
      PagedResult<LatestEpisode>(
        items: <LatestEpisode>[
          for (final AnimeSummary item in items)
            LatestEpisode(
              animeRef: item.ref,
              animeTitle: item.title,
              episodeRef: _episodeRef(item),
              episodeNumber: 1,
              coverUrl: '',
              genres: item.genres,
            ),
        ],
        hasNextPage: false,
      );

  @override
  Future<PagedResult<AnimeSummary>> getFeatured(int page) async =>
      PagedResult<AnimeSummary>(items: items, hasNextPage: false);

  @override
  Future<PagedResult<AnimeSummary>> search(
    String query,
    AnimeFilters filters,
    int page,
  ) async => PagedResult<AnimeSummary>(items: items, hasNextPage: false);

  @override
  Future<AnimeDetails> getDetails(AnimeRef ref) async {
    final AnimeSummary subject = items.firstWhere(
      (AnimeSummary item) => item.ref == ref,
    );
    return AnimeDetails(
      summary: subject,
      related: <AnimeSummary>[
        for (final AnimeSummary item in items)
          if (item.ref != ref) item,
      ],
    );
  }

  @override
  Future<List<Episode>> getEpisodes(AnimeRef ref) async => const <Episode>[];

  @override
  Future<List<VideoServer>> getServers(EpisodeRef ref) async =>
      const <VideoServer>[];
}

void main() {
  final AnimeSummary clean = _anime('One Piece', genres: <String>['Action']);
  final AnimeSummary adult = _anime('Some Title', genres: <String>['Ecchi']);
  final AnimeSummary secondClean = _anime(
    'Naruto',
    genres: <String>['Adventure'],
  );

  AnimeRepository build(ContentGate gate) => AnimeRepository(
    sources: <AnimeSource>[
      _FakeSource(<AnimeSummary>[clean, adult, secondClean]),
    ],
    gate: () => gate,
  );

  const ContentGate closed = ContentGate(hidesAdult: true);

  group('the gate filters every repository list', () {
    test('the featured feed and its batches drop the hidden work', () async {
      final AnimeRepository repository = build(closed);
      final PagedResult<AnimeSummary> page = await repository.featured();
      expect(page.items.map((AnimeSummary item) => item.title), <String>[
        'One Piece',
        'Naruto',
      ]);

      final List<PagedResult<AnimeSummary>> batches = await repository
          .featuredBatches()
          .toList();
      expect(batches, isNotEmpty);
      for (final PagedResult<AnimeSummary> snapshot in batches) {
        expect(
          snapshot.items.any((AnimeSummary item) => item.title == 'Some Title'),
          isFalse,
        );
      }
    });

    test('search drops it as well', () async {
      final AnimeRepository repository = build(closed);
      final PagedResult<AnimeSummary> results = await repository.search(
        'any',
        const AnimeFilters(),
      );
      expect(results.items.length, 2);
      expect(results.items.first.title, 'One Piece');
    });

    test('the latest feed drops the episodes of hidden works', () async {
      final AnimeRepository repository = build(closed);
      final PagedResult<LatestEpisode> feed = await repository.latestEpisodes();
      expect(feed.items.length, 2);
      expect(
        feed.items.map((LatestEpisode item) => item.animeTitle),
        isNot(contains('Some Title')),
      );
    });

    test('a random title is never a hidden one', () async {
      final AnimeRepository repository = build(closed);
      for (var round = 0; round < 12; round++) {
        final AnimeSummary? pick = await repository.randomTitle();
        expect(pick, isNotNull);
        expect(pick!.title, isNot('Some Title'));
      }
    });
  });

  group('the details route is refused at the repository', () {
    test('an adult title throws the restricted failure', () async {
      final AnimeRepository repository = build(closed);
      await expectLater(
        repository.details(adult.ref),
        throwsA(isA<RestrictedContentFailure>()),
      );
    });

    test('a clean title opens and its related list is filtered', () async {
      final AnimeRepository repository = build(closed);
      final AnimeDetails details = await repository.details(clean.ref);
      expect(details.summary.title, 'One Piece');
      expect(details.related.map((AnimeSummary item) => item.title), <String>[
        'Naruto',
      ]);
    });
  });

  group('enabling the setting brings everything back', () {
    test('the same repository answers fully once the gate opens', () async {
      ContentGate gate = closed;
      final AnimeRepository repository = AnimeRepository(
        sources: <AnimeSource>[
          _FakeSource(<AnimeSummary>[clean, adult, secondClean]),
        ],
        gate: () => gate,
      );

      expect((await repository.featured()).items.length, 2);

      gate = ContentGate.open;
      repository.clearCaches();
      expect((await repository.featured()).items.length, 3);
      expect((await repository.details(adult.ref)).summary.title, 'Some Title');
    });
  });

  group('guests and under-18 accounts', () {
    test('the gate is closed whenever the age is missing', () {
      expect(const ContentGate(hidesAdult: true).hidesAdult, isTrue);
      expect(ContentGate.open.hidesAdult, isFalse);
      // The provider that decides this is covered in content_gate_test.dart;
      // here the contract is only that a closed gate hides and an open one
      // does not.
      expect(const ContentGate(hidesAdult: true).hidesSummary(adult), isTrue);
      expect(ContentGate.open.hidesSummary(adult), isFalse);
    });
  });
}
