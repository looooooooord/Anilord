import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations_ar.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/movie_work.dart';

AnimeSummary _work(AnimeType type) => AnimeSummary(
  ref: const AnimeRef(sourceId: 's', key: 'k'),
  title: 'اسم',
  coverUrl: '',
  type: type,
);

void main() {
  const AppNumbers numbers = AppNumbers(languageCode: 'ar');
  final AppLocalizationsAr l10n = AppLocalizationsAr();

  group('movie detection', () {
    test('only a movie type is a movie', () {
      expect(isMovieWork(_work(AnimeType.movie)), isTrue);
      for (final AnimeType type in <AnimeType>[
        AnimeType.tv,
        AnimeType.ova,
        AnimeType.ona,
        AnimeType.special,
        AnimeType.unknown,
      ]) {
        expect(isMovieWork(_work(type)), isFalse, reason: type.name);
      }
    });
  });

  group('runtime', () {
    test('hours and minutes', () {
      expect(
        movieRuntimeLabel(l10n, numbers, const Duration(minutes: 105)),
        '1 س 45 د',
      );
    });

    test('minutes alone', () {
      expect(
        movieRuntimeLabel(l10n, numbers, const Duration(minutes: 45)),
        '45 د',
      );
    });

    test('remaining time from the watched fraction', () {
      expect(
        movieRemainingLabel(l10n, numbers, const Duration(minutes: 100), 0.25),
        'متبقٍ 75 د',
      );
    });

    test('remaining never reaches zero while the film is unfinished', () {
      expect(
        movieRemainingLabel(l10n, numbers, const Duration(minutes: 60), 0.999),
        'متبقٍ 1 د',
      );
    });
  });

  test('a saved film carries its mark', () {
    expect(movieName('اسم الفيلم'), 'اسم الفيلم 🍿');
  });
}
