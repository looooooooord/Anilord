import 'dart:async';
import 'dart:collection';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/latest_enricher.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/startup/startup_guard.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/rotation.dart';
import 'package:anilord/core/widgets/anime_list_card.dart';
import 'package:anilord/core/widgets/card_actions.dart';
import 'package:anilord/core/widgets/cards_skeleton.dart';
import 'package:anilord/core/widgets/dock_inset.dart';
import 'package:anilord/core/widgets/feedback_states.dart';
import 'package:anilord/core/widgets/section_header.dart';
import 'package:anilord/core/widgets/state_switcher.dart';
import 'package:anilord/features/latest/presentation/widgets/continue_watching_row.dart';
import 'package:anilord/features/latest/presentation/widgets/episode_action_sheet.dart';
import 'package:anilord/features/latest/presentation/widgets/hero_carousel.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// Per-card state. Enrichment updates only this card's notifier, so the
/// neighbouring cards and the list itself are never rebuilt or reordered.
class _EpisodeSlot {
  _EpisodeSlot(this.item)
    : enriched = ValueNotifier<LatestEpisode?>(null),
      pending = ValueNotifier<bool>(!_isComplete(item));

  LatestEpisode item;
  final ValueNotifier<LatestEpisode?> enriched;
  final ValueNotifier<bool> pending;
  int refs = 0;
  bool settled = false;
  bool cancelled = false;
  LatestEpisode? next;
  LatestEnrichmentHandle? handle;

  static bool _isComplete(LatestEpisode item) =>
      item.rating != null &&
      item.genres.isNotEmpty &&
      item.releasedAt != null;

