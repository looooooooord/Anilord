import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/downloads/data/download_store.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';

void main() {
  late Directory dir;
  late Box<dynamic> box;
  late DownloadStore store;
  late SharedPreferences preferences;

  setUp(() async {
    // The page list follows the reader's content kinds, which live in the
    // preference store.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    preferences = await SharedPreferences.getInstance();
    dir = await Directory.systemTemp.createTemp('downloads_provider_test');
    Hive.init(dir.path);
    box = await Hive.openBox<dynamic>('downloads');
    store = DownloadStore(box, dir);
  });

  tearDown(() async {
    store.dispose();
    await Hive.close();
    try {
      await dir.delete(recursive: true);
    } on Object {
      // The temporary folder may already be gone.
    }
  });

  DownloadItem item(int number) => DownloadItem(
    id: 'ep_$number',
    anime: const AnimeSummary(
      ref: AnimeRef(sourceId: 's', key: 'a'),
      title: 'Title',
      coverUrl: '',
      bannerUrl: null,
    ),
    episodeRef: EpisodeRef(sourceId: 's', animeKey: 'a', key: 'e$number'),
    episodeNumber: number,
    episodeTitle: null,
    quality: '720p',
    status: DownloadStatus.queued,
    createdAt: DateTime.now(),
  );

  test('the page list follows the store, without asking the downloader', () async {
    final ProviderContainer container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        downloadStoreFutureProvider.overrideWith((Ref ref) async => store),
      ],
    );
    addTearDown(container.dispose);

    final List<List<DownloadItem>> seen = <List<DownloadItem>>[];
    final subscription = container.listen(
      downloadItemsProvider,
      (AsyncValue<List<DownloadItem>>? previous, AsyncValue<List<DownloadItem>> next) {
        final List<DownloadItem>? items = next.asData?.value;
        if (items != null) seen.add(items);
      },
      fireImmediately: true,
    );
    addTearDown(subscription.close);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(seen.last, isEmpty);

    await store.put(item(4));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(seen.last.length, 1);
    expect(seen.last.single.episodeNumber, 4);
    expect(container.read(downloadItemsProvider).asData?.value.length, 1);
  });

  test('a later change reaches a listener that stayed attached', () async {
    final ProviderContainer container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        downloadStoreFutureProvider.overrideWith((Ref ref) async => store),
      ],
    );
    addTearDown(container.dispose);

    final subscription = container.listen(
      downloadItemsProvider,
      (_, _) {},
      fireImmediately: true,
    );
    addTearDown(subscription.close);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    await store.put(item(5));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(container.read(downloadItemsProvider).asData?.value.length, 1);

    await store.put(item(6));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(container.read(downloadItemsProvider).asData?.value.length, 2);
  });
}
