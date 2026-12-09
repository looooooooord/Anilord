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

AnimeSummary _anime(
  String title, {
  List<String> genres = const <String>[],
  double? rating,
  String? key,
  String source = 'fake',
}) => AnimeSummary(
  ref: AnimeRef(sourceId: source, key: key ?? title),
  title: title,
  coverUrl: '',
  genres: genres,
  rating: rating,
);

class _Source implements AnimeSource {
  _Source(this.items, {this.found = const <AnimeSummary>[], this.id = 'fake'});

  final List<AnimeSummary> items;

  /// What this catalogue answers when it is asked for a name.
  final List<AnimeSummary> found;

  @override
  final String id;

  @override
  FilterCapabilities get filterCapabilities =>
      const FilterCapabilities(genres: true, sort: true);

  @override
  Future<PagedResult<AnimeSummary>> getFeatured(int page) async =>
      PagedResult<AnimeSummary>(items: items, hasNextPage: false);

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) async =>
      const PagedResult<LatestEpisode>.empty();

  @override
  Future<PagedResult<AnimeSummary>> search(
    String query,
    AnimeFilters filters,
    int page,
  ) async => PagedResult<AnimeSummary>(items: found, hasNextPage: false);

  @override
  Future<AnimeDetails> getDetails(AnimeRef ref) async => AnimeDetails(
    summary: items.firstWhere((AnimeSummary item) => item.ref == ref),
  );

  @override
  Future<List<Episode>> getEpisodes(AnimeRef ref) async => const <Episode>[];

  @override
  Future<List<VideoServer>> getServers(EpisodeRef ref) async =>
      const <VideoServer>[];
}

void main() {
  final AnimeSummary subject = _anime(
    'Naruto',
    genres: <String>['Action', 'Adventure'],
  );
  final AnimeSummary secondSeason = _anime(
    'Naruto Season 2',
    genres: <String>['Action', 'Adventure'],
    rating: 7.9,
  );
  final AnimeSummary actionOnly = _anime(
    'Bleach',
    genres: <String>['Action'],
    rating: 8.4,
  );
  final AnimeSummary otherGenre = _anime(
    'Bakuman',
    genres: <String>['Comedy'],
    rating: 9.1,
  );
  final AnimeSummary adult = _anime(
    'Naruto Special',
    genres: <String>['Action', 'Ecchi'],
    rating: 9.9,
  );

  AnimeRepository build({ContentGate gate = ContentGate.open}) =>
      AnimeRepository(
        sources: <AnimeSource>[
          _Source(<AnimeSummary>[
            subject,
            secondSeason,
            actionOnly,
            otherGenre,
            adult,
          ]),
        ],
        gate: () => gate,
      );

  test('seasons of the same work come first', () async {
    final List<AnimeSummary> related = await build().similarTitles(subject);
    expect(related.first.title, 'Naruto Season 2');
    expect(related.map((AnimeSummary item) => item.title), contains('Bleach'));
    expect(
      related.map((AnimeSummary item) => item.title),
      isNot(contains('Bakuman')),
      reason: 'nothing in common',
    );
    expect(
      related.map((AnimeSummary item) => item.title),
      isNot(contains('Naruto')),
      reason: 'the subject itself is never suggested',
    );
  });

  test('the gate keeps adult suggestions out', () async {
    final List<AnimeSummary> related = await build(
      gate: const ContentGate(hidesAdult: true),
    ).similarTitles(subject);
    expect(
      related.map((AnimeSummary item) => item.title),
      isNot(contains('Naruto Special')),
    );
    expect(related.length, 2);
  });

  test('a catalogue is asked for the work, and only real matches come back', () async {
    final AnimeSummary subject = _anime(
      'ون بيس',
      genres: <String>['Action', 'Adventure'],
    );
    final AnimeSummary secondSeason = _anime(
      'ون بيس الموسم الثاني',
      genres: <String>['Action', 'Adventure'],
      rating: 8.1,
    );
    final AnimeSummary unrelated = _anime(
      'فيلم رومانسي',
      genres: <String>['Romance', 'Comedy'],
      rating: 9.9,
    );
    final AnimeSummary oneSharedTag = _anime(
      'عمل آخر',
      genres: <String>['Action', 'Sports', 'School'],
      rating: 9.5,
    );
    final AnimeRepository repository = AnimeRepository(
      sources: <AnimeSource>[
        _Source(
          <AnimeSummary>[subject],
          found: <AnimeSummary>[secondSeason, unrelated, oneSharedTag],
        ),
      ],
      gate: () => ContentGate.open,
    );

    final List<AnimeSummary> related = await repository.similarTitles(subject);
    expect(related.first.title, 'ون بيس الموسم الثاني');
    expect(
      related.map((AnimeSummary item) => item.title),
      isNot(contains('فيلم رومانسي')),
      reason: 'nothing in common',
    );
    expect(
      related.map((AnimeSummary item) => item.title),
      isNot(contains('عمل آخر')),
      reason: 'one shared tag out of four is not enough',
    );
  });

  test('the same work from two catalogues keeps both copies', () async {
    final AnimeSummary subject = _anime(
      'Naruto',
      genres: <String>['Action', 'Adventure'],
    );
    final AnimeSummary here = _anime(
      'Naruto Season 2',
      genres: <String>['Action', 'Adventure'],
      key: 'here',
    );
    final AnimeSummary there = _anime(
      'Naruto Season 2',
      genres: <String>['Action', 'Adventure'],
      key: 'there',
      source: 'other',
    );
    final AnimeRepository repository = AnimeRepository(
      sources: <AnimeSource>[
        _Source(<AnimeSummary>[subject], found: <AnimeSummary>[here]),
        _Source(
          <AnimeSummary>[],
          found: <AnimeSummary>[there],
          id: 'other',
        ),
      ],
      gate: () => ContentGate.open,
    );

    final List<AnimeSummary> related = await repository.similarTitles(subject);
    // Sources stay isolated: both copies of the season are listed, side by
    // side, so the reader can pick the catalogue.
    expect(
      related.where((AnimeSummary item) => item.title == 'Naruto Season 2'),
      hasLength(2),
    );
  });

  test('the list is bounded', () async {
    final List<AnimeSummary> related = await build().similarTitles(
      subject,
      limit: 1,
    );
    expect(related.length, 1);
  });
}
