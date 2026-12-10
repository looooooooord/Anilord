import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/features/explore/domain/search_sections.dart';

AnimeSummary _item(
  String title, {
  AnimeType type = AnimeType.tv,
  String sourceId = 'catalogue',
}) => AnimeSummary(
  ref: AnimeRef(sourceId: sourceId, key: title),
  title: title,
  coverUrl: '',
  type: type,
);

void main() {
  group('sections', () {
    test('an unknown type is a series, never a movie', () {
      expect(
        searchSectionOf(_item('a', type: AnimeType.unknown)),
        SearchSection.series,
      );
      expect(
        searchSectionOf(_item('b', type: AnimeType.ona)),
        SearchSection.series,
      );
    });

    test('movies, OVA and specials get their own shelf', () {
      expect(
        searchSectionOf(_item('m', type: AnimeType.movie)),
        SearchSection.movies,
      );
      expect(
        searchSectionOf(_item('o', type: AnimeType.ova)),
        SearchSection.specials,
      );
      expect(
        searchSectionOf(_item('s', type: AnimeType.special)),
        SearchSection.specials,
      );
    });

    test('a dubbed movie stays in the dubbed shelf only', () {
      final AnimeSummary dubbed = _item(
        'd',
        type: AnimeType.movie,
        sourceId: kDubbedSourceId,
      );
      expect(searchSectionOf(dubbed), SearchSection.dubbed);
      final List<SearchSectionResult> sections = groupSearchResults(
        <AnimeSummary>[dubbed],
      );
      expect(sections, hasLength(1));
      expect(sections.single.items.single.title, 'd');
    });
  });

  group('ordering', () {
    test('shelves follow series, movies, specials, dubbed', () {
      final List<SearchSectionResult> sections = groupSearchResults(
        <AnimeSummary>[
          _item('dubbed', sourceId: kDubbedSourceId),
          _item('special', type: AnimeType.special),
          _item('movie', type: AnimeType.movie),
          _item('series'),
        ],
      );
      expect(
        sections.map((SearchSectionResult row) => row.section),
        <SearchSection>[
          SearchSection.series,
          SearchSection.movies,
          SearchSection.specials,
          SearchSection.dubbed,
        ],
      );
    });

    test('the order inside a shelf never changes', () {
      final List<AnimeSummary> ordered = <AnimeSummary>[
        _item('one'),
        _item('movie', type: AnimeType.movie),
        _item('two'),
      ];
      final List<SearchSectionResult> sections = groupSearchResults(ordered);
      expect(
        sections.first.items.map((AnimeSummary item) => item.title),
        <String>['one', 'two'],
      );
    });

    test('an empty shelf is absent', () {
      final List<SearchSectionResult> sections = groupSearchResults(
        <AnimeSummary>[_item('a')],
      );
      expect(sections, hasLength(1));
      expect(sections.single.section, SearchSection.series);
    });

    test('a chip narrows the shelves to one kind', () {
      final List<SearchSectionResult> sections = groupSearchResults(
        <AnimeSummary>[
          _item('a'),
          _item('movie', type: AnimeType.movie),
        ],
        only: SearchSection.movies,
      );
      expect(sections, hasLength(1));
      expect(sections.single.section, SearchSection.movies);
    });
  });

  group('progressive answers', () {
    test('new items append without a duplicate or a reorder', () {
      final AnimeSummary a = _item('a');
      final AnimeSummary b = _item('b');
      final List<AnimeSummary> next = appendNewResults(
        <AnimeSummary>[a],
        <AnimeSummary>[b, a],
      );
      expect(
        next.map((AnimeSummary item) => item.title),
        <String>['a', 'b'],
      );
    });
  });
}
