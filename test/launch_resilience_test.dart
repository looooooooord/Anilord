import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/settings/content_preferences.dart';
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
import 'package:anilord/core/sources/support/feed_cache.dart';
import 'package:anilord/core/system/connectivity_provider.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/inline_loading.dart';
import 'package:anilord/features/latest/presentation/latest_screen.dart';

/// A catalogue that accepts every request and never answers: the worst case
/// for a launch, and the one that used to leave the loading mark for ever.
class _HangingSource implements AnimeSource {
  const _HangingSource();

  @override
  String get id => 'hang';

  @override
  FilterCapabilities get filterCapabilities => const FilterCapabilities();

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) =>
      Completer<PagedResult<LatestEpisode>>().future;

  @override
  Future<PagedResult<AnimeSummary>> getFeatured(int page) =>
      Completer<PagedResult<AnimeSummary>>().future;

  @override
  Future<PagedResult<AnimeSummary>> search(
    String query,
    AnimeFilters filters,
    int page,
  ) => Completer<PagedResult<AnimeSummary>>().future;

  @override
  Future<AnimeDetails> getDetails(AnimeRef ref) =>
      Completer<AnimeDetails>().future;

  @override
  Future<List<Episode>> getEpisodes(AnimeRef ref) =>
      Completer<List<Episode>>().future;

  @override
  Future<List<VideoServer>> getServers(EpisodeRef ref) =>
      Completer<List<VideoServer>>().future;
}

/// A catalogue that refuses every request at once.
class _ThrowingSource implements AnimeSource {
  @override
  String get id => 'throw';

  @override
  FilterCapabilities get filterCapabilities => const FilterCapabilities();

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) async =>
      throw const NetworkFailure();

  @override
  Future<PagedResult<AnimeSummary>> getFeatured(int page) async =>
      throw const NetworkFailure();

  @override
  Future<PagedResult<AnimeSummary>> search(
    String query,
    AnimeFilters filters,
    int page,
  ) async => throw const NetworkFailure();

  @override
  Future<AnimeDetails> getDetails(AnimeRef ref) async =>
      throw const NetworkFailure();

  @override
  Future<List<Episode>> getEpisodes(AnimeRef ref) async =>
      throw const NetworkFailure();

  @override
  Future<List<VideoServer>> getServers(EpisodeRef ref) async =>
      throw const NetworkFailure();
}

/// A catalogue that answers at once with nothing.
class _EmptySource implements AnimeSource {
  @override
  String get id => 'empty';

