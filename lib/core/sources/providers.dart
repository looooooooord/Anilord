import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/anime_source.dart';
import 'package:anilord/core/sources/config/source_config.dart';
import 'package:anilord/core/sources/extractors/video_extractors.dart';
import 'package:anilord/core/sources/failures/anime_failure.dart';
import 'package:anilord/core/sources/latest_enricher.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/sources/sources/cartoon_source.dart';
import 'package:anilord/core/sources/sources/catalogue_source.dart';
import 'package:anilord/core/sources/support/search_index.dart';
import 'package:anilord/core/sources/support/source_http.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Builds the aggregated repository from [config]: a disabled source is not
/// constructed at all, and a source with a base URL and mirrors is built
/// against them. The notification worker calls this with the bundled config
/// inside its own isolate.
AnimeRepository buildAnimeRepository({
  SourceConfig config = SourceConfig.bundled,
  ContentGate Function()? gate,
  void Function(String sourceId, bool ok, int items)? onFeedSource,
}) {
  final extraction = VideoExtraction(SourceHttp.mediaClient());
  final firestore = FirestoreClient(SourceHttp.jsonClient());
  final index = SearchIndexClient(SourceHttp.jsonClient(), firestore);

  final sources = <AnimeSource>[];
  if (config.isEnabled('catalogue')) {
    sources.add(CatalogueSource(index, firestore, extraction));
  }

  void addCartoon(String id, CartoonCatalogue catalogue) {
    if (!config.isEnabled(id)) return;
    final SourceOverride? override = config.overrideFor(id);
    final List<String> bases = <String>[
      if (override?.baseUrl != null) override!.baseUrl!,
      ...?override?.mirrors,
    ];
    final Map<String, String> headers = <String, String>{
      ...?override?.headers,
      if (override?.userAgent != null) 'User-Agent': override!.userAgent!,
    };
    sources.add(
      CartoonSource(
        SourceHttp.textClient(headers: headers),
        catalogue: catalogue,
        bases: bases,
        headers: headers,
      ),
    );
  }

  addCartoon('cartoon-sp', CartoonCatalogue.spaceToonGo);
  addCartoon('cartoon-tg', CartoonCatalogue.classic);

  return AnimeRepository(
    sources: List<AnimeSource>.unmodifiable(sources),
    gate: gate,
    onFeedSource: onFeedSource,
  );
}

/// The single repository every screen reads from. It is rebuilt when the
/// remote configuration changes, so a new domain applies without a restart.
final animeRepositoryProvider = Provider<AnimeRepository>((ref) {
  final SourceConfig config = ref.watch(effectiveSourceConfigProvider);
  // Rebuild on a gate change so every cached feed is refilled under the new
  // rule; the gate itself is read per call, so nothing stale can slip through.
  ref.watch(contentGateProvider);
  return buildAnimeRepository(
    config: config,
    gate: () => ref.read(contentGateProvider),
  );
});

/// Reads the fields the latest feed leaves out, three titles at a time.
final latestEnricherProvider = Provider<LatestEnricher>(
  (ref) => LatestEnricher(ref.watch(animeRepositoryProvider)),
);

/// The aggregated latest-episodes feed.
final latestFeedProvider =
    AsyncNotifierProvider<LatestFeedController, PagedResult<LatestEpisode>>(
      LatestFeedController.new,
    );

class LatestFeedController extends AsyncNotifier<PagedResult<LatestEpisode>> {
  bool _busy = false;

  @override
  Future<PagedResult<LatestEpisode>> build() async {
    final DiagnosticsSpan span = DiagnosticsLog.instance.startSpan(
      'latest',
      'load',
    );
    try {
      final PagedResult<LatestEpisode> result = await ref
          .read(animeRepositoryProvider)
          .latestEpisodes();
      DiagnosticsLog.instance.event('latest', 'loaded=${result.items.length}');
      return result;
    } finally {
      span.stop();
    }
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (_busy || current == null || !current.hasNextPage) return;
    _busy = true;
    final DiagnosticsSpan span = DiagnosticsLog.instance.startSpan(
      'latest',
      'more',
    );
    try {
      final repository = ref.read(animeRepositoryProvider);
      state = AsyncData(await repository.nextLatestEpisodes());
      DiagnosticsLog.instance.event(
        'latest',
        'update=${state.asData?.value.items.length ?? 0}',
      );
    } on AnimeFailure catch (failure, stackTrace) {
      state = AsyncError(failure, stackTrace);
    } finally {
      span.stop();
      _busy = false;
    }
  }
}

