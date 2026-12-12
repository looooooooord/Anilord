import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:skeletonizer/skeletonizer.dart';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/latest_enricher.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/core/system/connectivity_provider.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/utils/rotation.dart';
import 'package:anilord/core/navigation/tab_scroll_hub.dart';
import 'package:anilord/core/theme/app_density.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/motion.dart';
import 'package:anilord/core/widgets/anime_list_card.dart';
import 'package:anilord/core/widgets/card_actions.dart';
import 'package:anilord/core/widgets/cards_skeleton.dart';
import 'package:anilord/core/widgets/feedback_states.dart';
import 'package:anilord/core/widgets/floating_nav_bar.dart';
import 'package:anilord/core/widgets/section_header.dart';
import 'package:anilord/features/latest/domain/episode_groups.dart';
import 'package:anilord/features/latest/domain/load_phase.dart';
import 'package:anilord/features/latest/presentation/widgets/continue_watching_row.dart';
import 'package:anilord/features/latest/presentation/widgets/hero_carousel.dart';
import 'package:anilord/features/latest/presentation/widgets/episode_action_sheet.dart';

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
  final ScrollController _scroll = ScrollController();
  final ValueNotifier<double> _offset = ValueNotifier<double>(0);
  final ValueNotifier<bool> _deep = ValueNotifier<bool>(false);
  ScrollTopHandle? _handle;

  /// The scroll hub, kept for the lifetime of the screen. `ref` cannot be read
  /// from `dispose`: Riverpod 3 throws there, and the throw aborted the widget
  /// tree's own unmount — the paging controller and the feed subscription of
  /// the old screen were left running.
  late final ScrollTopHub _hub;
  final Set<String> _entered = <String>{};

  /// Episodes whose background read finished, so their placeholder rows can
  /// collapse into real values or disappear.
  final Set<String> _settled = <String>{};
  bool _more = true;
  bool _prefetching = false;
  bool _retrying = false;

  /// The launch state is settled by the first read or by the watchdog, so the
  /// screen can leave the skeleton even when every catalogue stays silent.
  bool _firstReadDone = false;
  bool _firstReadFailed = false;
  Timer? _watchdog;
  static const Duration _launchLimit = Duration(seconds: 4);

  /// When the launch started, kept outside the state on purpose. A screen that
  /// is built again while it waits (a route replacement, a tab restore) must
  /// inherit the wait it already spent; starting a new four seconds on every
  /// build is how a placeholder could stay on screen for ever.
  static DateTime? _launchStartedAt;

  /// The part of [_launchLimit] this launch has left.
  Duration get _launchRemaining {
    final DateTime? started = _launchStartedAt;
    if (started == null) return _launchLimit;
    final Duration left = _launchLimit - DateTime.now().difference(started);
    return left.isNegative ? Duration.zero : left;
  }

  void _startLaunchClock() {
    _launchStartedAt ??= DateTime.now();
    _watchdog?.cancel();
    _watchdog = Timer(_launchRemaining, _onLaunchTimeout);
  }

  void _stopLaunchClock() => _launchStartedAt = null;

  /// Enriched copies waiting for one shared frame. A background read per card
  /// used to rebuild the whole feed once per card; one burst now rebuilds it
  /// once, which is what kept fast scrolling from freezing.
  final Map<String, LatestEpisode> _updates = <String, LatestEpisode>{};
  Timer? _replaceTimer;
  Timer? _settleTimer;

  /// Only the cards of the first screen animate in. Later pages appear at
  /// once: a fade per new card while scrolling reads as lag, not polish.
  static const int _animatedCards = 10;

  // The live batch stream of the newest episodes; refreshed on pull instead
  // of waiting for every catalogue to answer before the first card shows.
  StreamSubscription<PagedResult<LatestEpisode>>? _batch;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _handle = ScrollTopHandle(
      scrollToTop: _scrollToTop,
      deep: _deep,
    );
    _hub = ref.read(scrollTopHubProvider);
    _hub.register(AppTab.latest, _handle!);
    _controller = PagingController<int, LatestEpisode>(
      getNextPageKey: _nextPageKey,
      fetchPage: _fetchPage,
    );
    // The paged list is drawn from a plain field, so the page it holds only
    // reaches the screen when the widget rebuilds. Without this the feed kept
    // its skeleton until another tab forced a rebuild.
    _controller.addListener(_rebuild);
    _controller.fetchNextPage();
    // A catalogue that never answers must not keep the skeleton up for ever.
    _startLaunchClock();
  }

  bool get _hasItems =>
      _controller.value.pages.any((List<LatestEpisode> page) => page.isNotEmpty);

  /// The one launch state. The deadline is part of the answer, not only of the
  /// timer: any rebuild at all after the limit settles the screen, so a lost
  /// timer cannot keep the placeholder up.
  FeedLoadPhase get _phase {
    if (_hasItems) return FeedLoadPhase.data;
    if (_firstReadFailed) return FeedLoadPhase.error;
    if (_firstReadDone) return FeedLoadPhase.empty;
    final DateTime? started = _launchStartedAt;
    if (started != null && DateTime.now().difference(started) >= _launchLimit) {
      return FeedLoadPhase.error;
    }
    return FeedLoadPhase.loading;
  }

  void _onLaunchTimeout() {
    if (!mounted) return;
    if (_hasItems) {
      _stopLaunchClock();
      return;
    }
    DiagnosticsLog.instance.event('latest', 'launch timeout, no items');
    _stopLaunchClock();
    setState(() {
      _firstReadDone = true;
      _firstReadFailed = true;
    });
  }

  /// Retry after an empty or failed launch: one fresh read, one skeleton, and
  /// the same bounded wait as the first attempt.
  void _retryLaunch() {
    _more = true;
    setState(() {
      _firstReadDone = false;
      _firstReadFailed = false;
    });
    // A retry the reader asked for gets its own full wait.
    _launchStartedAt = DateTime.now();
    _watchdog?.cancel();
    _watchdog = Timer(_launchLimit, _onLaunchTimeout);
    // refresh, not fetchNextPage: a first page that already settled (empty or
    // failed) would otherwise be skipped and the list would ask for page two.
    _controller.refresh();
  }

  @override
  void dispose() {
    final ScrollTopHandle? handle = _handle;
    if (handle != null) {
      _hub.unregister(AppTab.latest, handle);
    }
    _batch?.cancel();
    _replaceTimer?.cancel();
    _settleTimer?.cancel();
    _watchdog?.cancel();
    _controller.removeListener(_rebuild);
    _controller.dispose();
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _offset.dispose();
    _deep.dispose();
    super.dispose();
  }

  Future<void> _scrollToTop() async {
    if (!_scroll.hasClients) return;
    if (prefersReducedMotion(context)) {
      _scroll.jumpTo(0);
      return;
    }
    await _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
    );
  }

  /// Feeds the hero's parallax and the scroll-to-top handle. The page has no
  /// bar of its own: the hero and the section header already say where the
  /// reader is.
  void _onScroll() {
    if (!_scroll.hasClients) return;
    final double offset = _scroll.offset;
    _offset.value = offset;
    if (_scroll.position.hasViewportDimension) {
      _deep.value = offset > _scroll.position.viewportDimension * 1.5;
    }
  }

  /// Rebuilds for every page or item the paged controller reports, and stops
  /// the watchdog as soon as one real card exists.
  void _rebuild() {
    if (!mounted) return;
    if (_hasItems) {
      _watchdog?.cancel();
      _stopLaunchClock();
      _firstReadDone = true;
      _firstReadFailed = false;
    }
    setState(() {});
  }

  /// When the internet comes back, re-reads the feed that failed while it was
  /// gone. The retry is guarded so a flickering network cannot start a second
  /// request before the first one lands, and it never disturbs a list that is
  /// already showing content: only an empty or failed feed is retried.
  void _retryWhenOnline(NetworkStatus status) {
    if (status.offline) return;
    if (_retrying) return;
    final PagingState<int, LatestEpisode> state = _controller.value;
    final bool empty = state.pages.every((List<LatestEpisode> p) => p.isEmpty);
    if (!empty && state.error == null) return;
    _retrying = true;
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        _retrying = false;
        if (mounted) _controller.fetchNextPage();
      }),
    );
  }

  int? _nextPageKey(PagingState<int, LatestEpisode> state) {
    if (!_more) return null;
    return state.keys.isEmpty ? 0 : state.keys.last + 1;
  }

  Future<List<LatestEpisode>> _fetchPage(int pageKey) async {
    if (pageKey == 0) {
      // Every batch lands in the list the moment it arrives, so this page adds
      // nothing of its own; resolving it is what ends the first load. The read
      // is bounded: whatever the catalogues do, the skeleton goes away and the
      // screen shows data, an empty message or a retry.
      try {
        await _readFirstPage().timeout(_launchLimit);
        _firstReadDone = true;
        if (!_hasItems) {
          // A read that finished with nothing is an empty answer, not an error.
          _firstReadDone = true;
        }
      } on Object {
        if (!_hasItems) _firstReadFailed = true;
        _firstReadDone = true;
      } finally {
        _watchdog?.cancel();
        DiagnosticsLog.instance.event(
          'latest',
          'first read done items=$_hasItems failed=$_firstReadFailed',
        );
        if (mounted) setState(() {});
      }
      return const <LatestEpisode>[];
    }

    final Set<String> known = <String>{
      for (final List<LatestEpisode> page in _controller.value.pages)
        for (final LatestEpisode item in page) item.episodeRef.opaque,
    };
    final AnimeRepository repository = ref.read(animeRepositoryProvider);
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
                _queueUpdate(updated);
              } else if (!wasSettled) {
                _scheduleSettledRebuild();
              }
            })
            .catchError((Object _) {
              if (!mounted) return;
              _settled.add(key);
              _scheduleSettledRebuild();
            }),
      );
    }
  }

  /// Collects an enriched copy; the list is updated once for the whole burst.
  void _queueUpdate(LatestEpisode updated) {
    _updates[updated.episodeRef.opaque] = updated;
    _replaceTimer ??= Timer(
      const Duration(milliseconds: 80),
      _flushUpdates,
    );
  }

  /// Swaps every collected episode for its enriched copy in one step.
  void _flushUpdates() {
    _replaceTimer = null;
    if (!mounted || _updates.isEmpty) return;
    final Map<String, LatestEpisode> batch =
        Map<String, LatestEpisode>.of(_updates);
    _updates.clear();
    final PagingState<int, LatestEpisode> state = _controller.value;
    if (state.pages.isEmpty) return;
    var changed = false;
    final List<List<LatestEpisode>> pages = <List<LatestEpisode>>[];
    for (final List<LatestEpisode> page in state.pages) {
      final List<LatestEpisode> copy = <LatestEpisode>[];
      for (final LatestEpisode item in page) {
        final LatestEpisode? next = batch[item.episodeRef.opaque];
        if (next != null) {
          copy.add(next);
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

  /// Reveals the placeholders that just settled, once for the whole burst.
  void _scheduleSettledRebuild() {
    _settleTimer ??= Timer(const Duration(milliseconds: 80), () {
      _settleTimer = null;
      if (mounted) setState(() {});
    });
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

  /// Pull to refresh: the cards and the hero stay where they are while the
  /// newest page is read again, then swap in one step when it lands.
  ///
  /// The saved page of the previous session is skipped here — replaying it is
  /// why a pull used to leave the feed exactly as it was.
  Future<void> _refresh() async {
    ref.invalidate(featuredBatchesProvider);
    _more = true;
    try {
      await _readFreshPage();
    } on Object {
      // A failed refresh keeps what is already on screen.
    }
  }

  /// Reads the whole first page from the catalogues, then swaps it in once.
  ///
  /// Every catalogue answers separately, so replacing on the first answer
  /// dropped the cards of the catalogues that were still reading and put them
  /// back a moment later. They are gathered first and shown together; a slow
  /// catalogue is bounded by [timeout], and anything that arrives after it is
  /// appended to the list as usual.
  Future<void> _readFreshPage() async {
    final AnimeRepository repository = ref.read(animeRepositoryProvider);
    final List<LatestEpisode> collected = <LatestEpisode>[];
    final Set<String> known = <String>{};
    final Completer<void> done = Completer<void>();
    unawaited(_batch?.cancel());
    _batch = repository.latestBatches(fresh: true).listen(
      (PagedResult<LatestEpisode> batch) {
        _more = batch.hasNextPage;
        for (final LatestEpisode item in batch.items) {
          if (known.add(item.episodeRef.opaque)) collected.add(item);
        }
      },
      onError: (Object error, StackTrace stack) {
        if (!done.isCompleted) done.completeError(error, stack);
      },
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
    );
    try {
      await done.future.timeout(const Duration(seconds: 8));
    } on TimeoutException {
      if (collected.isEmpty) rethrow;
    }
    if (!mounted || collected.isEmpty) return;
    _showFirstPage(orderLatestEpisodes(collected));
  }

  /// Subscribes to the live batches. The first answer starts the list and every
  /// later batch is appended in arrival order.
  ///
  /// The previous subscription is dropped without waiting for it: a read that
  /// never finishes cancelling must not hold up the next one.
  Future<void> _readFirstPage() async {
    final AnimeRepository repository = ref.read(animeRepositoryProvider);
    final Completer<void> first = Completer<void>();
    unawaited(_batch?.cancel());
    _batch = repository.latestBatches().listen(
      (PagedResult<LatestEpisode> batch) {
        _more = batch.hasNextPage;
        // The repository hands over the merged page ordered by real release
        // time. While the reader is still at the top, the clearer order is
        // shown in place (no visible jump: the viewport has not moved); once
        // they have scrolled, nothing above them may move, so a late batch is
        // only appended.
        final bool atTop = !_scroll.hasClients || _scroll.offset <= 0;
        if (atTop && batch.items.isNotEmpty) {
          _replaceFirstPage(batch.items);
        } else {
          _appendBatch(batch.items);
        }
        if (!first.isCompleted && batch.items.isNotEmpty) first.complete();
      },
      onError: (Object error, StackTrace stack) {
        if (!first.isCompleted) first.completeError(error, stack);
      },
      onDone: () {
        if (!first.isCompleted) first.complete();
      },
    );
    await first.future;
  }

  /// Replaces the whole list with a fresh first page in one step.
  void _showFirstPage(List<LatestEpisode> items) {
    _entered.clear();
    _controller.value = PagingState<int, LatestEpisode>(
      pages: <List<LatestEpisode>>[List<LatestEpisode>.unmodifiable(items)],
      keys: const <int>[0],
      hasNextPage: _more,
    );
    _enrich(items);
  }

  /// Puts the merged first page in its release order while the reader is at
  /// the top. The cards keep their state (settled placeholders and background
  /// reads are keyed by episode, not by position).
  void _replaceFirstPage(List<LatestEpisode> items) {
    if (!mounted || items.isEmpty) return;
    final PagingState<int, LatestEpisode> state = _controller.value;
    // More than one page means the reader already loaded and scrolled; the
    // later batches then append as before.
    if (state.pages.length > 1) {
      _appendBatch(items);
      return;
    }
    final List<LatestEpisode> ordered = orderLatestEpisodes(items);
    final List<LatestEpisode>? current = state.pages.isEmpty
        ? null
        : state.pages.first;
    if (current != null && _sameOrder(current, ordered)) return;
    _entered.clear();
    _controller.value = PagingState<int, LatestEpisode>(
      pages: <List<LatestEpisode>>[List<LatestEpisode>.unmodifiable(ordered)],
      keys: const <int>[0],
      hasNextPage: _more,
    );
    _enrich(ordered);
  }

  static bool _sameOrder(List<LatestEpisode> a, List<LatestEpisode> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].episodeRef.opaque != b[i].episodeRef.opaque) return false;
    }
    return true;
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
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    ref.listen<NetworkStatus>(networkStatusProvider, (
      NetworkStatus? previous,
      NetworkStatus next,
    ) => _retryWhenOnline(next));
    final AsyncValue<PagedResult<AnimeSummary>> featured = ref.watch(
      featuredBatchesProvider,
    );

    final FeedLoadPhase phase = _phase;
    // Last resort: a launch that outlives its limit ends on this build, even
    // if its timer was lost. Frames are running (the placeholder itself keeps
    // animating), so the next frame can settle the state for good.
    if (phase == FeedLoadPhase.loading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _hasItems) return;
        final DateTime? started = _launchStartedAt;
        if (started == null) return;
        final Duration waited = DateTime.now().difference(started);
        if (waited < _launchLimit) return;
        DiagnosticsLog.instance.event(
          'latest',
          'launch deadline passed after ${waited.inMilliseconds}ms',
        );
        _stopLaunchClock();
        setState(() {
          _firstReadDone = true;
          _firstReadFailed = true;
        });
      });
    }

    return Scaffold(
      body: AnimatedSwitcher(
        duration: motionDuration(
          context,
          const Duration(milliseconds: 200),
        ),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        child: phase == FeedLoadPhase.loading
            ? KeyedSubtree(
                key: const ValueKey<String>('latest-skeleton'),
                child: _skeletonView(featured, l10n, scheme),
              )
            : KeyedSubtree(
                key: const ValueKey<String>('latest-content'),
                child: _contentView(featured, l10n, scheme),
              ),
      ),
    );
  }

  Widget _contentView(
    AsyncValue<PagedResult<AnimeSummary>> featured,
    AppLocalizations l10n,
    ColorScheme scheme,
  ) {
    return RefreshIndicator(
      onRefresh: _refresh,
      color: scheme.primary,
      backgroundColor: scheme.surface,
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverSafeArea(
            top: true,
            bottom: false,
            sliver: SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(top: AppSpacing.xs),
                child: _hero(featured, l10n),
              ),
            ),
          ),
          const SliverToBoxAdapter(child: ContinueWatchingRow()),
          SliverToBoxAdapter(
            child: SectionHeader(title: l10n.latestEpisodesSection),
          ),
          if (_hasItems)
            ..._episodeSlivers(l10n)
          else if (_phase == FeedLoadPhase.error ||
              _controller.value.error != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(top: AppSpacing.xl),
                child: PagingErrorRow(
                  message: l10n.errorUnexpected,
                  retryLabel: l10n.retry,
                  onRetry: _retryLaunch,
                ),
              ),
            )
          else if (_phase == FeedLoadPhase.empty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(top: AppSpacing.xl),
                child: Center(
                  child: Text(
                    l10n.latestEmpty,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            )
          else
            // Only while the first read is still running. Once it settles this
            // branch is unreachable, so a skeleton is never the final state.
            const SliverToBoxAdapter(child: CardsSkeleton()),
          SliverToBoxAdapter(
            child: SizedBox(
              height: FloatingNavBar.reservedHeight(context) + AppSpacing.md,
            ),
          ),
        ],
      ),
    );
  }

  /// One continuous list in feed order: no day headers and nothing sticky,
  /// so the newest episodes run together without lines between them. The
  /// date printed on each card is unchanged.
  List<Widget> _episodeSlivers(AppLocalizations l10n) {
    final List<LatestEpisode> items = <LatestEpisode>[
      for (final List<LatestEpisode> page in _controller.value.pages) ...page,
    ];
    // One known row height: the cover is the tallest part, and a generous
    // text allowance keeps a two-line title whole even at the largest app
    // font. Every row in the list has the same extent, so the scrollbar
    // never guesses.
    final DensityTokens density = DensityTokens.of(
      ref.watch(appSettingsProvider).density,
    );
    final double fontFactor = MediaQuery.textScalerOf(context).scale(16) / 16;
    final double rowExtent = math.max(
      density.coverHeight + density.rowVerticalPadding * 2,
      116 * fontFactor + density.rowVerticalPadding * 2 + 8,
    );
    final List<Widget> slivers = <Widget>[
      SliverFixedExtentList(
        itemExtent: rowExtent,
        delegate: SliverChildBuilderDelegate(
          (BuildContext context, int index) {
            _prefetchIfNear(index);
            final LatestEpisode item = items[index];
            // Each row paints into its own layer, so a cover fading in or a
            // pressed card never repaints the whole viewport.
            return RepaintBoundary(
              child: _card(
                context,
                item,
                index,
                key: ValueKey<String>('episode:${item.episodeRef.opaque}'),
              ),
            );
          },
          childCount: items.length,
          addAutomaticKeepAlives: false,
          addRepaintBoundaries: false,
        ),
      ),
    ];
    if (_controller.value.isLoading) {
      slivers.add(const SliverToBoxAdapter(child: PagingFooter()));
    } else if (_controller.value.error != null && items.isNotEmpty) {
      slivers.add(
        SliverToBoxAdapter(
          child: PagingErrorRow(
            message: l10n.errorUnexpected,
            retryLabel: l10n.retry,
            onRetry: _controller.fetchNextPage,
          ),
        ),
      );
    }
    return slivers;
  }

  /// The first load: the same hero and the same list shape, without touching
  /// the content scroll controller, so the two states can cross-fade.
  Widget _skeletonView(
    AsyncValue<PagedResult<AnimeSummary>> featured,
    AppLocalizations l10n,
    ColorScheme scheme,
  ) {
    return RefreshIndicator(
      onRefresh: _refresh,
      color: scheme.primary,
      backgroundColor: scheme.surface,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverSafeArea(
            top: true,
            bottom: false,
            sliver: SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(top: AppSpacing.xs),
                child: _hero(featured, l10n),
              ),
            ),
          ),
          // The same section header as the real list, so the page reads as
          // the feed it is about to become, and a pull here retries.
          SliverToBoxAdapter(
            child: SectionHeader(title: l10n.latestEpisodesSection),
          ),
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: CardsSkeleton(),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: FloatingNavBar.reservedHeight(context) + AppSpacing.xl,
            ),
          ),
        ],
      ),
    );
  }

  Widget _hero(
    AsyncValue<PagedResult<AnimeSummary>> featured,
    AppLocalizations l10n,
  ) {
    // The last titles stay up while a refresh reads again, so the hero never
    // blinks back to its skeleton and back.
    final PagedResult<AnimeSummary>? value = featured.value;
    if (value == null) {
      if (featured.hasError) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: AppErrorState(
            icon: PhosphorIconsRegular.wifiSlash,
            message: l10n.errorLoad,
            retryLabel: l10n.retry,
            onRetry: () => ref.invalidate(featuredBatchesProvider),
          ),
        );
      }
      return const _HeroSkeleton();
    }
    // A wider pool, rotated into a new set every two hours: the hero does not
    // change on every rebuild, and does not stay the same all day.
    final List<AnimeSummary> pool = value.items
        .take(_heroLimit * 3)
        .toList(growable: false);
    final List<AnimeSummary> items = rotate(
      pool,
      seed: timeBucketSeed(DateTime.now()),
    ).take(_heroLimit).toList(growable: false);
    if (items.isEmpty) return const SizedBox.shrink();
    return HeroCarousel(items: items, parallax: _offset);
  }

  Widget _card(
    BuildContext context,
    LatestEpisode item,
    int index, {
    Key? key,
  }) {
    final Widget card = AnimeListCard.episode(
      key: key,
      episode: item,
      pending: !_settled.contains(item.episodeRef.opaque),
      heroTag: item.episodeRef.opaque,
      onTap: () => showEpisodeActionSheet(context, item),
      onLongPress: () {
        unawaited(cardLongPressHaptic());
        unawaited(showLatestEpisodeActions(context, ref, item));
      },
    );
    final bool isNew = _entered.length < _animatedCards &&
        _entered.add(item.episodeRef.opaque);
    if (!isNew) return card;
    return card.animate().fadeIn(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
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

