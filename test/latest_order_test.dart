import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/settings/adult_content.dart';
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

/// One catalogue that answers with fixed episodes, dated or not.
class _Source implements AnimeSource {
  _Source(this.id, this.items);

  @override
  final String id;
  final List<({String name, DateTime? at})> items;

  @override
  FilterCapabilities get filterCapabilities => const FilterCapabilities();

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) async =>
      PagedResult<LatestEpisode>(
        items: <LatestEpisode>[
          for (final ({String name, DateTime? at}) item in items)
            LatestEpisode(
              animeRef: AnimeRef(sourceId: id, key: item.name),
              animeTitle: item.name,
              episodeRef: EpisodeRef(
                sourceId: id,
                animeKey: item.name,
                key: '${item.name}-1',
              ),
              episodeNumber: 1,
              coverUrl: '',
              releasedAt: item.at,
            ),
        ],
        hasNextPage: false,
      );

  @override
  Future<PagedResult<AnimeSummary>> getFeatured(int page) async =>
      const PagedResult<AnimeSummary>(
        items: <AnimeSummary>[],
        hasNextPage: false,
      );

  @override
  Future<PagedResult<AnimeSummary>> search(
    String query,
    AnimeFilters filters,
    int page,
  ) async => const PagedResult<AnimeSummary>(
    items: <AnimeSummary>[],
    hasNextPage: false,
  );

  @override
  Future<AnimeDetails> getDetails(AnimeRef ref) async =>
      throw UnimplementedError();

  @override
  Future<List<Episode>> getEpisodes(AnimeRef ref) async => const <Episode>[];

  @override
  Future<List<VideoServer>> getServers(EpisodeRef ref) async =>
      const <VideoServer>[];
}

AnimeRepository _repository(List<AnimeSource> sources) => AnimeRepository(
  sources: sources,
  gate: () => ContentGate.open,
);

List<String> _titles(PagedResult<LatestEpisode> page) => <String>[
  for (final LatestEpisode item in page.items) item.animeTitle,
];

void main() {
  final DateTime now = DateTime(2026, 12, 7, 18);

  test('the first page is ordered by release date across catalogues', () async {
    final AnimeRepository repository = _repository(<AnimeSource>[
      _Source('a', <({String name, DateTime? at})>[
        (name: 'a-new', at: now.subtract(const Duration(hours: 2))),
        (name: 'a-old', at: now.subtract(const Duration(days: 9))),
      ]),
      _Source('b', <({String name, DateTime? at})>[
        (name: 'b-new', at: now.subtract(const Duration(minutes: 20))),
        (name: 'b-old', at: now.subtract(const Duration(days: 3))),
      ]),
    ]);

    expect(_titles(await repository.latestEpisodes()), <String>[
      'b-new',
      'a-new',
      'b-old',
      'a-old',
    ]);
  });

  test('a catalogue without dates never pushes its back catalogue up', () async {
    final AnimeRepository repository = _repository(<AnimeSource>[
      _Source('dated', <({String name, DateTime? at})>[
        (name: 'fresh', at: now.subtract(const Duration(minutes: 5))),
        (name: 'yesterday', at: now.subtract(const Duration(days: 1))),
      ]),
      _Source('undated', <({String name, DateTime? at})>[
        (name: 'no-date-1', at: null),
        (name: 'no-date-2', at: null),
      ]),
    ]);

    expect(_titles(await repository.latestEpisodes()), <String>[
      'fresh',
      'yesterday',
      'no-date-1',
      'no-date-2',
    ]);
  });

  test('a later page is appended without moving what is on screen', () async {
    final AnimeRepository repository = _repository(<AnimeSource>[
      _Source('a', <({String name, DateTime? at})>[
        (name: 'a-1', at: now),
      ]),
      _Source('b', <({String name, DateTime? at})>[
        (name: 'b-1', at: now.subtract(const Duration(days: 4))),
      ]),
    ]);

    final PagedResult<LatestEpisode> first = await repository.latestEpisodes();
    expect(_titles(first), <String>['a-1', 'b-1']);

    final PagedResult<LatestEpisode> next = await repository
        .nextLatestEpisodes();
    expect(
      _titles(next).take(2),
      <String>['a-1', 'b-1'],
      reason: 'the cards already shown keep their order',
    );
  });
}
