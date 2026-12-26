import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/anime_source.dart';
import 'package:anilord/core/sources/failures/anime_failure.dart';
import 'package:anilord/core/sources/health/source_health.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/features/settings/presentation/widgets/source_health_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _HealthSource implements AnimeSource {
  _HealthSource(this.id, {this.empty = false, this.fail = false});

  @override
  final String id;
  final bool empty;
  final bool fail;

  AnimeRef get _ref => AnimeRef(sourceId: id, key: 'k1');

  void _guard() {
    if (fail) throw const NetworkFailure();
  }

  @override
  FilterCapabilities get filterCapabilities => const FilterCapabilities();

  @override
  bool isRealCover(String? url) => true;

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) async {
    _guard();
    return PagedResult<LatestEpisode>(
      items: empty
          ? const <LatestEpisode>[]
          : <LatestEpisode>[
              LatestEpisode(
                animeRef: _ref,
                animeTitle: 'T',
                episodeRef: EpisodeRef(sourceId: id, animeKey: 'k1', key: 'e1'),
                episodeNumber: 1,
                coverUrl: '',
              ),
            ],
      hasNextPage: false,
    );
  }

  @override
  Future<PagedResult<AnimeSummary>> getFeatured(int page) async =>
      const PagedResult<AnimeSummary>(
        items: <AnimeSummary>[],
        hasNextPage: false,
      );

  @override
  Future<PagedResult<AnimeSummary>> search(
    String query,
    AnimeFilters filters,
    int page,
  ) async {
    _guard();
    return PagedResult<AnimeSummary>(
      items: empty
          ? const <AnimeSummary>[]
          : <AnimeSummary>[AnimeSummary(ref: _ref, title: 'T', coverUrl: '')],
      hasNextPage: false,
    );
  }

  @override
  Future<AnimeDetails> getDetails(AnimeRef ref) async {
    _guard();
    return AnimeDetails(
      summary: AnimeSummary(ref: ref, title: 'T', coverUrl: ''),
    );
  }

  @override
  Future<List<Episode>> getEpisodes(AnimeRef ref) async {
    _guard();
    return empty
        ? const <Episode>[]
        : <Episode>[
            Episode(
              ref: EpisodeRef(sourceId: id, animeKey: 'k1', key: 'e1'),
              number: 1,
            ),
          ];
  }

  @override
  Future<List<VideoServer>> getServers(EpisodeRef ref) async {
    _guard();
    return empty
        ? const <VideoServer>[]
        : <VideoServer>[
            const VideoServer(
              streams: <VideoStream>[
                VideoStream(
                  url: 'https://media.test/v.mp4',
                  quality: '720p',
                  format: VideoFormat.mp4,
                ),
              ],
            ),
          ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'checker runs five typed steps per source with neutral labels',
    () async {
      final SourceHealthChecker checker = SourceHealthChecker(
        sources: <AnimeSource>[
          _HealthSource('catalogue'),
          _HealthSource('cartoon-sp', fail: true),
        ],
      );
      final SourceHealthReport report = await checker.run();
      expect(report.results, hasLength(2));
      expect(report.results[0].label, 'مصدر 1');
      expect(report.results[1].label, 'مصدر 2');
      expect(
        report.results[0].steps.map((SourceHealthStepResult s) => s.step),
        <String>['latest', 'search', 'details', 'episodes', 'streams'],
      );
      expect(report.results[0].ok, isTrue);
      expect(report.results[1].ok, isFalse);
      expect(report.results[1].steps[0].status, SourceHealthStatus.offline);
      expect(report.results[1].steps[1].status, SourceHealthStatus.offline);
      for (final SourceHealthStepResult step in report.results[1].steps.skip(
        2,
      )) {
        expect(step.status, SourceHealthStatus.empty);
      }
      final String text = report.toText();
      expect(text, contains('مصدر 1'));
      expect(text, contains('مصدر 2'));
      expect(text.contains('catalogue'), isFalse);
      expect(text.contains('cartoon-sp'), isFalse);
      expect(text.contains('fixture.test'), isFalse);
      expect(text.contains('https://'), isFalse);
    },
  );

  testWidgets('health screen runs with fakes and shows the report', (
    WidgetTester tester,
  ) async {
    final SourceHealthChecker checker = SourceHealthChecker(
      sources: <AnimeSource>[
        _HealthSource('catalogue', empty: true),
        _HealthSource('cartoon-sp'),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sourceHealthCheckerProvider.overrideWithValue(checker)],
        child: const MaterialApp(
          locale: Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: <LocalizationsDelegate<dynamic>>[
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: SourceHealthScreen(),
        ),
      ),
    );
    expect(find.text('فحص المصادر'), findsOneWidget);
    await tester.tap(find.text('تشغيل الفحص'));
    await tester.pumpAndSettle();
    expect(find.textContaining('مصدر 1'), findsWidgets);
    expect(find.textContaining('مصدر 2'), findsWidgets);
    expect(find.textContaining('source health'), findsOneWidget);
    final IconButton copy = tester.widget<IconButton>(
      find.ancestor(
        of: find.byTooltip('نسخ التقرير'),
        matching: find.byType(IconButton),
      ),
    );
    // The copy action is enabled once a report exists.
    expect(copy.onPressed, isNotNull);
  });
}
