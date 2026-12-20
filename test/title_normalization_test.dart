import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/support/title_normalization.dart';

AnimeSummary _anime(String title, {String? alt, AnimeType? type}) =>
    AnimeSummary(
      ref: AnimeRef(sourceId: 's', key: title),
      title: title,
      alternativeTitle: alt,
      coverUrl: '',
      type: type ?? AnimeType.unknown,
    );

void main() {
  group('title normalization', () {
    test('folds case, diacritics, punctuation and Arabic letters', () {
      expect(foldTitle('  هجومُ العمالقة!! '), 'هجوم العمالقه');
      expect(foldTitle('ONE-PIECE: Wano'), 'one piece wano');
      expect(foldTitle('ناروتو ٢'), 'ناروتو 2');
    });

    test('removes season and part markers in both languages', () {
      expect(parseTitle('Naruto Season 2').baseKey, 'naruto');
      expect(parseTitle('Naruto Season 2').seasonNumber, 2);
      expect(parseTitle('Naruto 2nd Season').seasonNumber, 2);
      expect(parseTitle('Naruto Part 2').seasonNumber, 2);
      expect(parseTitle('Naruto II').seasonNumber, 2);
      expect(parseTitle('Naruto II').baseKey, 'naruto');
      expect(parseTitle('ناروتو - الموسم الثاني').baseKey, 'ناروتو');
      expect(parseTitle('ناروتو - الموسم الثاني').seasonNumber, 2);
      expect(parseTitle('ناروتو الجزء الثالث').seasonNumber, 3);
    });

    test('removes type and dub words from the base key', () {
      expect(parseTitle('One Piece Film: Red').typeHint, AnimeType.movie);
      expect(parseTitle('Naruto OVA').typeHint, AnimeType.ova);
      expect(parseTitle('Naruto Special').typeHint, AnimeType.special);
      expect(parseTitle('ناروتو مدبلج').dub, isTrue);
      expect(parseTitle('ناروتو مدبلج').baseKey, 'ناروتو');
      expect(parseTitle('Naruto Dubbed').baseKey, 'naruto');
      expect(
        franchiseKeysOf('Naruto', alternativeTitle: 'ناروتو'),
        containsAll(<String>['naruto', 'ناروتو']),
      );
    });

    test('builds one franchise key for seasons and versions', () {
      final Set<String> a = franchiseKeysOfSummary(
        _anime('Attack on Titan Season 2'),
      );
      final Set<String> b = franchiseKeysOfSummary(
        _anime('Attack on Titan 2nd Season'),
      );
      final Set<String> c = franchiseKeysOfSummary(
        _anime('Attack on Titan'),
      );
      expect(a, b);
      expect(a, c);
      expect(a.single, 'attack on titan');
    });

    test('type detection from source data and title markers', () {
      expect(
        detectAnimeType(
          sourceType: AnimeType.movie,
          title: 'Some Title',
        ),
        AnimeType.movie,
      );
      expect(
        detectAnimeType(sourceType: AnimeType.unknown, title: 'X فيلم'),
        AnimeType.movie,
      );
      expect(
        detectAnimeType(sourceType: AnimeType.unknown, title: 'X أوفا'),
        AnimeType.ova,
      );
      expect(
        detectAnimeType(
          sourceType: AnimeType.unknown,
          title: 'X حلقة خاصة',
        ),
        AnimeType.special,
      );
      expect(
        isUpcoming(status: AnimeStatus.upcoming, title: 'X'),
        isTrue,
      );
      expect(
        isUpcoming(status: AnimeStatus.ongoing, title: 'X قريباً'),
        isTrue,
      );
    });
  });
}
