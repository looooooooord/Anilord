import 'dart:convert';
import 'dart:typed_data';

import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/sources/extractors/video_extractors.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/sources/cartoon_source.dart';
import 'package:anilord/core/sources/sources/catalogue_source.dart';
import 'package:anilord/core/sources/support/search_index.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Serves saved JSON bodies by URL path, with no network.
class _FixtureAdapter implements HttpClientAdapter {
  _FixtureAdapter(this.routes);

  final Map<String, Object?> routes;
  final List<String> requested = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requested.add(options.uri.toString());
    final String path = options.uri.path;
    final Object? body =
        routes[path] ?? routes['${options.uri.path}?${options.uri.query}'];
    if (body == null) {
      return ResponseBody.fromString('', 404);
    }
    final String text = body is String ? body : jsonEncode(body);
    return ResponseBody.fromString(
      text,
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Dio _dio(Map<String, Object?> routes) {
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://fixture.test'));
  dio.httpClientAdapter = _FixtureAdapter(routes);
  return dio;
}

CatalogueSource _catalogueSource() {
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://fixture.test'));
  dio.httpClientAdapter = _FixtureAdapter(<String, Object?>{});
  final FirestoreClient firestore = FirestoreClient(dio);
  final SearchIndexClient index = SearchIndexClient(dio, firestore);
  return CatalogueSource(index, firestore, VideoExtraction(dio));
}

void main() {
  group('Catalogue adapter parsing', () {
    final CatalogueSource source = _catalogueSource();

    test('latest maps rating, genres, cover fallback, real episode number and date', () {
      final LatestEpisode item = source.parseLatestForTest(<String, dynamic>{
        'anime_id': 'anime-1',
        'name': 'عنوان',
        'episode_id': '998877',
        'episode_name': 'الحلقة ١٢',
        'poster': <String, dynamic>{'large': 'https://img.test/p.jpg'},
        'tags': <String>['أكشن', 'مغامرة'],
        'type': 'TV',
        'rating': <String, dynamic>{'rate': 8.2},
        'date': <String, dynamic>{
          'seconds': <String, dynamic>{'value': '1700000000'},
        },
      });
      expect(item.episodeNumber, 12);
      expect(item.rating, 8);
      expect(item.genres, <String>['أكشن', 'مغامرة']);
      expect(item.coverUrl, 'https://img.test/p.jpg');
      expect(item.releasedAt, isNotNull);
      expect(item.releasedAt!.year, 2023);
      expect(item.isMovie, isFalse);
    });

    test(
      'timestamp accepts seconds, milliseconds, strings and nested maps',
      () {
        final DateTime? seconds = CatalogueSource.parseTimestampForTest(
          1700000000,
        );
        final DateTime? millis = CatalogueSource.parseTimestampForTest(
          1700000000000,
        );
        final DateTime? iso = CatalogueSource.parseTimestampForTest(
          '2024-02-03T10:00:00Z',
        );
        final DateTime? nested = CatalogueSource.parseTimestampForTest(
          <String, dynamic>{'_seconds': 1700000000},
        );
        expect(seconds, millis);
        expect(nested, seconds);
        expect(iso!.year, 2024);
        expect(CatalogueSource.parseTimestampForTest(null), isNull);
        expect(CatalogueSource.parseTimestampForTest('not a date'), isNull);
      },
    );

    test(
      'summary detects movie, upcoming, canonical path and rating scale',
      () {
        final AnimeSummary movie = source.parseSummaryForTest(<String, dynamic>{
          'objectID': 'm1',
          'name': 'فيلم تجريبي',
          'doc_ref': '/anime_list/m1/',
          'details': <String, dynamic>{'type': 'Movie', 'state': 'قريباً'},
          'rating': 7.5,
        });
        expect(movie.type, AnimeType.movie);
        expect(movie.status, AnimeStatus.upcoming);
        expect(movie.ref.path, 'anime_list/m1');
        expect(movie.rating, 7.5);

        final AnimeSummary high = source.parseSummaryForTest(<String, dynamic>{
          'anime_id': 's1',
          'name': 'مسلسل',
          'rating': <String, dynamic>{'rate': 85},
        });
        expect(high.rating, 8.5);
      },
    );
  });

  group('Cartoon classic adapter parsing from fixtures', () {
    test(
      'latest enriches genres, rating and cover from the catalogue',
      () async {
        final Map<String, Object?> routes = <String, Object?>{
          '/api/tvshows': <Map<String, Object?>>[
            <String, Object?>{
              'id': 5,
              'title': 'كرتون',
              'poster_cover': 'poster.jpg',
              'category': 'كرتون',
              'rating': 4.5,
            },
          ],
          '/api/recentEpisodes': <Map<String, Object?>>[
            <String, Object?>{
              'id': 55,
              'tv_series_id': 5,
              'name': 'كرتون',
              'number': 3,
              'cover_full_path': '/uploads/thumb.jpg',
              'created_at': '2026-12-20T10:00:00Z',
            },
          ],
        };
        final CartoonSource source = CartoonSource(
          _dio(routes),
          catalogue: CartoonCatalogue.classic,
          bases: const <String>['https://fixture.test'],
        );
        final result = await source.getLatestEpisodes(0);
        expect(result.items, hasLength(1));
        final LatestEpisode item = result.items.single;
        expect(item.episodeNumber, 3);
        expect(item.coverUrl, 'https://fixture.test/uploads/thumb.jpg');
        expect(item.genres, isNotEmpty);
        expect(item.rating, 9);
        expect(item.releasedAt, isNotNull);
        expect(await source.getLatestEpisodes(1), isEmpty);
      },
    );

    test('episodes unwrap an envelope and normalize relative images', () async {
      final Map<String, Object?> routes = <String, Object?>{
        '/api/tvshows': <Map<String, Object?>>[
          <String, Object?>{'id': 5, 'title': 'كرتون'},
        ],
        '/api/episodes': <String, Object?>{
          'episodes': <Map<String, Object?>>[
            <String, Object?>{
              'id': 'e2',
              'order_id': 2,
              'title': 'الحلقة 2',
              'thumbnail': 'thumb2.jpg',
            },
          ],
        },
      };
      final CartoonSource source = CartoonSource(
        _dio(routes),
        catalogue: CartoonCatalogue.classic,
        bases: const <String>['https://fixture.test'],
      );
      final episodes = await source.getEpisodes(
        const AnimeRef(sourceId: 'cartoon-tg', key: 'ctg:5', path: 'ctg:5'),
      );
      expect(episodes, hasLength(1));
      expect(episodes.single.number, 2);
      expect(
        episodes.single.thumbnailUrl,
        'https://fixture.test/assets/img/thumbnails/thumb2.jpg',
      );
    });

    test(
      'space catalogue unwraps list envelopes, covers and movie flag',
      () async {
        final Map<String, Object?> routes = <String, Object?>{
          '/api/sp/tvshows': <String, Object?>{
            'data': <Map<String, Object?>>[
              <String, Object?>{
                'id': 8,
                'name': 'فيلم كرتون',
                'is_movie': 1,
                'cover_full_path': '/covers/a.jpg',
                'tags': 'أكشن, كوميديا',
                'rating': 8,
                'ep_count': 1,
              },
            ],
          },
          '/api/sp/recentEpisodes': <Map<String, Object?>>[
            <String, Object?>{
              'id': 88,
              'tv_series_id': 8,
              'name': 'فيلم كرتون',
              'number': 1,
            },
          ],
        };
        final CartoonSource source = CartoonSource(
          _dio(routes),
          catalogue: CartoonCatalogue.spaceToonGo,
          bases: const <String>['https://fixture.test'],
        );
        final latest = await source.getLatestEpisodes(0);
        expect(latest.items.single.isMovie, isTrue);
        expect(
          latest.items.single.genres,
          containsAll(<String>['أكشن', 'كوميديا']),
        );
        expect(latest.items.single.rating, 8);
        expect(latest.items.single.coverUrl, contains('https://fixture.test/'));

        final details = await source.getDetails(
          const AnimeRef(sourceId: 'cartoon-sp', key: 'csp:8', path: 'csp:8'),
        );
        expect(details.summary.type, AnimeType.movie);
        expect(details.summary.coverUrl, 'https://fixture.test/covers/a.jpg');
      },
    );

    test('a malformed record never hides the rest of the feed', () async {
      final Map<String, Object?> routes = <String, Object?>{
        '/api/sp/tvshows': <Map<String, Object?>>[
          <String, Object?>{'id': 8, 'name': 'كرتون'},
        ],
        '/api/sp/recentEpisodes': <Object?>[
          'garbage',
          <String, Object?>{
            'id': 88,
            'tv_series_id': 8,
            'name': 'كرتون',
            'number': 4,
          },
        ],
      };
      final CartoonSource source = CartoonSource(
        _dio(routes),
        catalogue: CartoonCatalogue.spaceToonGo,
        bases: const <String>['https://fixture.test'],
      );
      final latest = await source.getLatestEpisodes(0);
      expect(latest.items, hasLength(1));
      expect(latest.items.single.episodeNumber, 4);
    });
  });

  test('content kind mapping matches the required catalogue ids', () {
    expect(
      const ContentPreferences(kinds: <ContentKind>{ContentKind.anime})
          .sourceIds,
      <String>{'catalogue'},
    );
    expect(
      const ContentPreferences(kinds: <ContentKind>{ContentKind.dubbed})
          .sourceIds,
      <String>{'cartoon-sp'},
    );
    expect(
      const ContentPreferences(kinds: <ContentKind>{ContentKind.cartoons})
          .sourceIds,
      <String>{'cartoon-tg'},
    );
    expect(const ContentPreferences.all().sourceIds, <String>{
      'catalogue',
      'cartoon-sp',
      'cartoon-tg',
    });
  });
}
