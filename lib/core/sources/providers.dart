import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/anime_source.dart';
import 'package:anilord/core/sources/config/source_config.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/sources/extractors/video_extractors.dart';
import 'package:anilord/core/sources/latest_enricher.dart';
import 'package:anilord/core/sources/failures/anime_failure.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/sources/franchise/franchise_engine.dart';
import 'package:anilord/core/sources/sources/cartoon_source.dart';
import 'package:anilord/core/sources/sources/catalogue_source.dart';
import 'package:anilord/core/sources/support/search_index.dart';
import 'package:anilord/core/sources/support/source_http.dart';

/// Builds the aggregated repository from [config]: a disabled source is not
/// constructed at all, and a source with a base URL and mirrors is built
/// against them. The notification worker calls this with the bundled config
/// inside its own isolate.
AnimeRepository buildAnimeRepository({
  SourceConfig config = SourceConfig.bundled,
  ContentGate Function()? gate,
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
      DiagnosticsLog.instance.event(
        'latest',
        'loaded=${result.items.length}',
      );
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

/// The details of one title, routed to its own catalogue.
final animeDetailsProvider = FutureProvider.family<AnimeDetails, AnimeRef>((
  ref,
  animeRef,
) async {
  // Read the repository instead of watching it so transient source-config
  // changes (e.g. settings sync) do not refetch and flicker the page.
  final AnimeRepository repository = ref.read(animeRepositoryProvider);
  return repository.details(animeRef);
});

/// The «قد يعجبك أيضاً» shelf, read after the page is already on screen so it
/// never delays the details themselves.
///
/// The order is the one the shelf promises: the work's own catalogue first
/// (its other seasons, then its films, OVAs and specials, in order), then
/// another catalogue's version of the same name, then close matches by name
/// or genres. The work being looked at is never listed.
final relatedTitlesProvider =
    FutureProvider.family<List<AnimeSummary>, AnimeRef>((ref, animeRef) async {
      final AnimeRepository repository = ref.read(animeRepositoryProvider);
      final FranchiseEngine engine = repository.franchises;
      final AnimeDetails details = await repository.details(animeRef);
      final AnimeSummary subject = details.summary;
      final List<AnimeSummary> shelf = <AnimeSummary>[];
      final Set<String> seen = <String>{};
      void add(AnimeSummary item) {
        // Sources stay isolated: another catalogue's copy is its own entry.
        if (item.ref == subject.ref) return;
        if (!seen.add(item.ref.opaque)) return;
        shelf.add(item);
      }

      // The franchise the page belongs to, read by the shared engine: seasons
      // from season 1, then films, specials and dubbed copies, the opened
      // source's own entries first.
      final String franchise = engine.franchiseKey(subject.title);
      final List<FranchiseGroup> groups = engine.group(<AnimeSummary>[
        subject,
        ...details.related,
      ]);
      for (final FranchiseGroup group in groups) {
        if (group.key != franchise) continue;
        for (final AnimeSummary item in group.all) {
          if (item.ref.sourceId == subject.ref.sourceId) add(item);
        }
      }
      for (final FranchiseGroup group in groups) {
        if (group.key != franchise) continue;
        for (final AnimeSummary item in group.all) {
          add(item);
        }
      }

      try {
        for (final AnimeSummary item in await repository.similarTitles(
          subject,
        )) {
          add(item);
        }
      } on Object {
        // A suggestion is a nicety: a failing lookup leaves what is there.
      }
      // The shelf of a franchise is read again for free while the app runs.
      ref.keepAlive();
      return List<AnimeSummary>.unmodifiable(shelf);
    });

/// The episodes of one title.
final animeEpisodesProvider = FutureProvider.family<List<Episode>, AnimeRef>((
  ref,
  animeRef,
) {
  return ref.read(animeRepositoryProvider).episodes(animeRef);
});

/// The mirrors of one episode.
final episodeServersProvider =
    FutureProvider.family<List<VideoServer>, EpisodeRef>((ref, episodeRef) {
      return ref.read(animeRepositoryProvider).servers(episodeRef);
    });
