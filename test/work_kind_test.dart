import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/movie_work.dart';

AnimeSummary _work({
  AnimeType type = AnimeType.tv,
  AnimeStatus status = AnimeStatus.ongoing,
}) => AnimeSummary(
  ref: const AnimeRef(sourceId: 'catalogue', key: '1'),
  title: 'Work',
  coverUrl: '',
  type: type,
  status: status,
);

void main() {
  test('only a movie type is a film', () {
    expect(isMovieWork(_work(type: AnimeType.movie)), isTrue);
    expect(isMovieWork(_work(type: AnimeType.tv)), isFalse);
    expect(isMovieWork(_work(type: AnimeType.ova)), isFalse);
    expect(isMovieWork(_work(type: AnimeType.special)), isFalse);
  });

  test('only the upcoming status is upcoming', () {
    expect(
      isUpcomingWork(_work(status: AnimeStatus.upcoming)),
      isTrue,
    );
    expect(isUpcomingWork(_work(status: AnimeStatus.ongoing)), isFalse);
    expect(isUpcomingWork(_work(status: AnimeStatus.completed)), isFalse);
    expect(isUpcomingWork(_work(status: AnimeStatus.unknown)), isFalse);
  });

  test('an upcoming movie is both, and follows the upcoming rules', () {
    final AnimeSummary film = _work(
      type: AnimeType.movie,
      status: AnimeStatus.upcoming,
    );
    expect(isMovieWork(film), isTrue);
    expect(isUpcomingWork(film), isTrue);
  });

  test('specials and OVA are short works, not films', () {
    expect(isSpecialWork(_work(type: AnimeType.ova)), isTrue);
    expect(isSpecialWork(_work(type: AnimeType.special)), isTrue);
    expect(isSpecialWork(_work(type: AnimeType.movie)), isFalse);
  });
}