  void dispose() {
    handle?.cancel();
    handle = null;
    enriched.dispose();
    pending.dispose();
  }
}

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

  static const int _maxEntered = 400;
  static const int _maxSlots = 300;

  late final PagingController<int, LatestEpisode> _controller;

  /// Bounded LRU of keys that already played their entrance animation.
  final LinkedHashSet<String> _entered = LinkedHashSet<String>();

  /// Bounded LRU of per-card enrichment state.
  final LinkedHashMap<String, _EpisodeSlot> _slots =
      LinkedHashMap<String, _EpisodeSlot>();

  /// Slots whose enrichment result is ready for the next frame.
  final LinkedHashSet<_EpisodeSlot> _pendingApply =
      LinkedHashSet<_EpisodeSlot>();
  bool _applyScheduled = false;

  bool _more = true;
  bool _prefetching = false;
  int _generation = 0;
  int _feedId = 0;
  String _cancelTag = '';

  // The live batch stream of the newest episodes; refreshed on pull instead
  // of waiting for every catalogue to answer before the first card shows.
  StreamSubscription<PagedResult<LatestEpisode>>? _batch;

  @override
  void initState() {
    super.initState();
    _feedId = DateTime.now().microsecondsSinceEpoch;
    _controller = PagingController<int, LatestEpisode>(
      getNextPageKey: _nextPageKey,
      fetchPage: _fetchPage,
    );
    _controller.fetchNextPage();
  }

  @override
  void dispose() {
    _batch?.cancel();
    _releaseFeedTag();
    for (final _EpisodeSlot slot in _slots.values) {
      slot.handle?.cancel();
      slot.handle = null;
      slot.dispose();
    }
    _slots.clear();
    _pendingApply.clear();
    _controller.dispose();
    super.dispose();
  }

  void _releaseFeedTag() {
    if (_cancelTag.isEmpty) return;
    try {
      ref.read(animeRepositoryProvider).releaseTag(_cancelTag);
    } on Object {
      // The repository may already be gone during dispose.
    }
  }

  void _cancelFeed() {
    if (_cancelTag.isEmpty) return;
    try {
      ref.read(animeRepositoryProvider).cancelTag(_cancelTag);
    } on Object {
      // Nothing to cancel.
    }
    _cancelTag = '';
  }

  int? _nextPageKey(PagingState<int, LatestEpisode> state) {
    if (!_more) return null;
    return state.keys.isEmpty ? 0 : state.keys.last + 1;
  }

  Future<List<LatestEpisode>> _fetchPage(int pageKey) async {
    final AnimeRepository repository = ref.read(animeRepositoryProvider);
    if (pageKey == 0) {
      _generation++;
      _cancelFeed();
      _cancelTag = 'latest:$_feedId:$_generation';
      final Completer<List<LatestEpisode>> first =
          Completer<List<LatestEpisode>>();
      await _batch?.cancel();
      _batch = repository.latestBatches(cancelTag: _cancelTag).listen(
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
      if (items.isNotEmpty) StartupGuard.markFirstContent();
      return items;
    }

    _cancelTag = 'latest:$_feedId:$_generation:$pageKey';
    final Set<String> known = <String>{
      for (final List<LatestEpisode> page in _controller.value.pages)
        for (final LatestEpisode item in page) item.episodeRef.opaque,
    };
    final PagedResult<LatestEpisode> next = await repository
        .nextLatestEpisodes(cancelTag: _cancelTag);
    _more = next.hasNextPage;
    return <LatestEpisode>[
      for (final LatestEpisode item in next.items)
        if (!known.contains(item.episodeRef.opaque)) item,
    ];
  }

  _EpisodeSlot _slotFor(LatestEpisode item) {
    final String key = item.episodeRef.opaque;
    _EpisodeSlot? slot = _slots.remove(key);
    if (slot == null) {
      slot = _EpisodeSlot(item);
    } else {
      slot.item = item;
    }
    _slots[key] = slot;
    while (_slots.length > _maxSlots) {
      final String oldest = _slots.keys.first;
      final _EpisodeSlot candidate = _slots[oldest]!;
      if (candidate.refs > 0) break;
      _slots.remove(oldest);
      candidate.dispose();
    }
    return slot;
  }

  bool _markEntered(String key) {
    if (_entered.remove(key)) {
      _entered.add(key);
      return false;
    }
    _entered.add(key);
    while (_entered.length > _maxEntered) {
      _entered.remove(_entered.first);
    }
    return true;
  }

  /// A card became visible: start its enrichment if it still needs one.
  void _attachSlot(_EpisodeSlot slot) {
    slot.refs++;
    if (slot.settled || slot.handle != null) return;
    if (_EpisodeSlot._isComplete(slot.item)) {
      slot.settled = true;
      slot.pending.value = false;
      return;
    }
    // With the data saver on, the cards keep only what the feed already gave.
    if (ref.read(dataSaverActiveProvider)) return;
    slot.cancelled = false;
    final LatestEnricher enricher = ref.read(latestEnricherProvider);
    final LatestEnrichmentHandle handle = enricher.start(
      slot.item,
      visible: true,
    );
    slot.handle = handle;
    unawaited(
      handle.result.then(
        (LatestEpisode updated) {
          if (!mounted) return;
          slot.handle = null;
          if (slot.cancelled) return;
          slot.settled = true;
          if (updated != slot.item) slot.next = updated;
          _pendingApply.add(slot);
          _scheduleApply();
        },
        onError: (Object _) {
          if (!mounted) return;
          slot.handle = null;
          if (slot.cancelled) return;
          slot.settled = true;
          _pendingApply.add(slot);
          _scheduleApply();
        },
      ),
    );
  }

  /// A card left the tree: cancel its enrichment when it is still pending.
  void _detachSlot(_EpisodeSlot slot) {
    slot.refs = (slot.refs - 1).clamp(0, 1 << 20);
    if (slot.refs > 0) return;
    final LatestEnrichmentHandle? handle = slot.handle;
    if (handle != null && !slot.settled) {
      slot.cancelled = true;
      handle.cancel();
      slot.handle = null;
    }
  }

  /// Applies every enrichment result that arrived before the next frame in a
  /// single frame; only the affected cards listen to their own notifier.
  void _scheduleApply() {
    if (_applyScheduled) return;
    _applyScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _applyScheduled = false;
      if (!mounted) {
        _pendingApply.clear();
        return;
      }
      final List<_EpisodeSlot> ready = _pendingApply.toList(growable: false);
      _pendingApply.clear();
      for (final _EpisodeSlot slot in ready) {
        final LatestEpisode? update = slot.next;
        slot.next = null;
        if (update != null) slot.enriched.value = update;
        slot.pending.value = false;
      }
    });
    SchedulerBinding.instance.scheduleFrame();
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
    StartupGuard.markFirstContent();
    // A batch may land before the controller stored its first page; it is
    // that page rather than something to be thrown away.
    if (state.pages.isEmpty) {
      _controller.value = PagingState<int, LatestEpisode>(
        pages: <List<LatestEpisode>>[extra],
        keys: const <int>[0],
        hasNextPage: _more,
      );
      return;
    }
    final List<List<LatestEpisode>> pages = state.pages
        .map(List<LatestEpisode>.of)
        .toList();
    pages[pages.length - 1] = <LatestEpisode>[...pages.last, ...extra];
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
      _batch?.cancel();
      _batch = null;
      _controller.refresh();
    });
    final ColorScheme scheme = Theme.of(context).colorScheme;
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
                // Only the list area listens to paging state; the hero and
                // the shelf above it are never rebuilt by a page or a batch.
                sliver: ValueListenableBuilder<PagingState<int, LatestEpisode>>(
                  valueListenable: _controller,
                  builder:
                      (
                        BuildContext context,
                        PagingState<int, LatestEpisode> state,
                        Widget? child,
                      ) => PagedSliverList<int, LatestEpisode>(
                        state: state,
                        fetchNextPage: _controller.fetchNextPage,
                        builderDelegate:
                            PagedChildBuilderDelegate<LatestEpisode>(
                              itemBuilder:
                                  (
                                    BuildContext context,
                                    LatestEpisode item,
                                    int index,
                                  ) => _card(context, item, index),
                              firstPageProgressIndicatorBuilder:
                                  (BuildContext context) => const CardsSkeleton(),
                              firstPageErrorIndicatorBuilder:
                                  (BuildContext context, Object error) =>
                                      AppErrorState(
                                        icon: AppIcons.wifiSlash,
                                        message: l10n.errorLoad,
                                        retryLabel: l10n.retry,
                                        onRetry: _controller.refresh,
                                      ),
                              noItemsFoundIndicatorBuilder:
                                  (BuildContext context) => AppEmptyState(
                                    icon: AppIcons.television,
                                    message: l10n.emptyLatest,
                                  ),
                              newPageProgressIndicatorBuilder:
                                  (BuildContext context) => const PagingFooter(),
                              newPageErrorIndicatorBuilder:
                                  (BuildContext context, Object error) =>
                                      PagingErrorRow(
                                        message: l10n.errorUnexpected,
                                        retryLabel: l10n.retry,
                                        onRetry: _controller.fetchNextPage,
                                      ),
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
    // Skeleton, carousel and error have different heights: fade between them
    // and animate the height, so the top of the page never jumps or flashes.
    return StateSwitcher(
      child: featured.when(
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
      ),
    );
  }

  Widget _card(BuildContext context, LatestEpisode item, int index) {
    _prefetchIfNear(index);
    final _EpisodeSlot slot = _slotFor(item);
    return _LatestEpisodeCard(
      key: ValueKey<String>(item.episodeRef.opaque),
      slot: slot,
      index: index,
      screen: this,
    );
  }
}

/// One row of the list. It listens only to its own slot, so an enrichment
/// result rebuilds exactly this card and nothing else.
class _LatestEpisodeCard extends StatefulWidget {
  const _LatestEpisodeCard({
    required this.slot,
    required this.index,
    required this.screen,
    super.key,
  });

  final _EpisodeSlot slot;
  final int index;
  final _LatestScreenState screen;

  @override
  State<_LatestEpisodeCard> createState() => _LatestEpisodeCardState();
}

class _LatestEpisodeCardState extends State<_LatestEpisodeCard> {
  late final bool _isNew;

  @override
  void initState() {
    super.initState();
    _isNew = widget.screen._markEntered(widget.slot.item.episodeRef.opaque);
    widget.screen._attachSlot(widget.slot);
  }

  @override
  void dispose() {
    widget.screen._detachSlot(widget.slot);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final _LatestScreenState screen = widget.screen;
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[
        widget.slot.enriched,
        widget.slot.pending,
      ]),
      builder: (BuildContext context, Widget? child) {
        final LatestEpisode item =
            widget.slot.enriched.value ?? widget.slot.item;
        final Widget card = AnimeListCard.episode(
          episode: item,
          pending: widget.slot.pending.value,
          heroTag: item.episodeRef.opaque,
          onTap: () => showEpisodeActionSheet(context, item),
          onLongPress: () {
            unawaited(cardLongPressHaptic());
            unawaited(showLatestEpisodeActions(context, screen.ref, item));
          },
        );
        if (!_isNew) return card;
        return card
            .animate()
            .fadeIn(duration: AppDurations.normal)
            .slideY(begin: 0.04, curve: AppCurves.standard);
      },
    );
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
