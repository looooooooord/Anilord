import 'dart:async';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/latest_enricher.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/rotation.dart';
import 'package:anilord/core/widgets/anime_list_card.dart';
import 'package:anilord/core/widgets/card_actions.dart';
import 'package:anilord/core/widgets/cards_skeleton.dart';
import 'package:anilord/core/widgets/dock_inset.dart';
import 'package:anilord/core/widgets/feedback_states.dart';
import 'package:anilord/core/widgets/section_header.dart';
import 'package:anilord/features/latest/presentation/widgets/continue_watching_row.dart';
import 'package:anilord/features/latest/presentation/widgets/episode_action_sheet.dart';
import 'package:anilord/features/latest/presentation/widgets/hero_carousel.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// The Latest tab: a featured hero over the newest episodes, with
/// pull-to-refresh and endless scrolling across every catalogue.
class LatestScreen extends ConsumerStatefulWidget {
  const LatestScreen({super.key});

  @override
  ConsumerState<LatestScreen> createState() => _LatestScreenState();
}

class _LatestScreenState extends ConsumerState<LatestScreen> {
  /// Fewer hero covers are fetched while the data saver is on.
  int get _heroLimit => ref.read(dataSaverActiveProvider) ? 4 : 8;

  late final PagingController<int, LatestEpisode> _controller;
  final Set<String> _entered = <String>{};

  /// Episodes whose background read finished, so their placeholder rows can
  /// collapse into real values or disappear.
  final Set<String> _settled = <String>{};
  bool _more = true;
  bool _prefetching = false;

  // The live batch stream of the newest episodes; refreshed on pull instead
  // of waiting for every catalogue to answer before the first card shows.
  StreamSubscription<PagedResult<LatestEpisode>>? _batch;

  @override
  void initState() {
    super.initState();
    _controller = PagingController<int, LatestEpisode>(
      getNextPageKey: _nextPageKey,
      fetchPage: _fetchPage,
    );
    // The paged list is drawn from a plain field, so the page it holds only
    // reaches the screen when the widget rebuilds. Without this the feed kept
    // its skeleton until another tab forced a rebuild.
    _controller.addListener(_rebuild);
    _controller.fetchNextPage();
  }

  @override
  void dispose() {
    _batch?.cancel();
    _controller.removeListener(_rebuild);
    _controller.dispose();
    super.dispose();
  }

  /// Rebuilds for every page or item the paged controller reports.
  void _rebuild() {
    if (mounted) setState(() {});
  }

  int? _nextPageKey(PagingState<int, LatestEpisode> state) {
    if (!_more) return null;
    return state.keys.isEmpty ? 0 : state.keys.last + 1;
  }

  Future<List<LatestEpisode>> _fetchPage(int pageKey) async {
    final AnimeRepository repository = ref.read(animeRepositoryProvider);
    if (pageKey == 0) {
      final Completer<List<LatestEpisode>> first =
          Completer<List<LatestEpisode>>();
      await _batch?.cancel();
      _batch = repository.latestBatches().listen(
        (PagedResult<LatestEpisode> batch) {
          _more = batch.hasNextPage;
          if (first.isCompleted) {
            _appendBatch(batch.items);
          } else if (batch.items.isNotEmpty) {
            // Wait for the first catalogue with content; the empty snapshots
            // of a failing source must not decide the first page.
            first.complete(batch.items);
          }
        },
        onError: (Object error, StackTrace stack) {
          if (!first.isCompleted) first.completeError(error, stack);
        },
        onDone: () {
          if (!first.isCompleted) first.complete(const <LatestEpisode>[]);
        },
      );
      final List<LatestEpisode> items = await first.future;
      _enrich(items);
      return items;
    }

    final Set<String> known = <String>{
      for (final List<LatestEpisode> page in _controller.value.pages)
        for (final LatestEpisode item in page) item.episodeRef.opaque,
    };
    final PagedResult<LatestEpisode> next = await repository
        .nextLatestEpisodes();
    _more = next.hasNextPage;
    final List<LatestEpisode> fresh = <LatestEpisode>[
      for (final LatestEpisode item in next.items)
        if (!known.contains(item.episodeRef.opaque)) item,
    ];
    _enrich(fresh);
    return fresh;
  }

