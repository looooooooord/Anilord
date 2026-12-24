import 'dart:convert';
import 'dart:typed_data';

import 'package:anilord/core/sources/extractors/video_extractors.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/sources/cartoon_source.dart';
import 'package:anilord/core/sources/sources/catalogue_source.dart';
import 'package:anilord/core/sources/support/search_index.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handle);

  final ResponseBody? Function(RequestOptions options) handle;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => handle(options) ?? _json(<String, Object?>{}, status: 404);

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, {int status = 200}) => ResponseBody.fromString(
  body is String ? body : jsonEncode(body),
  status,
  headers: <String, List<String>>{
    Headers.contentTypeHeader: <String>[Headers.jsonContentType],
  },
);

Dio _dio(ResponseBody? Function(RequestOptions options) handle) {
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://fixture.test'));
  dio.httpClientAdapter = _Adapter(handle);
  return dio;
}

Map<String, Object?> _fsString(String value) => <String, Object?>{
  'stringValue': value,
};
Map<String, Object?> _fsInt(int value) => <String, Object?>{
  'integerValue': '$value',
};
Map<String, Object?> _fsBool(bool value) => <String, Object?>{
  'booleanValue': value,
};

Map<String, Object?> _seriesHit(String id, String name) => <String, Object?>{
  'objectID': id,
  'name': name,
  'doc_ref': '/anime_list/$id/',
  'poster': <String, Object?>{'large': 'https://img.test/$id.jpg'},
  'tags': <String>['أكشن'],
  'rating': <String, Object?>{'rate': 8.2},
  'details': <String, Object?>{
    'type': 'TV',
    'state': 'مكتمل',
    'eps_num': 2,
    'year': 2024,
    'studio': <String>['استوديو'],
  },
  'story': 'قصة $name',
  'related_anime_ids': <String>['s2'],
};

Dio _catalogueDio() => _dio((RequestOptions options) {
  final String path = options.uri.path;
  if (path.contains('/documents/Settings/constants')) {
    return _json(<String, Object?>{}, status: 404);
  }
  if (path.endsWith('/indexes/recent/query')) {
    return _json(<String, Object?>{
      'hits': <Map<String, Object?>>[
        <String, Object?>{
          'anime_id': 's1',
          'episode_id': 'ep1',
          'episode_name': 'الحلقة 1',
          'name': 'عنوان',
          'poster': <String, Object?>{'large': 'https://img.test/s1.jpg'},
          'tags': <String>['أكشن'],
          'type': 'TV',
          'rating': <String, Object?>{'rate': 8.2},
          'date': <String, Object?>{'_seconds': 1700000000},
        },
      ],
    });
  }
  if (path.contains('/indexes/series')) {
    final String params = options.data is Map
        ? (options.data as Map)['params']?.toString() ?? ''
        : '';
    if (params.contains('s2')) {
      return _json(<String, Object?>{
        'hits': <Map<String, Object?>>[_seriesHit('s2', 'تابع')],
      });
    }
    if (params.contains('s1')) {
      return _json(<String, Object?>{
        'hits': <Map<String, Object?>>[_seriesHit('s1', 'عنوان')],
      });
    }
    return _json(<String, Object?>{
      'hits': <Map<String, Object?>>[
        _seriesHit('s1', 'عنوان'),
        _seriesHit('s2', 'تابع'),
      ],
    });
  }
  if (path.contains('/documents/anime_list/s1/episodes_summery')) {
    return _json(<String, Object?>{}, status: 404);
  }
  if (path.endsWith('/documents/anime_list/s1/episodes')) {
    return _json(<String, Object?>{
      'documents': <Map<String, Object?>>[
        <String, Object?>{
          'fields': <String, Object?>{
            'doc_id': _fsString('ep1'),
            'title': _fsString('الحلقة 1'),
            'episode_number': _fsInt(1),
            'image_url': _fsString('https://img.test/e1.jpg'),
          },
        },
        <String, Object?>{
          'fields': <String, Object?>{
            'doc_id': _fsString('ep2'),
            'title': _fsString('الحلقة 2'),
            'episode_number': _fsInt(2),
          },
        },
      ],
    });
  }
  if (path.contains('/servers2/all_servers')) {
    return _json(<String, Object?>{}, status: 404);
  }
  if (path.endsWith('/documents/anime_list/s1/episodes/ep1/servers')) {
    return _json(<String, Object?>{
      'documents': <Map<String, Object?>>[
        <String, Object?>{
          'fields': <String, Object?>{
            'name': _fsString('direct'),
            'link': _fsString('https://media.test/v.mp4'),
            'quality': _fsString('720p'),
            'visible': _fsBool(true),
          },
        },
      ],
    });
  }
  return null;
});

