import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/features/downloads/data/download_options_hub.dart';
import 'package:anilord/features/downloads/data/download_probe.dart';
import 'package:anilord/features/downloads/domain/download_format.dart';
import 'package:anilord/features/downloads/domain/download_preferences.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_options_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const AnimeSummary _anime = AnimeSummary(
  ref: AnimeRef(sourceId: 's1', key: 'a1', path: '/anime/a1'),
  title: 'عنوان',
  coverUrl: '',
);

Episode _episode(int number) => Episode(
  ref: EpisodeRef(sourceId: 's1', animeKey: 'a1', key: 'e$number'),
  number: number,
);

DownloadEstimate _estimate(Map<int, (int, bool)> qualities, {Duration? duration}) =>
    DownloadEstimate(
      qualities: <ProbedQuality>[
        for (final MapEntry<int, (int, bool)> entry in qualities.entries)
          ProbedQuality(
            height: entry.key,
            label: '${entry.key}p',
            bytes: entry.value.$1,
            approximate: entry.value.$2,
          ),
      ],
      duration: duration,
    );

Future<void> _pump(
  WidgetTester tester, {
  required List<Episode> episodes,
  required DownloadEstimate Function(Episode) estimate,
  OptionsSubscriber? subscribeOptions,
  DownloadStarter? onStart,
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(1200, 2800);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [dataSaverActiveProvider.overrideWithValue(false)],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: DownloadOptionsSheet(
            anime: _anime,
            episodes: episodes,
            defaultQuality: DownloadQuality.p720,
            fallbackQuality: DownloadQuality.p480,
            loadEstimate: (Episode episode) async => estimate(episode),
            subscribeOptions: subscribeOptions,
            cancelOptions: (_) {},
            loadFreeBytes: () async => 10 * 1024 * 1024 * 1024,
            onStart:
                onStart ??
                (
                  Map<String, DownloadQuality> qualityByRef,
                  Map<String, String> namesByRef,
                ) async {},
          ),
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  testWidgets('changing the quality recomputes the displayed size',
      (WidgetTester tester) async {
    final Episode episode = _episode(1);
    final DownloadEstimate estimate = _estimate(<int, (int, bool)>{
      720: (245 * 1024 * 1024, false),
      480: (100 * 1024 * 1024, false),
    }, duration: const Duration(minutes: 24));
    await _pump(
      tester,
      episodes: <Episode>[episode],
      estimate: (Episode e) => estimate,
    );
    expect(find.textContaining('245'), findsWidgets);
    await tester.tap(find.text('480p'));
    await tester.pumpAndSettle();
    expect(find.textContaining('100'), findsWidgets);
    expect(find.textContaining('245'), findsNothing);
  });

  testWidgets('multi-episode marks a partial quality and counts the fallback',
      (WidgetTester tester) async {
    final List<Episode> episodes = <Episode>[_episode(1), _episode(2)];
    await _pump(
      tester,
      episodes: episodes,
      estimate: (Episode e) => e.number == 1
          ? _estimate(<int, (int, bool)>{
              720: (200 * 1024 * 1024, false),
              480: (100 * 1024 * 1024, true),
            }, duration: const Duration(minutes: 24))
          : _estimate(<int, (int, bool)>{
              720: (210 * 1024 * 1024, false),
            }, duration: const Duration(minutes: 24)),
    );
    // 720 is available everywhere at first: no fallback notice.
    expect(find.textContaining('Fallback quality'), findsNothing);
    await tester.tap(find.text('480p'));
    await tester.pumpAndSettle();
    expect(find.text('Not available for some episodes'), findsOneWidget);
    expect(find.textContaining('Fallback quality will be used for 1'),
        findsOneWidget);
    // One exact 100 MB and one derived ~210 MB size; total is approximate.
    expect(find.textContaining('≈'), findsWidgets);
    expect(find.textContaining('210'), findsWidgets);
  });

  testWidgets('changing the per-episode quality changes the started quality',
      (WidgetTester tester) async {
    final Episode episode = _episode(3);
    Map<String, DownloadQuality>? started;
    await _pump(
      tester,
      episodes: <Episode>[episode],
      estimate: (Episode e) => _estimate(<int, (int, bool)>{
        720: (200 * 1024 * 1024, false),
        480: (100 * 1024 * 1024, false),
      }, duration: const Duration(minutes: 24)),
      onStart: (Map<String, DownloadQuality> qualities, Map<String, String> names) async {
        started = qualities;
      },
    );
    await tester.tap(find.text('480p'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(started?[episode.ref.opaque], DownloadQuality.p480);
  });

  testWidgets('placeholders show while resolving, then values fill in',
      (WidgetTester tester) async {
    final Episode episode = _episode(4);
    late void Function(DownloadOptionsSnapshot) update;
    await _pump(
      tester,
      episodes: <Episode>[episode],
      estimate: (Episode e) => DownloadEstimate.empty,
      settle: false,
      subscribeOptions: (
        Episode e,
        void Function(DownloadOptionsSnapshot) onUpdate,
      ) {
        update = onUpdate;
        onUpdate(
          DownloadOptionsSnapshot(
            episodeKey: e.ref.opaque,
            requestId: 1,
            stage: DownloadOptionsStage.resolving,
            estimate: DownloadEstimate.empty,
          ),
        );
        return 1;
      },
    );
    expect(find.textContaining('Reading the qualities'), findsOneWidget);
    update(
      DownloadOptionsSnapshot(
        episodeKey: episode.ref.opaque,
        requestId: 1,
        stage: DownloadOptionsStage.partial,
        estimate: _estimate(<int, (int, bool)>{
          720: (250 * 1024 * 1024, false),
        }, duration: const Duration(minutes: 24)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Reading the qualities'), findsNothing);
    expect(find.text('720p'), findsWidgets);
    expect(find.textContaining('250'), findsWidgets);
    expect(find.textContaining('24:00'), findsWidgets);
  });

  testWidgets('empty resolution shows the error with a retry',
      (WidgetTester tester) async {
    final Episode episode = _episode(5);
    int requests = 0;
    await _pump(
      tester,
      episodes: <Episode>[episode],
      estimate: (Episode e) => DownloadEstimate.empty,
      subscribeOptions: (
        Episode e,
        void Function(DownloadOptionsSnapshot) onUpdate,
      ) {
        requests++;
        onUpdate(
          DownloadOptionsSnapshot(
            episodeKey: e.ref.opaque,
            requestId: requests,
            stage: DownloadOptionsStage.failed,
            estimate: DownloadEstimate.empty,
            error: DownloadOptionsError.noLinks,
          ),
        );
        return requests;
      },
    );
    expect(find.textContaining('Could not read the download options'),
        findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(requests, 2);
  });

  test('formatters keep Arabic digits and the approximate mark', () {
    final AppLocalizations ar = lookupAppLocalizations(const Locale('ar'));
    const AppNumbers numbers = AppNumbers(languageCode: 'ar');
    final String size = formatFileSize(ar, numbers, 245 * 1024 * 1024);
    expect(size, contains('245'));
    expect(size, contains('م.ب'));
    expect(formatClock(const Duration(minutes: 23, seconds: 40), numbers),
        '23:40');
  });
}
