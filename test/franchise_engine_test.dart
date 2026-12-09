import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/sources/franchise/franchise_engine.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';

AnimeSummary _anime(
  String title, {
  String source = 'catalogue',
  String? key,
  AnimeType type = AnimeType.unknown,
  int? year,
  String? alternativeTitle,
}) => AnimeSummary(
  ref: AnimeRef(sourceId: source, key: key ?? title),
  title: title,
  alternativeTitle: alternativeTitle,
  coverUrl: '',
  genres: const <String>[],
  type: type,
  year: year,
);

void main() {
  final FranchiseEngine engine = FranchiseEngine();

  group('normalize', () {
    test('folds the Arabic letters and drops the harakat and tatweel', () {
      expect(TitleKey.words('الْهُجُومُ عَلَى العَمَالِقَة'), <String>[
        'الهجوم',
        'علي',
        'العمالقه',
      ]);
      expect(TitleKey.words('إلى أُسرة'), <String>['الي', 'اسره']);
      expect(TitleKey.key('Shingeki   no Kyojin!'), 'kyojin no shingeki');
      expect(TitleKey.words('Season ٢ الجزء ٣'), <String>[
        'season',
        '2',
        'الجزء',
        '3',
      ]);
    });
  });

  group('parse', () {
    test('reads an English season, part and final season', () {
      expect(engine.parseTitle('Attack on Titan Season 2').season, 2);
      expect(engine.parseTitle('Attack on Titan S3').season, 3);
      expect(engine.parseTitle('Attack on Titan 2nd Season').season, 2);
      expect(engine.parseTitle('Attack on Titan Part 2').part, 2);
      expect(engine.parseTitle('Attack on Titan Final Season').season, 99);
      expect(engine.parseTitle('Overlord II').season, 2);
      expect(
        engine.parseTitle('Attack on Titan').base.toLowerCase(),
        'attack on titan',
      );
    });

    test('reads an Arabic season, part and final season', () {
      expect(engine.parseTitle('هجوم العمالقة الموسم الثاني').season, 2);
      expect(engine.parseTitle('هجوم العمالقة الجزء 2').part, 2);
      expect(engine.parseTitle('هجوم العمالقة الموسم الأخير').season, 99);
      expect(engine.parseTitle('هجوم العمالقة').season, 1);
    });

    test('keeps a number that belongs to the name', () {
      final ParsedTitle mob = engine.parseTitle('Mob Psycho 100');
      expect(mob.season, 1);
      expect(mob.base, 'Mob Psycho 100');

      final ParsedTitle kaiju = engine.parseTitle('Kaiju No. 8');
      expect(kaiju.season, 1);
      expect(kaiju.base, 'Kaiju No. 8');
    });

    test('reads the form and the dub marker', () {
      final ParsedTitle movie = engine.parseTitle('ون بيس فيلم');
      expect(movie.type, AnimeType.movie);
      expect(movie.dubbed, isFalse);

      final ParsedTitle dubbed = engine.parseTitle('هجوم العمالقة مدبلج');
      expect(dubbed.dubbed, isTrue);
      expect(dubbed.key, engine.parseTitle('هجوم العمالقة').key);

      final ParsedTitle ova = engine.parseTitle('Attack on Titan OVA');
      expect(ova.type, AnimeType.ova);
    });

    test('the source metadata wins over the title', () {
      final AnimeSummary item = _anime(
        'Attack on Titan',
        type: AnimeType.movie,
        year: 2022,
      );
      final ParsedTitle parsed = engine.parse(item);
      expect(parsed.type, AnimeType.movie);
      expect(parsed.year, 2022);
    });
  });

  group('aliases', () {
    test('an Arabic name and its romaji name share one franchise', () {
      expect(
        engine.franchiseKey('هجوم العمالقة'),
        engine.franchiseKey('Attack on Titan'),
      );
      expect(
        engine.franchiseKey('Shingeki no Kyojin'),
        engine.franchiseKey('Attack on Titan'),
      );
      expect(
        engine.franchiseKey('المحقق كونان'),
        engine.franchiseKey('Detective Conan'),
      );
      expect(engine.franchiseKey('Meitantei Conan'), engine.franchiseKey('Detective Conan'));
    });

    test('a learned link joins two names for the rest of the session', () {
      engine.aliases.learn('Sousou no Frieren', 'Frieren');
      expect(engine.franchiseKey('Sousou no Frieren'), engine.franchiseKey('Frieren'));
    });
  });

  group('franchise order', () {
    test('Attack on Titan reads seasons, film, specials, then the dub', () {
      final List<AnimeSummary> items = <AnimeSummary>[
        _anime('Attack on Titan Movie', type: AnimeType.movie, year: 2024),
        _anime('Attack on Titan Final Season', key: 'aot-final'),
        _anime('Attack on Titan Season 2', key: 'aot-s2'),
        _anime('Attack on Titan', key: 'aot-1'),
        _anime('Attack on Titan OVA', type: AnimeType.ova),
        _anime('هجوم العمالقة مدبلج', key: 'aot-dub'),
        _anime('Attack on Titan Movie', type: AnimeType.movie, year: 2015, key: 'aot-movie-2015'),
        _anime('Naruto'),
      ];

      final SearchRanking ranking = engine.rank(items, 'Attack on Titan');
      final List<String> aot = <String>[
        for (final AnimeSummary item in ranking.groups.first.all) item.title,
      ];

      expect(ranking.groups.first.title, 'Attack on Titan');
      expect(aot.take(4).toList(), <String>[
        'Attack on Titan',
        'Attack on Titan Season 2',
        'Attack on Titan Final Season',
        'Attack on Titan Movie',
      ]);
      expect(aot[4], 'Attack on Titan Movie');
      expect(aot[5], 'Attack on Titan OVA');
      expect(aot.last, 'هجوم العمالقة مدبلج');
      // Another work that does not match the query stays behind it.
      expect(ranking.groups.length, 2);
      expect(ranking.groups[1].tier, greaterThan(ranking.groups[0].tier));
    });

    test('the movies read oldest first', () {
      final List<AnimeSummary> items = <AnimeSummary>[
        _anime('Conan Movie', type: AnimeType.movie, year: 2023, key: 'c-2023'),
        _anime('Conan Movie', type: AnimeType.movie, year: 1997, key: 'c-1997'),
        _anime('Conan Movie', type: AnimeType.movie, year: 2010, key: 'c-2010'),
      ];
      final FranchiseGroup group = engine.group(items).first;
      expect(
        <int?>[for (final AnimeSummary item in group.movies) item.year],
        <int?>[1997, 2010, 2023],
      );
    });
  });

  group('search ranking', () {
    test('the same franchise from two catalogues stays side by side', () {
      final List<AnimeSummary> items = <AnimeSummary>[
        _anime('Attack on Titan', key: 'a', source: 'catalogue'),
        _anime('Attack on Titan', key: 'a', source: 'cartoon-sp'),
        _anime('Attack on Titan Season 2', key: 'b', source: 'cartoon-tg'),
      ];
      final SearchRanking ranking = engine.rank(items, 'attack');
      expect(ranking.groups, hasLength(1));
      expect(ranking.flat, hasLength(3));
    });

    test('a typo still finds the franchise', () {
      final List<AnimeSummary> items = <AnimeSummary>[
        _anime('Attack on Titan'),
        _anime('Bleach'),
      ];
      final SearchRanking ranking = engine.rank(items, 'atack on titen');
      expect(ranking.groups.first.title, 'Attack on Titan');
      expect(ranking.groups.first.tier, 2);
    });

    test('an unrelated work that shares one word goes last', () {
      final List<AnimeSummary> items = <AnimeSummary>[
        _anime('Naruto Season 2', key: 'n2'),
        _anime('Naruto'),
        _anime('Naruto the Movie', type: AnimeType.movie),
        _anime('Bleach', key: 'bleach'),
      ];
      final SearchRanking ranking = engine.rank(items, 'naruto');
      expect(ranking.groups.first.title, 'Naruto');
      expect(
        <String>[
          for (final AnimeSummary item in ranking.groups.first.all) item.title,
        ],
        <String>['Naruto', 'Naruto Season 2', 'Naruto the Movie'],
      );
      expect(ranking.groups.last.title, 'Bleach');
    });
  });
}
