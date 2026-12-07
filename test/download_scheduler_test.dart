import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/features/downloads/data/download_resume.dart';
import 'package:anilord/features/downloads/data/rate_limiter.dart';
import 'package:anilord/features/downloads/data/retry_policy.dart';
import 'package:anilord/features/downloads/domain/download_conditions.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/downloads/domain/download_queue.dart';

final AnimeSummary _anime = AnimeSummary(
  ref: const AnimeRef(sourceId: 's1', key: 'anime-1'),
  title: 'Work',
  coverUrl: '',
  bannerUrl: null,
);

DownloadItem _item({
  required int episode,
  DownloadStatus status = DownloadStatus.queued,
  int order = 0,
  DateTime? batch,
  int priority = 0,
}) {
  final DateTime at = batch ?? DateTime(2026, 1, 1);
  return DownloadItem(
    id: 'ep$episode',
    anime: _anime,
    episodeRef: EpisodeRef(
      sourceId: 's1',
      animeKey: 'anime-1',
      key: '$episode',
    ),
    episodeNumber: episode,
    episodeTitle: null,
    quality: '720p',
    status: status,
    orderIndex: order,
    priority: priority,
    enqueuedAt: at,
    batchStartedAt: at,
  );
}

void main() {
  group('queue order', () {
    test('a whole season runs 1, 2, 3 even when it was written in reverse', () {
      final List<DownloadItem> items = <DownloadItem>[
        _item(episode: 3, order: 2),
        _item(episode: 1, order: 0),
        _item(episode: 2, order: 1),
      ];

      expect(
        DownloadQueue.ordered(items).map((DownloadItem i) => i.episodeNumber),
        <int>[1, 2, 3],
      );

      final QueuePlan plan = DownloadQueue.plan(items: items, limit: 3);
      expect(plan.start, <String>['ep1', 'ep2', 'ep3']);
    });

    test('an item moved to the front keeps the rest of the order', () {
      final List<DownloadItem> items = <DownloadItem>[
        _item(episode: 1),
        _item(episode: 2),
        _item(episode: 3, priority: DownloadQueue.frontPriority(<DownloadItem>[
          _item(episode: 1),
          _item(episode: 2),
        ])),
      ];

      expect(
        DownloadQueue.ordered(items).map((DownloadItem i) => i.episodeNumber),
        <int>[3, 1, 2],
      );
    });

    test('a later batch waits behind the earlier one', () {
      final List<DownloadItem> items = <DownloadItem>[
        _item(episode: 9, batch: DateTime(2026, 1, 2)),
        _item(episode: 1, batch: DateTime(2026, 1, 1)),
      ];
      expect(DownloadQueue.plan(items: items, limit: 1).start, <String>['ep1']);
    });

    test('the waiting position counts the running items first', () {
      final List<DownloadItem> items = <DownloadItem>[
        _item(episode: 1, status: DownloadStatus.downloading),
        _item(episode: 2, order: 1),
        _item(episode: 3, order: 2),
      ];
      expect(DownloadQueue.positionOf(items[2], items), 3);
    });
  });

  group('live concurrency', () {
    test('lowering the limit stops the newest transfers, not the oldest', () {
      final List<DownloadItem> items = <DownloadItem>[
        _item(episode: 1, status: DownloadStatus.downloading),
        _item(episode: 2, status: DownloadStatus.downloading, order: 1),
        _item(episode: 3, status: DownloadStatus.downloading, order: 2),
      ];

      final QueuePlan plan = DownloadQueue.plan(items: items, limit: 1);

      expect(plan.stop, <String>['ep2', 'ep3']);
      expect(plan.start, isEmpty);
    });

    test('raising the limit starts the waiting items in order', () {
      final List<DownloadItem> items = <DownloadItem>[
        _item(episode: 1, status: DownloadStatus.downloading),
        _item(episode: 2, order: 1),
        _item(episode: 3, order: 2),
        _item(episode: 4, order: 3),
      ];

      final QueuePlan plan = DownloadQueue.plan(items: items, limit: 3);

      expect(plan.stop, isEmpty);
      expect(plan.start, <String>['ep2', 'ep3']);
    });

    test('the limit never leaves zero transfers running', () {
      expect(DownloadQueue.limitOf(0), 1);
      expect(DownloadQueue.limitOf(9), 3);
    });
  });

  group('conditions', () {
    test('each condition has its own waiting state', () {
      expect(
        const DownloadConditions(online: false).gate.waitingStatus,
        DownloadStatus.waitingForNetwork,
      );
      expect(
        const DownloadConditions(onWifi: false).gate.waitingStatus,
        DownloadStatus.waitingForWifi,
      );
      expect(
        const DownloadConditions(online: false, wifiOnly: false).gate,
        DownloadGate.offline,
      );
      expect(
        const DownloadConditions(chargingOnly: true).gate.waitingStatus,
        DownloadStatus.waitingForCharging,
      );
      expect(
        const DownloadConditions(batteryPercent: 9).gate.waitingStatus,
        DownloadStatus.waitingForBattery,
      );
      expect(
        const DownloadConditions(freeBytes: 10 * 1024 * 1024).gate.waitingStatus,
        DownloadStatus.waitingForStorage,
      );
    });

    test('the charger lifts the battery rule and Wi-Fi only ignores ethernet', () {
      expect(
        const DownloadConditions(
          batteryPercent: 5,
          charging: true,
        ).gate,
        DownloadGate.none,
      );
      expect(
        const DownloadConditions(
          onWifi: false,
          wifiOnly: false,
          online: true,
        ).gate,
        DownloadGate.none,
      );
    });

    test('turning Wi-Fi only off clears the block at once', () {
      const DownloadConditions mobile = DownloadConditions(onWifi: false);
      expect(mobile.gate, DownloadGate.wifiOnly);
      expect(mobile.copyWith(wifiOnly: false).gate, DownloadGate.none);
    });

    test('storage above the reserve runs, storage below it waits', () {
      expect(
        const DownloadConditions(
          freeBytes: downloadStorageReserveBytes + 1,
        ).hasStorage,
        isTrue,
      );
      expect(
        const DownloadConditions(
          freeBytes: downloadStorageReserveBytes,
        ).hasStorage,
        isFalse,
      );
    });
  });

  group('shared speed limit', () {
    test('every transfer draws from one bucket', () async {
      // 1 MB/s, a virtual clock that advances with each wait.
      Duration now = Duration.zero;
      final List<Duration> waits = <Duration>[];
      final SharedRateLimiter limiter = SharedRateLimiter(
        bytesPerSecond: 1024 * 1024,
        clock: () => now,
        sleep: (Duration wait) async {
          waits.add(wait);
          now += wait;
        },
      );

      // Two connections pushing 512 KB each: together they must stay under
      // the limit, so the second one has to wait.
      await limiter.account(512 * 1024);
      await limiter.account(512 * 1024);
      expect(waits, isEmpty);

      await limiter.account(512 * 1024);
      expect(waits, isNotEmpty);
      expect(waits.last.inMilliseconds, greaterThan(400));
    });

    test('no limit means no wait at all', () async {
      bool waited = false;
      final SharedRateLimiter limiter = SharedRateLimiter(
        bytesPerSecond: 0,
        clock: () => Duration.zero,
        sleep: (Duration _) async => waited = true,
      );
      await limiter.account(50 * 1024 * 1024);
      expect(waited, isFalse);
    });
  });

  group('retry policy', () {
    test('the wait grows, is capped and stops after the attempts', () {
      final RetryPolicy policy = RetryPolicy(random: () => 0.5);
      final List<int> delays = <int>[
        for (int index = 0; index < 8; index++)
          policy.registerFailure().inMilliseconds,
      ];
      expect(delays.first, 2000);
      expect(delays[1], 4000);
      expect(delays[2], 8000);
      expect(delays.every((int ms) => ms <= 2 * 60 * 1000), isTrue);
      expect(policy.exhausted, isTrue);
    });

    test('a reset gives the transfer its attempts back', () {
      final RetryPolicy policy = RetryPolicy(random: () => 0.5);
      for (int index = 0; index < 5; index++) {
        policy.registerFailure();
      }
      expect(policy.exhausted, isTrue);
      policy.reset();
      expect(policy.exhausted, isFalse);
    });
  });

  group('MP4 resume', () {
    test('the range plan covers the file exactly once', () {
      const int total = 10 * 1024 * 1024;
      final List<ByteRange> ranges = planChunks(total: total, workers: 4);
      expect(ranges.length, 4);
      expect(ranges.first.start, 0);
      expect(ranges.last.end, total - 1);
      for (int index = 1; index < ranges.length; index++) {
        expect(ranges[index].start, ranges[index - 1].end + 1);
      }
    });

    test('a changed validator rejects the old chunks', () {
      final Mp4Resume resume = Mp4Resume(
        length: 100,
        chunkCount: 2,
        etag: 'one',
        done: const <int>{0},
      );
      expect(
        resume.matches(length: 100, chunkCount: 2, etag: 'one'),
        isTrue,
      );
      expect(
        resume.matches(length: 100, chunkCount: 2, etag: 'two'),
        isFalse,
      );
      expect(
        resume.matches(length: 101, chunkCount: 2, etag: 'one'),
        isFalse,
      );
    });

    test('finished chunks survive a round trip through storage', () {
      final Mp4Resume resume = Mp4Resume(
        length: 4 * 1024 * 1024,
        chunkCount: 2,
        etag: 'v1',
        lastModified: 'today',
        done: const <int>{0},
      );
      final Mp4Resume? restored = Mp4Resume.fromJson(resume.toJson());
      expect(restored, isNotNull);
      expect(restored!.done, <int>{0});
      expect(restored.etag, 'v1');
      expect(restored.isComplete, isFalse);
      expect(restored.withChunk(1).isComplete, isTrue);
    });

    test('a ranged request carries If-Range when a validator exists', () {
      final Map<String, String> headers = rangedHeaders(
        range: const ByteRange(10, 20),
        etag: 'abc',
      );
      expect(headers['Range'], 'bytes=10-20');
      expect(headers['If-Range'], 'abc');
      expect(rangedHeaders(range: const ByteRange(0, 1))['If-Range'], isNull);
    });
  });

  group('HLS resume', () {
    test('only the segments that are missing are fetched again', () {
      HlsResume resume = const HlsResume(
        playlistId: 'p1',
        segmentCount: 5,
      );
      resume = resume.withSegment(0, 100).withSegment(1, 120).withSegment(4, 90);

      expect(resume.pending, <int>[2, 3]);
      expect(resume.bytes, 310);
    });

    test('a different playlist or a different count starts clean', () {
      const HlsResume resume = HlsResume(playlistId: 'p1', segmentCount: 5);
      expect(resume.matches(playlistId: 'p1', segmentCount: 5), isTrue);
      expect(resume.matches(playlistId: 'p2', segmentCount: 5), isFalse);
      expect(resume.matches(playlistId: 'p1', segmentCount: 6), isFalse);
    });

    test('the manifest survives a round trip with its sizes', () {
      final HlsResume resume = const HlsResume(
        playlistId: 'p1',
        segmentCount: 3,
      ).withSegment(1, 2048);
      final HlsResume? restored = HlsResume.fromJson(resume.toJson());
      expect(restored!.done, <int>{1});
      expect(restored.sizes[1], 2048);
      expect(restored.bytes, 2048);
    });
  });
}
