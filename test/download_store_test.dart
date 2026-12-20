import 'dart:io';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/features/downloads/data/download_store.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('downloads_store_test');
    Hive.init(dir.path);
  });

  tearDown(() async {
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

  test('a queued episode reaches every watcher at once', () async {
    final Box<dynamic> box = await Hive.openBox<dynamic>('downloads');
    final DownloadStore store = DownloadStore(box, dir);
    addTearDown(store.dispose);

    final List<List<DownloadItem>> seen = <List<DownloadItem>>[];
    final subscription = store.watch().listen(seen.add);
    addTearDown(subscription.cancel);
    await Future<void>.delayed(Duration.zero);

    expect(seen.single, isEmpty);

    await store.put(item(1));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(store.items.length, 1);
    expect(seen.last.single.episodeNumber, 1);
    expect(seen.last.single.status, DownloadStatus.queued);
  });

  test(
    'a second store reading the same box sees what the first wrote',
    () async {
      final Box<dynamic> box = await Hive.openBox<dynamic>('downloads');
      final DownloadStore writer = DownloadStore(box, dir);
      addTearDown(writer.dispose);
      final DownloadStore reader = DownloadStore(
        await Hive.openBox<dynamic>('downloads'),
        dir,
      );
      addTearDown(reader.dispose);

      final List<List<DownloadItem>> seen = <List<DownloadItem>>[];
      final subscription = reader.watch().listen(seen.add);
      addTearDown(subscription.cancel);
      await Future<void>.delayed(Duration.zero);

      await writer.put(item(2));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(reader.items.length, 1);
      expect(seen.last.single.episodeNumber, 2);
    },
  );
}
