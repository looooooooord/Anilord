import 'package:animated_flip_counter/animated_flip_counter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_state_icon.dart';

const AnimeSummary _anime = AnimeSummary(
  ref: AnimeRef(sourceId: 's1', key: 'a1'),
  title: 'أنمي',
  coverUrl: '',
);

DownloadItem _item(DownloadStatus status, {double progress = 0.42}) =>
    DownloadItem(
      id: 'ep_1',
      anime: _anime,
      episodeRef: const EpisodeRef(sourceId: 's1', animeKey: 'a1', key: 'e1'),
      episodeNumber: 1,
      episodeTitle: null,
      quality: '720p',
      status: status,
      progress: progress,
    );

Future<void> _pump(WidgetTester tester, DownloadItem? item) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
      home: Scaffold(
        body: Center(
          child: DownloadStateIcon(
            item: item,
            idleTooltip: 'idle',
            busyTooltip: 'busy',
            completedTooltip: 'done',
            pausedTooltip: 'paused',
            waitingTooltip: 'wifi',
            failedTooltip: 'failed',
          ),
        ),
      ),
      ),
    ),
  );
  // The queued mark pulses forever, so the tree never settles.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('every state draws its own mark', (WidgetTester tester) async {
    await _pump(tester, null);
    expect(find.byIcon(PhosphorIconsRegular.downloadSimple), findsOneWidget);

    await _pump(tester, _item(DownloadStatus.queued));
    expect(find.byIcon(PhosphorIconsRegular.clock), findsOneWidget);

    await _pump(tester, _item(DownloadStatus.preparing));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await _pump(tester, _item(DownloadStatus.downloading, progress: 0.42));
    expect(find.byType(AnimatedFlipCounter), findsOneWidget);

    await _pump(tester, _item(DownloadStatus.paused));
    expect(find.byIcon(PhosphorIconsFill.pause), findsOneWidget);

    await _pump(tester, _item(DownloadStatus.waitingForWifi));
    expect(find.byIcon(PhosphorIconsRegular.wifiSlash), findsOneWidget);

    await _pump(tester, _item(DownloadStatus.completed));
    expect(find.byIcon(PhosphorIconsFill.checkCircle), findsOneWidget);

    await _pump(tester, _item(DownloadStatus.failed));
    expect(find.byIcon(PhosphorIconsRegular.arrowClockwise), findsOneWidget);

    await _pump(tester, _item(DownloadStatus.cancelled));
    expect(find.byIcon(PhosphorIconsRegular.warningOctagon), findsOneWidget);
  });

  testWidgets('a state change swaps the mark in place', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) {
              return TextButton(
                onPressed: () => setState(() {}),
                child: DownloadStateIcon(item: _item(DownloadStatus.downloading)),
              );
            },
          ),
        ),
      ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(AnimatedFlipCounter), findsOneWidget);
    expect(find.byType(AnimatedSwitcher), findsOneWidget);
  });

  testWidgets('a failed mark retries on tap', (WidgetTester tester) async {
    int retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DownloadStateIcon(
            item: _item(DownloadStatus.failed),
            onRetry: () => retries++,
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(PhosphorIconsRegular.arrowClockwise));
    expect(retries, 1);
  });
}
