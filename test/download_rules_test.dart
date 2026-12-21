import 'dart:math';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/downloads/domain/download_rules.dart';
import 'package:flutter_test/flutter_test.dart';

DownloadItem item(
  int number, {
  DownloadStatus status = DownloadStatus.queued,
  DateTime? createdAt,
}) => DownloadItem(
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
  status: status,
  createdAt: createdAt ?? DateTime(2026, 1, 1, 0, number),
);

void main() {
  group('state machine', () {
    test('the happy path is legal at every step', () {
      expect(
        canTransition(DownloadStatus.queued, DownloadStatus.preparing),
        isTrue,
      );
      expect(
        canTransition(DownloadStatus.preparing, DownloadStatus.downloading),
        isTrue,
      );
      expect(
        canTransition(DownloadStatus.downloading, DownloadStatus.completed),
        isTrue,
      );
    });

    test('pause, resume, network pause and cancel are legal', () {
      expect(
        canTransition(DownloadStatus.downloading, DownloadStatus.paused),
        isTrue,
      );
      expect(
        canTransition(DownloadStatus.paused, DownloadStatus.queued),
        isTrue,
      );
      expect(
        canTransition(
          DownloadStatus.downloading,
          DownloadStatus.waitingForWifi,
        ),
        isTrue,
      );
      expect(
        canTransition(DownloadStatus.waitingForWifi, DownloadStatus.queued),
        isTrue,
      );
      expect(
        canTransition(DownloadStatus.paused, DownloadStatus.cancelled),
        isTrue,
      );
    });

    test('illegal jumps are refused', () {
      expect(
        canTransition(DownloadStatus.completed, DownloadStatus.preparing),
        isFalse,
      );
      expect(
        canTransition(DownloadStatus.cancelled, DownloadStatus.completed),
        isFalse,
      );
      expect(
        canTransition(DownloadStatus.paused, DownloadStatus.completed),
        isFalse,
      );
      expect(
        canTransition(DownloadStatus.failed, DownloadStatus.downloading),
        isFalse,
      );
      expect(nextStatus(DownloadStatus.completed, DownloadStatus.preparing), isNull);
    });

    test('a failed task retries through queued, never straight to running', () {
      expect(canTransition(DownloadStatus.failed, DownloadStatus.queued), isTrue);
      expect(
        canTransition(DownloadStatus.failed, DownloadStatus.downloading),
        isFalse,
      );
      expect(canTransition(DownloadStatus.queued, DownloadStatus.failed), isTrue);
    });

    test('staying in the same state is always legal', () {
      for (final DownloadStatus status in DownloadStatus.values) {
        expect(canTransition(status, status), isTrue);
      }
    });

    test('every state has a row in the table', () {
      for (final DownloadStatus status in DownloadStatus.values) {
        expect(kDownloadTransitions.containsKey(status), isTrue);
      }
    });
  });

  group('queue order and concurrency', () {
    test('the oldest request starts first', () {
      final List<DownloadItem> items = <DownloadItem>[
        item(3),
        item(1),
        item(2),
      ];
      final List<String> ids = nextStartableIds(items, limit: 1);
      expect(ids, <String>['ep_1']);
    });

    test('the limit is never exceeded', () {
      final List<DownloadItem> items = <DownloadItem>[
        item(1),
        item(2, status: DownloadStatus.downloading),
        item(3),
        item(4),
      ];
      expect(nextStartableIds(items, limit: 2), <String>['ep_1']);
      expect(nextStartableIds(items, limit: 1), isEmpty);
      expect(
        nextStartableIds(items, limit: 3),
        <String>['ep_1', 'ep_3'],
      );
    });

    test('a Wi-Fi-only setting holds every task back off Wi-Fi', () {
      expect(
        nextStartableIds(<DownloadItem>[item(1)], limit: 2, wifiOnly: true, onWifi: false),
        isEmpty,
      );
      expect(
        nextStartableIds(<DownloadItem>[item(1)], limit: 2, wifiOnly: true),
        <String>['ep_1'],
      );
      expect(isBlockedByNetwork(wifiOnly: true, onWifi: false), isTrue);
      expect(isBlockedByNetwork(wifiOnly: false, onWifi: false), isFalse);
    });

    test('finished tasks are not startable', () {
      final List<DownloadItem> items = <DownloadItem>[
        item(1, status: DownloadStatus.completed),
        item(2, status: DownloadStatus.failed),
        item(3, status: DownloadStatus.paused),
      ];
      expect(nextStartableIds(items, limit: 3), isEmpty);
    });
  });

  group('retry backoff', () {
    test('grows with each attempt and stays under the cap', () {
      final Random random = Random(7);
      Duration previous = Duration.zero;
      for (int attempt = 1; attempt <= 6; attempt++) {
        final Duration delay = retryDelay(attempt, random: random);
        expect(delay.inMilliseconds, greaterThan(0));
        expect(delay, lessThanOrEqualTo(const Duration(minutes: 2)));
        if (attempt > 1) {
          expect(
            delay.inMilliseconds,
            greaterThanOrEqualTo(previous.inMilliseconds),
          );
        }
        previous = delay;
      }
    });

    test('jitter keeps the delay near the base value', () {
      final Random random = Random(3);
      for (int index = 0; index < 20; index++) {
        final Duration delay = retryDelay(1, random: random);
        expect(delay.inMilliseconds, greaterThanOrEqualTo(1600));
        expect(delay.inMilliseconds, lessThanOrEqualTo(2400));
      }
    });

    test('a zero or negative attempt still waits', () {
      expect(retryDelay(0).inMilliseconds, greaterThan(0));
      expect(retryDelay(-4).inMilliseconds, greaterThan(0));
    });
  });

  group('progress throttling', () {
    test('the first tick passes, then the interval applies', () {
      final DateTime start = DateTime(2026, 1, 1, 12);
      expect(shouldEmitProgress(start, null), isTrue);
      expect(
        shouldEmitProgress(
          start.add(const Duration(milliseconds: 100)),
          start,
        ),
        isFalse,
      );
      expect(
        shouldEmitProgress(
          start.add(const Duration(milliseconds: 500)),
          start,
        ),
        isTrue,
      );
    });
  });

  group('file names', () {
    test('a series episode is «anime name episode number»', () {
      expect(
        buildDownloadFileName(
          title: 'هجوم العمالقة',
          episodeNumber: 12,
          isMovie: false,
        ),
        'هجوم العمالقة 12.mp4',
      );
    });

    test('a movie carries the popcorn mark', () {
      expect(
        buildDownloadFileName(
          title: 'اسم الفيلم',
          episodeNumber: 0,
          isMovie: true,
          extension: 'ts',
        ),
        'اسم الفيلم 🍿.ts',
      );
    });

    test('illegal characters are replaced and trailing dots stripped', () {
      final String name = buildDownloadFileName(
        title: 'a/b\\c:d*e?f"g<h>i|j...',
        episodeNumber: 3,
        isMovie: false,
      );
      expect(name.contains('/'), isFalse);
      expect(name.contains('\\'), isFalse);
      expect(name.contains(':'), isFalse);
      expect(name.contains('*'), isFalse);
      expect(name.endsWith('...mp4'), isFalse);
    });

    test('a taken name gains a counted suffix', () {
      final String first = buildDownloadFileName(
        title: 'Anime',
        episodeNumber: 1,
        isMovie: false,
      );
      final String second = buildDownloadFileName(
        title: 'Anime',
        episodeNumber: 1,
        isMovie: false,
        existingNames: <String>[first],
      );
      expect(first, 'Anime 1.mp4');
      expect(second, 'Anime 1 (2).mp4');
    });

    test('an edited name is kept, and never empty', () {
      expect(
        buildDownloadFileName(
          title: 'Anime',
          episodeNumber: 4,
          isMovie: false,
          customName: '  My copy  ',
        ),
        'My copy.mp4',
      );
      expect(
        buildDownloadFileName(
          title: 'Anime',
          episodeNumber: 4,
          isMovie: false,
          customName: '   ',
        ),
        'Anime 4.mp4',
      );
    });

    test('a very long name is shortened', () {
      final String name = buildDownloadFileName(
        title: 'x' * 400,
        episodeNumber: 1,
        isMovie: false,
      );
      expect(name.length, lessThanOrEqualTo(114));
    });

    test('the extension follows the source', () {
      expect(downloadExtensionFor(hls: false, hasInit: false), 'mp4');
      expect(downloadExtensionFor(hls: true, hasInit: true), 'mp4');
      expect(downloadExtensionFor(hls: true, hasInit: false), 'ts');
    });
  });

  group('HLS segment resume', () {
    test('segment names are stable and ordered', () {
      expect(hlsSegmentName(0), 'seg_00000.ts');
      expect(hlsSegmentName(42), 'seg_00042.ts');
    });

    test('only complete segments count as done', () {
      final Set<int> done = completedHlsSegments(
        <String>['seg_00000.ts', 'seg_00002.ts', 'seg_00005.ts'],
        6,
        sizes: <String, int>{'seg_00000.ts': 1000, 'seg_00002.ts': 0},
      );
      // A file present on disk with no recorded size counts as complete.
      expect(done, <int>{0, 5});
    });

    test('a segment list signature changes with the rendition', () {
      final String a = hlsPlaylistSignature(<Uri>[
        Uri.parse('https://a/1.ts'),
        Uri.parse('https://a/2.ts'),
      ], null);
      final String b = hlsPlaylistSignature(<Uri>[
        Uri.parse('https://b/1.ts'),
        Uri.parse('https://b/2.ts'),
      ], null);
      expect(a, isNot(b));
      expect(
        a,
        hlsPlaylistSignature(<Uri>[
          Uri.parse('https://a/1.ts'),
          Uri.parse('https://a/2.ts'),
        ], null),
      );
    });
  });

  group('failure reasons', () {
    test('every reason has a precise text in both languages', () {
      for (final DownloadFailureReason reason
          in DownloadFailureReason.values) {
        final String arabic = reason.message(arabic: true);
        final String english = reason.message(arabic: false);
        expect(arabic.trim(), isNotEmpty);
        expect(english.trim(), isNotEmpty);
        expect(arabic, isNot(english));
      }
    });

    test('a reason survives a round trip through storage', () {
      expect(
        DownloadFailureReason.fromName(DownloadFailureReason.noSpace.name),
        DownloadFailureReason.noSpace,
      );
      expect(DownloadFailureReason.fromName(''), isNull);
      expect(DownloadFailureReason.fromName(null), isNull);
      expect(DownloadFailureReason.fromName('nonsense'), isNull);
    });

    test('an item keeps its reason and loses it on reset', () {
      final DownloadItem failed = item(
        1,
        status: DownloadStatus.failed,
      ).copyWith(
        failure: 'x',
        failureReason: DownloadFailureReason.linkExpired,
      );
      expect(failed.failureReason, DownloadFailureReason.linkExpired);
      final DownloadItem cleared = failed.copyWith(clearFailure: true);
      expect(cleared.failureReason, isNull);
      expect(cleared.failure, isNull);
      final DownloadItem restored = DownloadItem.fromJson(failed.toJson());
      expect(restored.failureReason, DownloadFailureReason.linkExpired);
    });
  });

  group('episode label', () {
    test('a film uses the popcorn mark', () {
      expect(
        downloadEpisodeBadge(
          type: AnimeType.movie,
          episodeNumber: 3,
          episodeLabel: (int value) => 'ep $value',
        ),
        '🍿',
      );
    });
  });
}
