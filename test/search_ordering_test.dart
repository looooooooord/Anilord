import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/support/search_ordering.dart';
import 'package:flutter_test/flutter_test.dart';

AnimeSummary _anime(
  String title, {
  String source = 'catalogue',
  AnimeType type = AnimeType.tv,
  bool dubbed = false,
  AnimeStatus status = AnimeStatus.completed,
  int? year,
  String? alt,
}) => AnimeSummary(
  ref: AnimeRef(sourceId: source, key: '$source|$title'),
  title: title,
  alternativeTitle: alt,
  coverUrl: '',
  type: type,
  dubbed: dubbed,
  status: status,
  year: year,
);

void main() {
  test('seasons stay grouped in season order, then movie, OVA, special, '
      'dubbed, upcoming', () {
    final List<AnimeSummary> ordered = orderSearchResults(
      'Naruto',
      <AnimeSummary>[
        _anime('Naruto Season 3'),
        _anime('Naruto Season 2'),
        _anime('Bleach'),
        _anime('Naruto Season 1'),
        _anime('Naruto the Movie', type: AnimeType.movie, year: 2004),
        _anime('Naruto OVA', type: AnimeType.ova, year: 2003),
        _anime('Naruto Special', type: AnimeType.special, year: 2005),
        _anime('Naruto مدبلج', dubbed: true),
        _anime('Naruto Next', status: AnimeStatus.upcoming),
      ],
    );
    final List<String> titles = ordered
        .map((AnimeSummary item) => item.title)
        .toList();
    expect(titles.first, 'Naruto Season 1');
    expect(
      titles.indexOf('Naruto Season 1'),
      lessThan(titles.indexOf('Naruto Season 2')),
    );
    expect(
      titles.indexOf('Naruto Season 2'),
      lessThan(titles.indexOf('Naruto Season 3')),
    );
    expect(
      titles.indexOf('Naruto Season 3'),
      lessThan(titles.indexOf('Naruto the Movie')),
    );
    expect(
      titles.indexOf('Naruto the Movie'),
      lessThan(titles.indexOf('Naruto OVA')),
    );
    expect(
      titles.indexOf('Naruto OVA'),
      lessThan(titles.indexOf('Naruto Special')),
    );
    expect(
      titles.indexOf('Naruto Special'),
      lessThan(titles.indexOf('Naruto مدبلج')),
    );
    expect(
      titles.indexOf('Naruto مدبلج'),
      lessThan(titles.indexOf('Naruto Next')),
    );
    expect(titles.last, 'Bleach');
  });

  test('exact and closest matches come before partial and other works', () {
    final List<AnimeSummary> ordered = orderSearchResults(
      'Bleach',
      <AnimeSummary>[
        _anime('Bleach: Thousand-Year Blood War'),
        _anime('Bleach'),
        _anime('Bleach Movie', type: AnimeType.movie),
      ],
    );
    expect(ordered.first.title, 'Bleach');
  });

  test('alternative titles and typos still match', () {
    final AnimeSummary arabic = _anime('ناروتو', alt: 'Naruto');
    final AnimeSummary typo = _anime('Narutu');
    final AnimeSummary unrelated = _anime('Cooking Show');
    final List<AnimeSummary> ordered = orderSearchResults(
      'Naruto',
      <AnimeSummary>[unrelated, typo, arabic],
    );
    expect(ordered.last.title, 'Cooking Show');
    expect(
      ordered.map((AnimeSummary item) => item.title).take(2),
      containsAll(<String>['ناروتو', 'Narutu']),
    );
  });

  test('duplicates are removed', () {
    final AnimeSummary once = _anime('Naruto');
    final List<AnimeSummary> ordered = orderSearchResults(
      'Naruto',
      <AnimeSummary>[once, once],
    );
    expect(ordered.length, 1);
  });
}
