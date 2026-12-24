import 'dart:convert';
import 'dart:io';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/settings/removed_source_migration.dart';
import 'package:anilord/core/sources/config/source_config.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/sources/support/content_cache.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/notifications/domain/alert_rules.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('content-type mapping after the removal', () {
    test('three visible options map to the two remaining catalogues', () {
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
      expect(const ContentPreferences.all().sourceIds, <String>{
        'catalogue',
        'cartoon-sp',
      });
      expect(ContentKind.values, hasLength(2));
    });

    test('either selected kind enables only its own source', () {
      final SourceConfig anime = applyContentPreferences(
        SourceConfig.bundled,
        const ContentPreferences(kinds: <ContentKind>{ContentKind.anime}),
      );
      final AnimeRepositoryMeaning animeRepo = _build(anime);
      expect(animeRepo.ids, <String>['catalogue']);

      final SourceConfig dubbed = applyContentPreferences(
        SourceConfig.bundled,
        const ContentPreferences(kinds: <ContentKind>{ContentKind.dubbed}),
      );
      final AnimeRepositoryMeaning dubbedRepo = _build(dubbed);
      expect(dubbedRepo.ids, <String>['cartoon-sp']);
    });

    test(
      'local legacy value and synced legacy value both map to all',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          StorageKeys.contentKinds: jsonEncode(<String>['cartoons']),
        });
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        final ProviderContainer container = ProviderContainer(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        );
        addTearDown(container.dispose);
        expect(
          container.read(contentPreferencesProvider).kinds,
          ContentKind.values.toSet(),
        );

        // A sync from an older device writes the removed value again.
        await prefs.setString(
          StorageKeys.contentKinds,
          jsonEncode(<String>['anime', 'cartoons']),
        );
        container.invalidate(contentPreferencesProvider);
        expect(
          container.read(contentPreferencesProvider).kinds,
          ContentKind.values.toSet(),
        );

        await prefs.setString(
          StorageKeys.contentKinds,
          jsonEncode(<String>['future-kind']),
        );
        container.invalidate(contentPreferencesProvider);
        expect(
          container.read(contentPreferencesProvider).kinds,
          ContentKind.values.toSet(),
        );
      },
    );
  });

  group('removed source is gone from the source list', () {
    test('bundled config and a legacy remote config never build it', () {
      expect(SourceConfig.bundled.sources.keys.toSet(), <String>{
        'catalogue',
        'cartoon-sp',
      });
      final SourceConfig legacy = SourceConfig.tryParse(
        jsonEncode(<String, Object?>{
          'version': 1,
          'sources': <String, Object?>{
            'catalogue': <String, Object?>{},
            'cartoon-sp': <String, Object?>{},
            kRemovedSourceId: <String, Object?>{},
          },
        }),
      )!;
      expect(_build(legacy).ids, <String>['catalogue', 'cartoon-sp']);
      // Even a remote kill switch cannot re-enable the removed source.
      final SourceConfig onlyRemoved = SourceConfig.tryParse(
        jsonEncode(<String, Object?>{
          'version': 1,
          'sources': <String, Object?>{kRemovedSourceId: <String, Object?>{}},
        }),
      )!;
      expect(_build(onlyRemoved).ids, isNot(contains(kRemovedSourceId)));
    });

    test('removed source ids are not available', () {
      expect(isAvailableSourceId('catalogue'), isTrue);
      expect(isAvailableSourceId('cartoon-sp'), isTrue);
      expect(isAvailableSourceId(kRemovedSourceId), isFalse);
      expect(isAvailableSourceId('unknown'), isFalse);
      expect(isAvailableSourceId(null), isFalse);
    });
  });

  group('one-time cleanup of the removed source data', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('anilord_cleanup_');
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    tearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });

    test('purges only removed cache, file, baselines and queue', () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final Directory cacheDir = Directory('${temp.path}/cache');
      await cacheDir.create();
      final ContentCache cache = ContentCache(directory: cacheDir);

      Map<String, Object?> identity(Object value) =>
          value as Map<String, Object?>;
      await cache.write(
        'source:$kRemovedSourceId',
        'details|old|',
        <String, Object?>{'v': 1},
        identity,
      );
      await cache.write(
        'feed',
        'latest|catalogue,cartoon-sp,$kRemovedSourceId|adultHidden',
        <String, Object?>{'v': 2},
        identity,
      );
      await cache.write('source:catalogue', 'details|live|', <String, Object?>{
        'v': 3,
      }, identity);

      final File oldCatalogue = File(
        '${temp.path}/catalogue_${kRemovedSourceId.split('-').last}.json',
      );
      await oldCatalogue.writeAsString('{}');

      const EpisodeRef oldEp = EpisodeRef(
        sourceId: kRemovedSourceId,
        animeKey: 'a',
        key: 'e',
      );
      const EpisodeRef liveEp = EpisodeRef(
        sourceId: 'catalogue',
        animeKey: 'b',
        key: 'e',
      );
      const AnimeRef oldAnime = AnimeRef(sourceId: kRemovedSourceId, key: 'a');
      const AnimeRef liveAnime = AnimeRef(sourceId: 'catalogue', key: 'b');
      await prefs.setStringList(StorageKeys.notificationSeenEpisodes, <String>[
        oldEp.opaque,
        liveEp.opaque,
      ]);
      await prefs.setStringList(StorageKeys.libraryAlertIndex, <String>[
        oldAnime.opaque,
        liveAnime.opaque,
      ]);
      await prefs.setString(
        StorageKeys.notificationQueue,
        jsonEncode(<Map<String, Object?>>[
          <String, Object?>{
            'alert': EpisodeAlert(
              workId: oldAnime.opaque,
              episodeId: oldEp.opaque,
              title: 'old',
              episodeNumber: 1,
            ).toJson(),
          },
          <String, Object?>{
            'alert': EpisodeAlert(
              workId: liveAnime.opaque,
              episodeId: liveEp.opaque,
              title: 'live',
              episodeNumber: 1,
            ).toJson(),
          },
        ]),
      );
      // User data must survive untouched.
      await prefs.setStringList('libraryBox', <String>['kept']);
      await prefs.setString('watchProgressBox', 'kept');

      await runRemovedSourceCleanup(
        preferences: prefs,
        purgeCache: (String sourceId) => cache
            .clear(namespace: 'source:$sourceId')
            .then((_) => cache.purgeContaining(sourceId)),
        supportDirectory: temp,
      );

      expect(
        await cache.read<Map<String, Object?>>(
          'source:$kRemovedSourceId',
          'details|old|',
          (Map<String, Object?> json) => json,
        ),
        isNull,
      );
      expect(
        await cache.read<Map<String, Object?>>(
          'feed',
          'latest|catalogue,cartoon-sp,$kRemovedSourceId|adultHidden',
          (Map<String, Object?> json) => json,
        ),
        isNull,
      );
      expect(
        (await cache.read<Map<String, Object?>>(
          'source:catalogue',
          'details|live|',
          (Map<String, Object?> json) => json,
        ))?.value,
        <String, Object?>{'v': 3},
      );
      expect(await oldCatalogue.exists(), isFalse);
      expect(
        prefs.getStringList(StorageKeys.notificationSeenEpisodes),
        <String>[liveEp.opaque],
      );
      expect(prefs.getStringList(StorageKeys.libraryAlertIndex), <String>[
        liveAnime.opaque,
      ]);
      final List<Object?> queue = jsonDecode(
        prefs.getString(StorageKeys.notificationQueue)!,
      ) as List<Object?>;
      expect(queue, hasLength(1));
      expect(prefs.getBool(StorageKeys.removedSourceCleanup), isTrue);
      expect(prefs.getStringList('libraryBox'), <String>['kept']);
      expect(prefs.getString('watchProgressBox'), 'kept');

      // A second launch does nothing and keeps the flag.
      await runRemovedSourceCleanup(
        preferences: prefs,
        purgeCache: (_) async => fail('cleanup must run once'),
        supportDirectory: temp,
      );
    });
  });
}

class AnimeRepositoryMeaning {
  const AnimeRepositoryMeaning(this.ids);

  final List<String> ids;
}

AnimeRepositoryMeaning _build(SourceConfig config) => AnimeRepositoryMeaning(
  buildAnimeRepository(config: config).sources
      .map((dynamic source) => source.id as String)
      .toList(growable: false),
);