  /// Reads the missing fields of [items] behind the list, then updates each
  /// card in place. The list is never held back waiting for it.
  void _enrich(List<LatestEpisode> items) {
    // With the data saver on, the cards keep only what the feed already gave.
    if (ref.read(dataSaverActiveProvider)) return;
    final LatestEnricher enricher = ref.read(latestEnricherProvider);
    for (final LatestEpisode item in items) {
      final String key = item.episodeRef.opaque;
      final bool complete =
          item.rating != null &&
          item.genres.isNotEmpty &&
          item.releasedAt != null;
      if (complete) {
        _settled.add(key);
        continue;
      }
      unawaited(
        enricher
            .enrich(item)
            .then((LatestEpisode updated) {
              if (!mounted) return;
              final bool wasSettled = _settled.contains(key);
              _settled.add(key);
              if (updated != item) {
                _replace(updated);
              } else if (!wasSettled) {
                setState(() {});
              }
            })
            .catchError((Object _) {
              if (!mounted) return;
              setState(() => _settled.add(key));
            }),
      );
    }
  }

  /// Swaps one episode for its enriched copy without moving it.
  void _replace(LatestEpisode updated) {
    final PagingState<int, LatestEpisode> state = _controller.value;
    if (state.pages.isEmpty) return;
    var changed = false;
    final List<List<LatestEpisode>> pages = <List<LatestEpisode>>[];
    for (final List<LatestEpisode> page in state.pages) {
      final List<LatestEpisode> copy = <LatestEpisode>[];
      for (final LatestEpisode item in page) {
        if (item.episodeRef.opaque == updated.episodeRef.opaque) {
          copy.add(updated);
          changed = true;
        } else {
          copy.add(item);
        }
      }
      pages.add(copy);
    }
    if (!changed) return;
    _controller.value = PagingState<int, LatestEpisode>(
      pages: pages,
      keys: state.keys.toList(),
      hasNextPage: state.hasNextPage,
    );
  }

  /// Asks for the next page a few cards before the end.
  void _prefetchIfNear(int index) {
    final PagingState<int, LatestEpisode> state = _controller.value;
    final int total = state.pages.fold<int>(
      0,
      (int sum, List<LatestEpisode> page) => sum + page.length,
    );
    if (index < total - 3 || !_more || _prefetching) return;
    _prefetching = true;
    _controller.fetchNextPage();
    // The page controller reports completion through its own state, so the
    // guard is released after the request has had time to land.
    unawaited(
      Future<void>.delayed(
        const Duration(seconds: 2),
        () => _prefetching = false,
      ),
    );
  }

  Future<void> _refresh() async {
    ref.invalidate(featuredBatchesProvider);
    _more = true;
    _controller.refresh();
    await Future<void>.delayed(Duration.zero);
  }

  /// Appends a later batch without reordering the cards already shown.
  void _appendBatch(List<LatestEpisode> items) {
    if (!mounted) return;
    final PagingState<int, LatestEpisode> state = _controller.value;
    final Set<String> seen = <String>{
      for (final List<LatestEpisode> page in state.pages)
        for (final LatestEpisode item in page) item.episodeRef.opaque,
    };
    final List<LatestEpisode> extra = <LatestEpisode>[
      for (final LatestEpisode item in items)
        if (seen.add(item.episodeRef.opaque)) item,
    ];
    if (extra.isEmpty) return;
    // A batch may land before the controller stored its first page; it is
    // that page rather than something to be thrown away.
    if (state.pages.isEmpty) {
      _controller.value = PagingState<int, LatestEpisode>(
        pages: <List<LatestEpisode>>[extra],
        keys: const <int>[0],
        hasNextPage: _more,
      );
      _enrich(extra);
      return;
    }
    final List<List<LatestEpisode>> pages = state.pages
        .map(List<LatestEpisode>.of)
        .toList();
    pages[pages.length - 1] = <LatestEpisode>[...pages.last, ...extra];
    _enrich(extra);
    _controller.value = PagingState<int, LatestEpisode>(
      pages: pages,
      keys: state.keys.toList(),
      hasNextPage: _more,
    );
  }

