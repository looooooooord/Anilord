import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/anime_source.dart';
import 'package:anilord/core/sources/failures/anime_failure.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/system/connectivity_provider.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/inline_loading.dart';
import 'package:anilord/features/latest/presentation/latest_screen.dart';

/// One catalogue that answers far too late: the weak network case.
class _SlowSource implements AnimeSource {
  const _SlowSource();

  /// Longer than the ten second launch limit, shorter than a test's wait.
  static const Duration delay = Duration(seconds: 12);

  @override
  String get id => 'slow';

  @override
  FilterCapabilities get filterCapabilities => const FilterCapabilities();

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) =>
      Future<PagedResult<LatestEpisode>>.delayed(
        delay,
        () => const PagedResult<LatestEpisode>(
          items: <LatestEpisode>[],
          hasNextPage: false,
        ),
      );

  @override
  Future<PagedResult<AnimeSummary>> getFeatured(int page) =>
      Future<PagedResult<AnimeSummary>>.delayed(
        delay,
        () => const PagedResult<AnimeSummary>(
          items: <AnimeSummary>[],
          hasNextPage: false,
        ),
      );

  @override
  Future<PagedResult<AnimeSummary>> search(
    String query,
    AnimeFilters filters,
    int page,
  ) => Future<PagedResult<AnimeSummary>>.delayed(
    delay,
    () => const PagedResult<AnimeSummary>(
          items: <AnimeSummary>[],
          hasNextPage: false,
        ),
  );

  @override
  Future<AnimeDetails> getDetails(AnimeRef ref) =>
      Future<AnimeDetails>.delayed(delay, () => throw UnimplementedError());

  @override
  Future<List<Episode>> getEpisodes(AnimeRef ref) =>
      Future<List<Episode>>.delayed(delay, () => const <Episode>[]);

  @override
  Future<List<VideoServer>> getServers(EpisodeRef ref) =>
      Future<List<VideoServer>>.delayed(delay, () => const <VideoServer>[]);
}

/// One catalogue that answers at once with [items] episodes.
class _LiveSource implements AnimeSource {
  const _LiveSource({this.items = 1});

  final int items;

  @override
  String get id => 'live';

  @override
  FilterCapabilities get filterCapabilities => const FilterCapabilities();

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) async =>
      PagedResult<LatestEpisode>(
        items: <LatestEpisode>[
          for (var index = 0; index < items; index++)
            LatestEpisode(
              animeRef: AnimeRef(sourceId: id, key: 'a$index'),
              animeTitle: 'أنمي $index',
              episodeRef: EpisodeRef(
                sourceId: id,
                animeKey: 'a$index',
                key: 'e$index',
              ),
              episodeNumber: 1,
              coverUrl: '',
              releasedAt: DateTime.now(),
            ),
        ],
        hasNextPage: false,
      );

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
  ) async => const PagedResult<AnimeSummary>(
    items: <AnimeSummary>[],
    hasNextPage: false,
  );

  @override
  Future<AnimeDetails> getDetails(AnimeRef ref) async =>
      throw UnimplementedError();

  @override
  Future<List<Episode>> getEpisodes(AnimeRef ref) async => const <Episode>[];

  @override
  Future<List<VideoServer>> getServers(EpisodeRef ref) async =>
      const <VideoServer>[];
}

/// One catalogue that refuses every call: the failing case.
class _FailingSource extends _LiveSource {
  const _FailingSource();

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) async =>
      throw const NetworkFailure();

  @override
  Future<PagedResult<AnimeSummary>> getFeatured(int page) async =>
      throw const NetworkFailure();
}

class _AlwaysOnlineController extends NetworkStatusController {
  @override
  NetworkStatus build() => const NetworkStatus(state: NetworkState.online);
}

Future<void> _pump(WidgetTester tester, AnimeSource source) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SharedPreferences preferences = await SharedPreferences.getInstance();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        animeRepositoryProvider.overrideWithValue(
          AnimeRepository(
            sources: <AnimeSource>[source],
            gate: () => ContentGate.open,
          ),
        ),
        dataSaverActiveProvider.overrideWithValue(false),
        networkStatusProvider.overrideWith(_AlwaysOnlineController.new),
      ],
      child: const MaterialApp(
        locale: Locale('ar'),
        localizationsDelegates: <LocalizationsDelegate<dynamic>>[
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: LatestScreen(),
      ),
    ),
  );
  await tester.pump();
}

/// The one small loading mark inside the content area.
Finder get _skeleton => find.byType(InlineLoading);

void main() {
  // Read from the app's own table, so the test does not depend on a copy of an
  // Arabic string typed by hand.
  final AppLocalizations l10n = lookupAppLocalizations(const Locale('ar'));

  testWidgets('a silent catalogue ends on the error with a retry', (
    WidgetTester tester,
  ) async {
    await _pump(tester, const _SlowSource());
    expect(_skeleton, findsOneWidget);

    // The launch limit is ten seconds: nothing may stay loading after it.
    await tester.pump(const Duration(seconds: 11));
    await tester.pump(const Duration(milliseconds: 400));

    expect(_skeleton, findsNothing);
    expect(find.text(l10n.retry), findsWidgets);

    // Let the late answer land so nothing is left reading after the test.
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a failing catalogue ends on the error, not the skeleton', (
    WidgetTester tester,
  ) async {
    await _pump(tester, const _FailingSource());
    await tester.pump(const Duration(seconds: 11));
    await tester.pump(const Duration(milliseconds: 400));

    expect(_skeleton, findsNothing);
    // Every catalogue refused: the page says so instead of reading for ever.
    expect(
      find.text(l10n.retry).evaluate().isNotEmpty ||
          find.text(l10n.latestEmpty).evaluate().isNotEmpty,
      isTrue,
    );
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a catalogue with nothing to show ends on the empty message', (
    WidgetTester tester,
  ) async {
    await _pump(tester, const _LiveSource(items: 0));
    await tester.pump(const Duration(seconds: 11));
    await tester.pump(const Duration(milliseconds: 400));

    expect(_skeleton, findsNothing);
    expect(find.text(l10n.latestEmpty), findsWidgets);
  });

  testWidgets('the first card replaces the skeleton at once', (
    WidgetTester tester,
  ) async {
    await _pump(tester, const _LiveSource());
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 400));

    expect(_skeleton, findsNothing);
    expect(find.textContaining('أنمي 0'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  // Closing the screen at the end of every test above unmounts it while a read
  // is still running: Riverpod used to throw from `dispose` there, which
  // aborted the tree's own unmount and left the old read alive.
}
