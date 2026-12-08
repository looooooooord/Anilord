import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:animated_flip_counter/animated_flip_counter.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/utils/relative_time.dart';
import 'package:anilord/core/widgets/new_badge.dart';
import 'package:anilord/core/widgets/pulse_dot.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_state_icon.dart';
import 'package:anilord/features/latest/domain/episode_groups.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';

LatestEpisode _episode(String name, DateTime? releasedAt) => LatestEpisode(
  animeRef: AnimeRef(sourceId: 's', key: 'a-$name'),
  animeTitle: 'أنمي $name',
  episodeRef: EpisodeRef(
    sourceId: 's',
    animeKey: 'a-$name',
    key: 'e-$name',
  ),
  episodeNumber: 1,
  coverUrl: '',
  releasedAt: releasedAt,
);

void main() {
  test('release days group incrementally and keep their keys', () {
    final DateTime now = DateTime(2026, 12, 6, 20);
    final List<LatestEpisode> first = <LatestEpisode>[
      _episode('a', now.subtract(const Duration(hours: 2))),
      _episode('b', DateTime(2026, 12, 5, 10)),
      _episode('c', DateTime(2026, 12, 2, 10)),
      _episode('d', DateTime(2026, 11, 20, 10)),
    ];
    final List<EpisodeDayGroup> groups = groupEpisodesByDay(first, now: now);
    expect(groups.length, 4);
    expect(
      groups.map((EpisodeDayGroup g) => g.bucket),
      <ReleaseDayBucket>[
        ReleaseDayBucket.today,
        ReleaseDayBucket.yesterday,
        ReleaseDayBucket.thisWeek,
        ReleaseDayBucket.earlier,
      ],
    );
    final List<DateTime> keys = groups.map((EpisodeDayGroup g) => g.day).toList();

    // A page arrives: the existing groups keep their order and identity, and
    // the new episode lands inside today's group.
    final List<EpisodeDayGroup> appended = groupEpisodesByDay(<LatestEpisode>[
      ...first,
      _episode('e', now.subtract(const Duration(minutes: 5))),
    ], now: now);
    expect(appended.map((EpisodeDayGroup g) => g.day), keys);
    expect(appended.first.items.last.animeTitle, 'أنمي e');
    expect(appended.first.items.first.animeTitle, 'أنمي a');
  });

  test('an episode without a release moment gets no invented date', () {
    final DateTime now = DateTime(2026, 12, 6, 12);
    final List<EpisodeDayGroup> groups = groupEpisodesByDay(
      <LatestEpisode>[_episode('a', null), _episode('b', DateTime(2026, 12, 5))],
      now: now,
    );
    // The dated episode keeps its own day first; the undated one is collected
    // under a quiet trailing heading instead of being labelled «today».
    expect(groups.first.bucket, ReleaseDayBucket.yesterday);
    expect(groups.last.bucket, ReleaseDayBucket.undated);
    expect(groups.last.items.single.animeTitle, 'أنمي a');
    expect(groups.last.items.single.releasedAt, isNull);
  });

  test('the release order puts dated episodes first, newest first', () {
    final List<LatestEpisode> ordered = orderLatestEpisodes(<LatestEpisode>[
      _episode('old', DateTime(2026, 1, 1)),
      _episode('none', null),
      _episode('new', DateTime(2026, 12, 6)),
      _episode('mid', DateTime(2026, 6, 1)),
    ]);
    expect(
      ordered.map((LatestEpisode e) => e.animeTitle),
      <String>['أنمي new', 'أنمي mid', 'أنمي old', 'أنمي none'],
    );
  });

  testWidgets('the new badge covers the last 24 hours and the unwatched', (
    WidgetTester tester,
  ) async {
    final DateTime now = DateTime.now();
    final EpisodeRef ref = EpisodeRef(
      sourceId: 's',
      animeKey: 'a',
      key: 'e',
    );

    Future<void> pump(Widget child) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            minuteTickProvider.overrideWith(
              (Ref ref) => Stream<DateTime>.value(now),
            ),
            watchProgressProvider.overrideWith(
              (Ref ref) => Stream<List<WatchProgress>>.value(
                const <WatchProgress>[],
              ),
            ),
          ],
          child: MaterialApp(
            locale: const Locale('ar'),
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: child),
          ),
        ),
      );
      await tester.pump();
    }

    await pump(
      NewBadge(
        releasedAt: now.subtract(const Duration(hours: 2)),
        episodeKey: ref.opaque,
      ),
    );
    expect(find.text('جديد'), findsOneWidget);

    await pump(
      NewBadge(
        releasedAt: now.subtract(const Duration(hours: 30)),
        episodeKey: ref.opaque,
      ),
    );
    expect(find.text('جديد'), findsNothing);
  });

  testWidgets('a shared ticker drives every visible pulse dot', (
    WidgetTester tester,
  ) async {
    PulseTicker.reset();
    addTearDown(PulseTicker.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Row(
            children: <Widget>[
              PulseDot(color: Colors.green),
              PulseDot(color: Colors.green),
            ],
          ),
        ),
      ),
    );
    expect(PulseTicker.isRunning, isTrue);
    // The first tick only marks the start; the next one advances the phase.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 800));
    expect(PulseTicker.value.value, greaterThan(0));

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    expect(PulseTicker.isRunning, isFalse);
  });

  testWidgets('the download slot is 44 and the percent stays inside it', (
    WidgetTester tester,
  ) async {
    final DownloadItem item = DownloadItem(
      id: 'x',
      anime: const AnimeSummary(
        ref: AnimeRef(sourceId: 's', key: 'a'),
        title: 'أنمي',
        coverUrl: '',
      ),
      episodeRef: EpisodeRef(
        sourceId: 's',
        animeKey: 'a',
        key: 'e',
      ),
      episodeNumber: 1,
      episodeTitle: '1',
      quality: '720p',
      status: DownloadStatus.downloading,
      progress: 0.42,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appNumbersProvider.overrideWithValue(
            const AppNumbers(languageCode: 'ar'),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(body: DownloadStateIcon(item: item)),
        ),
      ),
    );
    expect(
      tester.getSize(find.byType(DownloadStateIcon)),
      const Size(44, 44),
    );
    expect(find.byType(AnimatedFlipCounter), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DownloadStateIcon(
            item: DownloadItem(
              id: 'y',
              anime: item.anime,
              episodeRef: item.episodeRef,
              episodeNumber: 1,
              episodeTitle: '1',
              quality: '720p',
              status: DownloadStatus.completed,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.getSize(find.byType(DownloadStateIcon)),
      const Size(44, 44),
    );
    expect(find.text('42'), findsNothing);
  });
}