  @override
  Widget build(BuildContext context) {
    // A content-type or +18 change rebuilds the repository: restart the feed
    // from the newly enabled catalogues instead of keeping old results.
    ref.listen<AnimeRepository>(animeRepositoryProvider, (
      AnimeRepository? previous,
      AnimeRepository next,
    ) {
      if (identical(previous, next) || !mounted) return;
      _entered.clear();
      _settled.clear();
      _batch?.cancel();
      _batch = null;
      _controller.refresh();
    });
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<PagedResult<AnimeSummary>> featured = ref.watch(
      featuredBatchesProvider,
    );

    return Scaffold(
      body: DockInsetBuilder(
        extra: AppSpacing.md,
        builder: (BuildContext context, double bottom) => RefreshIndicator(
          onRefresh: _refresh,
          color: scheme.primary,
          backgroundColor: scheme.surface,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverSafeArea(
                top: true,
                bottom: false,
                sliver: SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(
                      top: AppSpacing.xs,
                    ),
                    child: _hero(featured, l10n),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: ContinueWatchingRow()),
              SliverToBoxAdapter(
                child: SectionHeader(title: l10n.latestEpisodesSection),
              ),
              SliverPadding(
                padding: EdgeInsetsDirectional.only(bottom: bottom),
                sliver: PagedSliverList<int, LatestEpisode>(
                  state: _controller.value,
                  fetchNextPage: _controller.fetchNextPage,
                  builderDelegate: PagedChildBuilderDelegate<LatestEpisode>(
                    itemBuilder: (
                      BuildContext context,
                      LatestEpisode item,
                      int index,
                    ) => _card(context, item, index),
                    firstPageProgressIndicatorBuilder: (BuildContext context) =>
                        const CardsSkeleton(),
                    firstPageErrorIndicatorBuilder:
                        (BuildContext context, Object error) => AppErrorState(
                          icon: AppIcons.wifiSlash,
                          message: l10n.errorLoad,
                          retryLabel: l10n.retry,
                          onRetry: _controller.refresh,
                        ),
                    noItemsFoundIndicatorBuilder: (BuildContext context) =>
                        AppEmptyState(
                          icon: AppIcons.television,
                          message: l10n.emptyLatest,
                        ),
                    newPageProgressIndicatorBuilder: (BuildContext context) =>
                        const PagingFooter(),
                    newPageErrorIndicatorBuilder:
                        (BuildContext context, Object error) => PagingErrorRow(
                          message: l10n.errorUnexpected,
                          retryLabel: l10n.retry,
                          onRetry: _controller.fetchNextPage,
                        ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hero(
    AsyncValue<PagedResult<AnimeSummary>> featured,
    AppLocalizations l10n,
  ) {
    return featured.when(
      skipLoadingOnRefresh: true,
      loading: () => const _HeroSkeleton(),
      error: (Object error, StackTrace stackTrace) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: AppErrorState(
          icon: AppIcons.wifiSlash,
          message: l10n.errorLoad,
          retryLabel: l10n.retry,
          onRetry: () => ref.invalidate(featuredBatchesProvider),
        ),
      ),
      data: (PagedResult<AnimeSummary> value) {
        // A wider pool, rotated into a new set every two hours: the hero
        // does not change on every rebuild, and does not stay the same all day.
        final List<AnimeSummary> pool = value.items
            .take(_heroLimit * 3)
            .toList(growable: false);
        final List<AnimeSummary> items = rotate(
          pool,
          seed: timeBucketSeed(DateTime.now()),
        ).take(_heroLimit).toList(growable: false);
        if (items.isEmpty) return const SizedBox.shrink();
        return HeroCarousel(items: items);
      },
    );
  }

  Widget _card(BuildContext context, LatestEpisode item, int index) {
    _prefetchIfNear(index);
    final Widget card = AnimeListCard.episode(
      episode: item,
      pending: !_settled.contains(item.episodeRef.opaque),
      heroTag: item.episodeRef.opaque,
      onTap: () => showEpisodeActionSheet(context, item),
      onLongPress: () {
        unawaited(cardLongPressHaptic());
        unawaited(showLatestEpisodeActions(context, ref, item));
      },
    );
    final bool isNew = _entered.add(item.episodeRef.opaque);
    if (!isNew) return card;
    return card
        .animate()
        .fadeIn(duration: AppDurations.normal)
        .slideY(begin: 0.04, curve: AppCurves.standard);
  }
}

/// The hero's own loading shape, mirroring its rounded frame and lines.
class _HeroSkeleton extends StatelessWidget {
  const _HeroSkeleton();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final double width = MediaQuery.sizeOf(context).width - AppSpacing.md * 2;
    final double height = (width * 0.62).clamp(180.0, 320.0);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Skeletonizer(
        ignorePointers: true,
        child: SizedBox(
          height: height,
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            alignment: AlignmentDirectional.bottomStart,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: AppRadii.extraLargeShape,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _bone(scheme, width: 62, height: 18),
                    const SizedBox(width: AppSpacing.xs),
                    _bone(scheme, width: 48, height: 18),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                _bone(scheme, width: 220, height: 22),
                const SizedBox(height: AppSpacing.xs),
                _bone(scheme, width: 120, height: 22),
                const SizedBox(height: AppSpacing.sm),
                _bone(scheme, width: 120, height: 40, radius: AppRadii.pill),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bone(
    ColorScheme scheme, {
    required double width,
    required double height,
    double radius = AppSpacing.xxs,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
