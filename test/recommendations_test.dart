import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/support/recommendations.dart';

AnimeSummary _anime(
  String title, {
  String source = 'catalogue',
  List<String> genres = const <String>[],
  AnimeType type = AnimeType.tv,
  int? year,
  bool dubbed = false,
  AnimeStatus status = AnimeStatus.completed,
  String? key,
}) => AnimeSummary(
  ref: AnimeRef(sourceId: source, key: key ?? title),
  title: title,
  coverUrl: '',
  genres: genres,
  type: type,
  year: year,
  dubbed: dubbed,
  status: status,
);

void main() {
  final AnimeSummary subjectAnime = _anime(
    'Naruto',
    genres: <String>['Action', 'Adventure'],
    year: 2002,
  );
  final AnimeSummary relation = _anime(
    'Naruto: The Lost Tale',
    type: AnimeType.special,
    genres: <String>['Action'],
    year: 2005,
    key: 'relation-1',
  );
  final AnimeDetails subject = AnimeDetails(
    summary: subjectAnime,
    related: <AnimeSummary>[relation],
  );

  test('same-source franchise order: seasons, movie, OVA, special', () {
    final List<AnimeSummary> pool = <AnimeSummary>[
      _anime('Naruto Season 3'),
      _anime('Naruto Season 1'),
      _anime('Naruto Season 2'),
      _anime('Naruto the Movie', type: AnimeType.movie, year: 2004),
      _anime('Naruto OVA', type: AnimeType.ova, year: 2003),
      relation,
      _anime('Bleach', genres: <String>['Action'], year: 2004),
    ];
    final List<AnimeSummary> result = rankSameSourceFranchise(
      subject: subject,
      candidates: pool,
    );
    expect(
      result.map((AnimeSummary item) => item.title).toList(),
      <String>[
        'Naruto Season 1',
        'Naruto Season 2',
        'Naruto Season 3',
        'Naruto the Movie',
        'Naruto OVA',
        'Naruto: The Lost Tale',
      ],
    );
  });

  test('source relation data wins over a different title', () {
    final List<AnimeSummary> result = rankSameSourceFranchise(
      subject: subject,
      candidates: <AnimeSummary>[
        relation,
        _anime('Completely Different Title', key: 'other'),
      ],
    );
    expect(result.map((AnimeSummary item) => item.title), <String>[
      'Naruto: The Lost Tale',
    ]);
  });

  test('other sources keep only dubbed / alternative versions', () {
    final List<AnimeSummary> result = rankOtherSourceVersions(
      subject: subject,
      candidates: <AnimeSummary>[
        _anime(
          'Naruto',
          source: 'cartoon-sp',
          dubbed: true,
          key: 'alt-1',
        ),
        _anime('Naruto Season 2', source: 'cartoon-sp', dubbed: true),
        _anime(
          'Naruto Madagascar Adventures',
          source: 'cartoon-sp',
          key: 'unrelated',
        ),
      ],
    );
    expect(result.map((AnimeSummary item) => item.title), <String>['Naruto']);
  });

  test('similar works fill only under six and keep the threshold', () {
    final AnimeDetails noFranchise = AnimeDetails(
      summary: _anime(
        'Unique Work',
        genres: <String>['Action', 'Adventure'],
      ),
    );
    final List<AnimeSummary> pool = <AnimeSummary>[
      _anime('Action One', genres: <String>['Action', 'Adventure']),
      _anime('Action Two', genres: <String>['Action', 'Adventure']),
      _anime('Sports Only', genres: <String>['Sports']),
      _anime('One Shared', genres: <String>['Action', 'Comedy']),
      _anime('No Genres'),
    ];
    final RecommendationGroups groups = buildRecommendationGroups(
      subject: noFranchise,
      sameSourceCandidates: pool,
      otherSourceCandidates: const <AnimeSummary>[],
      limit: 12,
    );
    final List<String> titles = groups.merged
        .map((AnimeSummary item) => item.title)
        .toList();
    expect(titles, containsAll(<String>['Action One', 'Action Two']));
    expect(titles, isNot(contains('Sports Only')));
    expect(titles, isNot(contains('No Genres')));

    final List<AnimeSummary> sixFranchise = <AnimeSummary>[
      for (int season = 1; season <= 6; season++)
        _anime('Unique Work Season $season'),
    ];
    final RecommendationGroups full = buildRecommendationGroups(
      subject: noFranchise,
      sameSourceCandidates: <AnimeSummary>[...sixFranchise, ...pool],
      otherSourceCandidates: const <AnimeSummary>[],
      limit: 12,
    );
    expect(full.sameSource.length, 6);
    expect(full.similar, isEmpty, reason: 'six items already fill the shelf');
  });

  test('a work with no relatives hides the section', () {
    final RecommendationGroups groups = buildRecommendationGroups(
      subject: AnimeDetails(
        summary: _anime('Nothing Alike', genres: <String>['Sports']),
      ),
      sameSourceCandidates: <AnimeSummary>[
        _anime('Cooking Show', genres: <String>['Cooking']),
        _anime('Space Drama', genres: <String>['Sci-Fi']),
      ],
      otherSourceCandidates: <AnimeSummary>[
        _anime('Another Show', source: 'cartoon-sp', genres: <String>['Comedy']),
      ],
    );
    expect(groups.merged, isEmpty);
  });

  test('the content gate hides adult candidates and self is excluded', () {
    const ContentGate closed = ContentGate(hidesAdult: true);
    final AnimeDetails adultSubject = AnimeDetails(
      summary: _anime(
        'Naruto',
        genres: <String>['Action'],
      ),
    );
    final List<AnimeSummary> result = rankSameSourceFranchise(
      subject: adultSubject,
      candidates: <AnimeSummary>[
        subjectAnime,
        _anime(
          'Naruto Season 2',
          genres: <String>['Ecchi'],
          key: 'adult',
        ),
        _anime('Naruto Season 3', key: 'clean'),
      ],
      gate: closed,
    );
    expect(result.map((AnimeSummary item) => item.title), <String>[
      'Naruto Season 3',
    ]);
  });

  test('each item appears once', () {
    final AnimeSummary duplicate = _anime('Naruto Season 2');
    final List<AnimeSummary> result = rankSameSourceFranchise(
      subject: AnimeDetails(summary: subjectAnime),
      candidates: <AnimeSummary>[duplicate, duplicate],
    );
    expect(result.length, 1);
  });
}