  @override
  FilterCapabilities get filterCapabilities => const FilterCapabilities();

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) async =>
      const PagedResult<LatestEpisode>(
        items: <LatestEpisode>[],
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

/// A stored page from an older format, or one whose bytes were damaged.
class _CorruptCache extends FeedCache {
  @override
  Future<List<Map<String, Object?>>?> read(String name) async =>
      <Map<String, Object?>>[
        <String, Object?>{'old': 'format'},
        <String, Object?>{},
        <String, Object?>{'anime': 42},
      ];

  @override
  Future<void> write(String name, List<Map<String, Object?>> items) async {}
}

class _AlwaysOnlineController extends NetworkStatusController {
  @override
  NetworkStatus build() => const NetworkStatus(state: NetworkState.online);
}

Future<void> _pump(
  WidgetTester tester,
  AnimeSource source, {
  Map<String, Object> prefs = const <String, Object>{},
  Widget? overlay,
}) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues(prefs);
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
      child: MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              const LatestScreen(),
              ?overlay,
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

/// The launch budget plus one settled frame.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 11));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  final AppLocalizations l10n = lookupAppLocalizations(const Locale('ar'));

  testWidgets('a catalogue that never answers still ends the launch', (
    WidgetTester tester,
  ) async {
    await _pump(tester, const _HangingSource());
    expect(find.byType(InlineLoading), findsOneWidget);
    // The mark is small and lives inside the page, never over it.
    expect(
      tester.getSize(find.byType(InlineLoading)).height,
      lessThan(120),
    );

    await _settle(tester);

    expect(find.byType(InlineLoading), findsNothing);
    expect(find.text(l10n.retry), findsOneWidget);
    expect(find.text(l10n.latestCopyDiagnostics), findsOneWidget);
    // The hidden log writes on a short timer; let it finish before the test.
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('a catalogue that throws ends on the error with both buttons', (
    WidgetTester tester,
  ) async {
    await _pump(tester, _ThrowingSource());
    await _settle(tester);

    expect(find.byType(InlineLoading), findsNothing);
    expect(find.text(l10n.retry), findsOneWidget);
    expect(find.text(l10n.latestCopyDiagnostics), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('a catalogue with nothing to show ends on the empty message', (
    WidgetTester tester,
  ) async {
    await _pump(tester, _EmptySource());
    await _settle(tester);

    expect(find.byType(InlineLoading), findsNothing);
    expect(find.text(l10n.latestEmpty), findsOneWidget);
  });

  testWidgets('the dock stays on the floor while the feed loads', (
    WidgetTester tester,
  ) async {
    const Key dock = Key('test-dock');
    await _pump(
      tester,
      const _HangingSource(),
      overlay: Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(key: dock, width: 220, height: 56),
      ),
    );

    final Rect rect = tester.getRect(find.byKey(dock));
    expect(rect.bottom, moreOrLessEquals(780, epsilon: 0.5));

    // Still there, and still on the floor, after the launch settles.
    await _settle(tester);
    expect(find.byType(InlineLoading), findsNothing);
    final Rect after = tester.getRect(find.byKey(dock));
    expect(after.bottom, moreOrLessEquals(780, epsilon: 0.5));
    await tester.pump(const Duration(seconds: 3));
  });

  test('a missing or empty content choice means every catalogue', () async {
    for (final String? stored in <String?>[null, 'null', '[]', '{"k":1}']) {
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageKeys.contentKinds: ?stored,
      });
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      final ProviderContainer container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
        ],
      );
      addTearDown(container.dispose);
      final ContentPreferences value = container.read(
        contentPreferencesProvider,
      );
      expect(value.kinds.length, ContentKind.values.length, reason: '$stored');
      expect(value.isEmpty, isFalse);
    }
  });

  test('a corrupted cache page is dropped, not read', () async {
    final AnimeRepository repository = AnimeRepository(
      sources: <AnimeSource>[const _NoopSource()],
      feedCache: _CorruptCache(),
      gate: () => ContentGate.open,
    );

    final PagedResult<LatestEpisode>? cached = await repository.cachedLatest();
    expect(cached, isNotNull);
    expect(cached!.items, isEmpty);

    final PagedResult<AnimeSummary>? featured = await repository
        .cachedFeatured();
    expect(featured, isNotNull);
    expect(featured!.items, isEmpty);
  });

  test('a silent catalogue closes the batch stream inside its timeout', () async {
    final AnimeRepository repository = AnimeRepository(
      sources: <AnimeSource>[const _HangingSource()],
      timeout: const Duration(milliseconds: 150),
      gate: () => ContentGate.open,
    );

    final List<PagedResult<LatestEpisode>> batches = <PagedResult<LatestEpisode>>[];
    Object? failure;
    final Completer<void> done = Completer<void>();
    repository.latestBatches(fresh: true).listen(
      batches.add,
      onError: (Object error) => failure = error,
      onDone: done.complete,
    );

    // The stream always ends — with an answer or with an error — instead of
    // staying open behind a catalogue that never replies.
    await done.future.timeout(const Duration(seconds: 3));
    expect(failure, isNotNull);
    expect(batches.every((PagedResult<LatestEpisode> page) => page.items.isEmpty), isTrue);
  });
}

class _NoopSource implements AnimeSource {
  const _NoopSource();

  @override
  String get id => 'noop';

  @override
  FilterCapabilities get filterCapabilities => const FilterCapabilities();

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) async =>
      const PagedResult<LatestEpisode>(
        items: <LatestEpisode>[],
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
