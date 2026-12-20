import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/features/downloads/data/download_probe.dart';
import 'package:anilord/features/downloads/domain/download_format.dart';
import 'package:anilord/features/downloads/domain/download_preferences.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_options_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const AnimeSummary _anime = AnimeSummary(
  ref: AnimeRef(sourceId: 's1', key: 'a1', path: '/anime/a1'),
  title: 'قاتل الشياطين',
  coverUrl: '',
);

Episode _episode(int number) => Episode(
  ref: EpisodeRef(sourceId: 's1', animeKey: 'a1', key: 'e$number'),
  number: number,
);

DownloadEstimate _estimate({
  int height = 720,
  int? bytes = 245 * 1024 * 1024,
  Duration? duration = const Duration(minutes: 23, seconds: 40),
}) => DownloadEstimate(
  qualities: <ProbedQuality>[
    if (bytes != null)
      ProbedQuality(height: height, label: '${height}p', bytes: bytes)
    else
      ProbedQuality(height: height, label: '${height}p'),
    ProbedQuality(
      height: 480,
      label: '480p',
      bytes: bytes == null ? null : bytes ~/ 2,
    ),
  ],
  duration: duration,
);

Future<void> _pumpSheet(
  WidgetTester tester, {
  required List<Episode> episodes,
  required Map<String, DownloadEstimate> estimates,
  int freeBytes = 10 * 1024 * 1024 * 1024,
  DownloadStarter? onStart,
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
            loadEstimate: (Episode episode) async =>
                estimates[episode.ref.opaque] ?? DownloadEstimate.empty,
            loadFreeBytes: () async => freeBytes,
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
  await tester.pumpAndSettle();
}

void main() {
  test('the estimate picks the exact height, then the nearest', () {
    final DownloadEstimate estimate = _estimate();
    expect(estimate.pick(720)?.height, 720);
    expect(estimate.pick(1080)?.height, 720);
    expect(estimate.pick(360)?.height, 480);
    expect(estimate.pick(500)?.height, 480);
  });

  test('the total only counts the renditions it knows', () {
    const DownloadEstimate known = DownloadEstimate(
      qualities: <ProbedQuality>[
        ProbedQuality(height: 720, label: '720p', bytes: 100),
        ProbedQuality(height: 480, label: '480p'),
      ],
    );
    expect(known.totalBytes, 100);
    expect(DownloadEstimate.empty.totalBytes, isNull);
  });

  test('Arabic counts every plural form it needs', () {
    final AppLocalizations ar = lookupAppLocalizations(const Locale('ar'));
    expect(ar.downloadEpisodesCount(1), 'حلقة واحدة');
    expect(ar.downloadEpisodesCount(2), 'حلقتان');
    expect(ar.downloadEpisodesCount(3), '3 حلقات');
    expect(ar.downloadEpisodesCount(11), '11 حلقة');
    expect(ar.downloadEpisodesCount(100), '100 حلقة');
  });

  test('sizes and clocks read at a glance', () {
    final AppLocalizations l10n = lookupAppLocalizations(const Locale('ar'));
    const AppNumbers numbers = AppNumbers(languageCode: 'ar');
    expect(formatFileSize(l10n, numbers, 245 * 1024 * 1024), contains('245'));
    expect(
      formatFileSize(l10n, numbers, (1.2 * 1024 * 1024 * 1024).round()),
      contains('1.2'),
    );
    expect(formatFileSize(l10n, numbers, 0), isEmpty);
    expect(
      formatClock(const Duration(minutes: 23, seconds: 40), numbers),
      '23:40',
    );
    expect(formatClock(const Duration(hours: 1, minutes: 5), numbers), '1:05');
    expect(formatClock(null, numbers), isEmpty);
  });

  testWidgets('one episode shows its size and length, and can be downloaded', (
    WidgetTester tester,
  ) async {
    final Episode episode = _episode(7);
    await _pumpSheet(
      tester,
      episodes: <Episode>[episode],
      estimates: <String, DownloadEstimate>{episode.ref.opaque: _estimate()},
    );

    expect(find.textContaining('قاتل الشياطين 7'), findsWidgets);
    expect(find.textContaining('245'), findsWidgets);
    expect(find.textContaining('23:40'), findsWidgets);

    final FilledButton button = tester.widget<FilledButton>(
      find.byType(FilledButton),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets('an unknown size still allows the download', (
    WidgetTester tester,
  ) async {
    final Episode episode = _episode(7);
    await _pumpSheet(
      tester,
      episodes: <Episode>[episode],
      estimates: <String, DownloadEstimate>{
        episode.ref.opaque: _estimate(bytes: null),
      },
    );

    final FilledButton button = tester.widget<FilledButton>(
      find.byType(FilledButton),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets('not enough room disables the red button', (
    WidgetTester tester,
  ) async {
    final Episode episode = _episode(7);
    await _pumpSheet(
      tester,
      episodes: <Episode>[episode],
      estimates: <String, DownloadEstimate>{episode.ref.opaque: _estimate()},
      freeBytes: 10 * 1024 * 1024,
    );

    final FilledButton button = tester.widget<FilledButton>(
      find.byType(FilledButton),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('several episodes add up, each with its own name', (
    WidgetTester tester,
  ) async {
    final List<Episode> episodes = <Episode>[
      _episode(1),
      _episode(2),
      _episode(3),
    ];
    await _pumpSheet(
      tester,
      episodes: episodes,
      estimates: <String, DownloadEstimate>{
        for (final Episode episode in episodes) episode.ref.opaque: _estimate(),
      },
    );

    expect(find.text('قاتل الشياطين 1'), findsOneWidget);
    expect(find.text('قاتل الشياطين 3'), findsOneWidget);
    expect(find.textContaining('Download (3)'), findsOneWidget);
  });
}