/// The featured titles, one update per catalogue as soon as it answers.
final featuredBatchesProvider = StreamProvider<PagedResult<AnimeSummary>>(
  (ref) => ref.watch(animeRepositoryProvider).featuredBatches(),
);

/// The aggregated featured feed used by the hero and suggestions.
final featuredFeedProvider =
    AsyncNotifierProvider<FeaturedFeedController, PagedResult<AnimeSummary>>(
      FeaturedFeedController.new,
    );

class FeaturedFeedController extends AsyncNotifier<PagedResult<AnimeSummary>> {
  bool _busy = false;

  @override
  Future<PagedResult<AnimeSummary>> build() =>
      ref.read(animeRepositoryProvider).featured();

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (_busy || current == null || !current.hasNextPage) return;
    _busy = true;
    try {
      final repository = ref.read(animeRepositoryProvider);
      state = AsyncData(await repository.nextFeatured());
    } on AnimeFailure catch (failure, stackTrace) {
      state = AsyncError(failure, stackTrace);
    } finally {
      _busy = false;
    }
  }
}

/// The aggregated search feed, reset on every new query or filter.
final searchFeedProvider =
    AsyncNotifierProvider<SearchFeedController, PagedResult<AnimeSummary>>(
      SearchFeedController.new,
    );

class SearchFeedController extends AsyncNotifier<PagedResult<AnimeSummary>> {
  bool _busy = false;

  @override
  Future<PagedResult<AnimeSummary>> build() async =>
      const PagedResult(items: <AnimeSummary>[], hasNextPage: false);

  Future<void> search(String query, AnimeFilters filters) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(animeRepositoryProvider).search(query, filters),
    );
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (_busy || current == null || !current.hasNextPage) return;
    _busy = true;
    try {
      final repository = ref.read(animeRepositoryProvider);
      state = AsyncData(await repository.nextSearch());
    } on AnimeFailure catch (failure, stackTrace) {
      state = AsyncError(failure, stackTrace);
    } finally {
      _busy = false;
    }
  }
}

int _requestTagCounter = 0;

/// Registers a cancellation tag for one provider instance and cancels its
/// in-flight requests when the provider is disposed (the screen left).
String _autoDisposeTag(Ref ref, AnimeRepository repository, String prefix) {
  final String tag = '$prefix:${++_requestTagCounter}';
  ref.onDispose(() => repository.cancelTag(tag));
  return tag;
}

/// The details of one title, routed to its own catalogue.
final animeDetailsProvider = FutureProvider.autoDispose
    .family<AnimeDetails, AnimeRef>((ref, animeRef) async {
      // Read the repository instead of watching it so transient source-config
      // changes (e.g. settings sync) do not refetch and flicker the page.
      final AnimeRepository repository = ref.read(animeRepositoryProvider);
      final String tag = _autoDisposeTag(ref, repository, 'details');
      return repository.details(animeRef, cancelTag: tag);
    });

/// The «قد يعجبك أيضاً» shelf, loaded lazily near the end of the page.
final recommendationsProvider = StreamProvider.autoDispose
    .family<RecommendationsSnapshot, AnimeRef>((Ref ref, AnimeRef animeRef) {
      final AnimeRepository repository = ref.watch(animeRepositoryProvider);
      final String tag = _autoDisposeTag(ref, repository, 'related');
      return repository.recommendationBatches(animeRef, cancelTag: tag);
    });

/// The episodes of one title.
final animeEpisodesProvider = FutureProvider.autoDispose
    .family<List<Episode>, AnimeRef>((ref, animeRef) {
      final AnimeRepository repository = ref.read(animeRepositoryProvider);
      final String tag = _autoDisposeTag(ref, repository, 'episodes');
      return repository.episodes(animeRef, cancelTag: tag);
    });

/// The mirrors of one episode.
final episodeServersProvider = FutureProvider.autoDispose
    .family<List<VideoServer>, EpisodeRef>((ref, episodeRef) {
      final AnimeRepository repository = ref.read(animeRepositoryProvider);
      final String tag = _autoDisposeTag(ref, repository, 'servers');
      return repository.servers(episodeRef, cancelTag: tag);
    });