Dio _cartoonDio() {
  final Map<String, Object?> routes = <String, Object?>{
    '/api/sp/tvshows': <String, Object?>{
      'data': <Map<String, Object?>>[
        <String, Object?>{
          'id': 8,
          'name': 'فيلم كرتون',
          'pref': 'قصة الفيلم',
          'english_title': 'Cartoon Movie',
          'is_movie': 1,
          'is_completed': 1,
          'cover_full_path': '/covers/a.jpg',
          'tags': 'أكشن, كوميديا',
          'rating': 8,
          'ep_count': 2,
          'release_year': '2024',
          'planet_name': 'أكشن',
        },
        <String, Object?>{'id': 9, 'name': 'فيلم كرتون', 'ep_count': 1},
      ],
    },
    '/api/sp/recentEpisodes': <Map<String, Object?>>[
      <String, Object?>{
        'id': 88,
        'tv_series_id': 8,
        'name': 'فيلم كرتون',
        'pref': 'الحلقة 2',
        'number': 2,
        'cover_full_path': '/uploads/thumb.jpg',
        'created_at': '2026-12-20T10:00:00Z',
      },
    ],
    '/api/sp/episodes': <String, Object?>{
      'episodes': <Map<String, Object?>>[
        <String, Object?>{
          'id': 'e1',
          'number': 1,
          'pref': 'الحلقة 1',
          'thumbnail': '/thumb1.jpg',
        },
        <String, Object?>{'id': 'e2', 'number': 2, 'pref': 'الحلقة 2'},
      ],
    },
    '/api/sp/episode/link': <String, Object?>{
      'link': 'https://media.test/v.mp4',
    },
  };
  return _dio((RequestOptions options) {
    final Object? body = routes[options.uri.path];
    return body == null ? null : _json(body);
  });
}

void main() {
  group('catalogue adapter from fixtures', () {
    CatalogueSource source() {
      final Dio dio = _catalogueDio();
      final FirestoreClient firestore = FirestoreClient(dio);
      return CatalogueSource(
        SearchIndexClient(dio, firestore),
        firestore,
        VideoExtraction(dio),
      );
    }

    test('latest, search and details', () async {
      final CatalogueSource catalogue = source();
      final latest = await catalogue.getLatestEpisodes(0);
      expect(latest.items.single.episodeNumber, 1);
      expect(latest.items.single.rating, 8);
      expect(latest.items.single.genres, contains('أكشن'));
      expect(latest.items.single.releasedAt!.year, 2023);

      final search = await catalogue.search('عنوان', const AnimeFilters(), 0);
      expect(search.items, hasLength(2));
      expect(search.items.first.title, 'عنوان');

      final details = await catalogue.getDetails(
        const AnimeRef(sourceId: 'catalogue', key: 's1', path: 'anime_list/s1'),
      );
      expect(details.summary.title, 'عنوان');
      expect(details.summary.year, 2024);
      expect(details.synopsis, contains('قصة'));
      expect(details.related, hasLength(1));
      expect(details.related.single.title, 'تابع');
    });

    test('episodes and streams', () async {
      final CatalogueSource catalogue = source();
      final episodes = await catalogue.getEpisodes(
        const AnimeRef(sourceId: 'catalogue', key: 's1', path: 'anime_list/s1'),
      );
      expect(episodes, hasLength(2));
      expect(episodes.first.number, 1);
      expect(episodes.first.thumbnailUrl, 'https://img.test/e1.jpg');

      final servers = await catalogue.getServers(episodes.first.ref);
      expect(servers, hasLength(1));
      expect(servers.first.best?.url, 'https://media.test/v.mp4');
      expect(servers.first.best?.quality, '720p');
    });
  });

  group('dubbed adapter from fixtures', () {
    CartoonSource source() => CartoonSource(
      _cartoonDio(),
      bases: const <String>['https://fixture.test'],
    );

    test('latest, search and details with related', () async {
      final CartoonSource cartoon = source();
      final latest = await cartoon.getLatestEpisodes(0);
      expect(latest.items.single.episodeNumber, 2);
      expect(latest.items.single.isMovie, isTrue);
      expect(
        latest.items.single.genres,
        containsAll(<String>['أكشن', 'كوميديا']),
      );
      expect(latest.items.single.rating, 8);
      expect(latest.items.single.releasedAt, isNotNull);
      expect(latest.items.single.coverUrl, contains('fixture.test'));

      final search = await cartoon.search('فيلم', const AnimeFilters(), 0);
      expect(search.items, hasLength(2));
      expect(search.items.first.type, AnimeType.movie);
      expect(search.items.first.year, 2024);
      expect(search.items.first.alternativeTitle, 'Cartoon Movie');

      final details = await cartoon.getDetails(
        const AnimeRef(sourceId: 'cartoon-sp', key: 'csp:8', path: 'csp:8'),
      );
      expect(details.synopsis, contains('قصة الفيلم'));
      expect(details.totalEpisodes, 2);
      expect(details.related, hasLength(1));
      expect(details.related.single.ref.key, 'csp:9');
    });

    test('episodes and streams', () async {
      final CartoonSource cartoon = source();
      final episodes = await cartoon.getEpisodes(
        const AnimeRef(sourceId: 'cartoon-sp', key: 'csp:8', path: 'csp:8'),
      );
      expect(episodes, hasLength(2));
      expect(episodes.first.number, 1);
      expect(episodes.first.thumbnailUrl, 'https://fixture.test/thumb1.jpg');

      final servers = await cartoon.getServers(episodes.first.ref);
      expect(servers, hasLength(1));
      expect(servers.first.best?.url, 'https://media.test/v.mp4');
      expect(servers.first.best?.headers['Referer'], 'https://fixture.test/');
    });
  });
}
