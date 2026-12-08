import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/sources/sources/cartoon_source.dart';
import 'package:anilord/core/sources/title_affinity.dart';

class _Show {
  const _Show(this.title);
  final String title;
}

void main() {
  test('a franchise reads seasons first, then its films, then its dub', () {
    final List<_Show> ordered = TitleAffinity.orderFranchise(<_Show>[
      const _Show('ون بيس مدبلج'),
      const _Show('ون بيس الموسم الثالث'),
      const _Show('ون بيس فيلم'),
      const _Show('ون بيس'),
      const _Show('ون بيس الموسم الثاني'),
      const _Show('ناروتو'),
    ], (_Show show) => show.title);

    expect(
      ordered.map((_Show show) => show.title),
      <String>[
        'ون بيس',
        'ون بيس الموسم الثاني',
        'ون بيس الموسم الثالث',
        'ون بيس فيلم',
        'ون بيس مدبلج',
        'ناروتو',
      ],
    );
  });

  test('an English list reads Season 1, 2 then the movie', () {
    final List<_Show> ordered = TitleAffinity.orderFranchise(<_Show>[
      const _Show('Attack on Titan Movie'),
      const _Show('Attack on Titan Season 2'),
      const _Show('Attack on Titan'),
    ], (_Show show) => show.title);
    expect(
      ordered.map((_Show show) => show.title),
      <String>[
        'Attack on Titan',
        'Attack on Titan Season 2',
        'Attack on Titan Movie',
      ],
    );
  });

  test('the catalogue match order puts the closest title first', () {
    final List<Map<String, dynamic>> shows = <Map<String, dynamic>>[
      <String, dynamic>{'title': 'Naruto Shippuden', 'category': 'أكشن'},
      <String, dynamic>{'title': 'Naruto', 'category': 'أكشن'},
      <String, dynamic>{'title': 'Bleach', 'category': 'أكشن'},
    ];
    // An Arabic query does not match these English titles: no result is
    // invented for it.
    expect(orderedShowIndexes(shows, 'ناروتو', isSpace: false), isEmpty);

    final List<int> english = orderedShowIndexes(shows, 'naruto', isSpace: false);
    expect(english.first, 1);
    expect(english, isNot(contains(2)));
  });

  test('an empty query keeps the whole catalogue in its own order', () {
    final List<Map<String, dynamic>> shows = <Map<String, dynamic>>[
      <String, dynamic>{'name': 'ب'},
      <String, dynamic>{'name': 'أ'},
    ];
    expect(orderedShowIndexes(shows, '  ', isSpace: true), <int>[0, 1]);
  });
}
