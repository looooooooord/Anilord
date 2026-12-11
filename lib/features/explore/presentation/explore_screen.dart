import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:sliver_tools/sliver_tools.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/navigation/tab_scroll_hub.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/system/connectivity_provider.dart';
import 'package:anilord/core/utils/rotation.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/franchise/franchise_engine.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/motion.dart';
import 'package:anilord/core/widgets/anime_grid_card.dart';
import 'package:anilord/core/widgets/large_title_header.dart';
import 'package:anilord/core/widgets/skeleton_swap.dart';
import 'package:anilord/core/widgets/card_actions.dart';
import 'package:anilord/core/widgets/anime_list_card.dart';
import 'package:anilord/core/widgets/cards_skeleton.dart';
import 'package:anilord/core/widgets/feedback_states.dart';
import 'package:anilord/core/widgets/nav_bar_bottom_inset.dart';
import 'package:anilord/features/explore/data/recent_searches.dart';
import 'package:anilord/features/privacy/domain/incognito.dart';
import 'package:anilord/features/explore/domain/explore_request.dart';
import 'package:anilord/features/explore/domain/search_sections.dart';
import 'package:anilord/features/explore/presentation/widgets/empty_search_result.dart';
import 'package:anilord/features/explore/presentation/widgets/explore_search_field.dart';
import 'package:anilord/features/explore/presentation/widgets/filters_sheet.dart';
import 'package:anilord/features/explore/presentation/widgets/search_states.dart';

/// The Explore tab: a pinned search field over suggestions from every
/// catalogue, switching to results as soon as a query or a filter is set.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final GlobalKey<NestedScrollViewState> _nestedKey =
      GlobalKey<NestedScrollViewState>();
  final ValueNotifier<bool> _deep = ValueNotifier<bool>(false);
  ScrollTopHandle? _handle;

  Timer? _debounce;
  bool _prefetching = false;
  late final AnimationController _shuffle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  bool _shuffling = false;

  String _query = '';
  AnimeFilters _filters = const AnimeFilters();

  late final PagingController<int, AnimeSummary> _suggestions;
  bool _suggestionsMore = true;

  // Every launch shuffles the suggestions with a new seed, and the titles the
  // previous session opened with are moved behind the rest.
  late final int _launchSeed = DateTime.now().microsecondsSinceEpoch;
  Set<String> _recentSuggestions = <String>{};

  PagingController<int, AnimeSummary>? _results;
  String _resultsKey = '';
  bool _resultsMore = true;

  // Every result ever seen for the query on screen, and its franchise plan.
  // A late catalogue adds to the pool and re-reads the order, instead of
  // rebuilding the list from nothing.
  final List<AnimeSummary> _resultPool = <AnimeSummary>[];
  List<FranchiseGroup> _resultGroups = <FranchiseGroup>[];

  /// The shelf chosen by the filter chips, or null for every shelf.
  SearchSection? _sectionFilter;

  // The last answers of a query this session, so typing it again paints at
  // once and the network only refreshes what is already there.
  final Map<String, List<AnimeSummary>> _searchCache =
      <String, List<AnimeSummary>>{};
  final ScrollController _resultsScroll = ScrollController();
  bool _loadingMore = false;
  bool _searching = false;

  // The live batch stream of the query on screen; a newer query cancels it.
  StreamSubscription<PagedResult<AnimeSummary>>? _resultsBatch;
  StreamSubscription<PagedResult<AnimeSummary>>? _suggestionsBatch;

  @override
  void initState() {
    super.initState();
    _suggestions = PagingController<int, AnimeSummary>(
      getNextPageKey: (PagingState<int, AnimeSummary> state) {
        if (!_suggestionsMore) return null;
        return state.keys.isEmpty ? 0 : state.keys.last + 1;
      },
      fetchPage: _fetchSuggestions,
    );
    _recentSuggestions = <String>{
      ...?ref
          .read(sharedPreferencesProvider)
          .getStringList(StorageKeys.suggestionsHistory),
    };
    _searchFocus.addListener(_onFocusChanged);
    _resultsScroll.addListener(_onResultsScroll);
    _handle = ScrollTopHandle(scrollToTop: _scrollToTop, deep: _deep);
    ref.read(scrollTopHubProvider).register(AppTab.explore, _handle!);
    // A paged controller notifies its listeners, it does not rebuild the
    // screen: the search results and the suggestions only appeared after
    // leaving the tab and coming back. Both now rebuild on every change.
    _suggestions.addListener(_rebuild);
    _suggestions.fetchNextPage();
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeRequest());
  }

  /// Rebuilds so the recent searches appear as soon as the field is focused.
  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  /// Rebuilds for every page the suggestion or result controller reports.
  void _rebuild() {
    if (mounted) setState(() {});
  }

  void _takeRequest() {
    if (!mounted) return;
    final AnimeFilters? request = ref.read(exploreRequestProvider);
    if (request == null) return;
    ref.read(exploreRequestProvider.notifier).consume();
    _filters = request;
    _apply(_searchController.text);
  }

  /// Opens one random title from the effective catalogues, skipping the ones
  /// the last shuffles already showed.
  Future<void> _randomAnime() async {
    if (_shuffling) return;
    setState(() => _shuffling = true);
    unawaited(_shuffle.forward(from: 0));
    final prefs = ref.read(sharedPreferencesProvider);
    final Set<String> history = <String>{
      ...?prefs.getStringList(StorageKeys.randomHistory),
    };
    final AnimeSummary? picked = await ref
        .read(animeRepositoryProvider)
        .randomTitle(filters: _filters, exclude: history);
    if (!mounted) return;
    setState(() => _shuffling = false);
    if (picked == null) {
      AppToast.show(context, AppLocalizations.of(context).emptySearch);
      return;
    }
    await prefs.setStringList(StorageKeys.randomHistory, <String>[
      picked.ref.opaque,
      ...history.take(7),
    ]);
    if (!mounted) return;
    _openDetails(picked);
  }

  @override
  void dispose() {
    final ScrollTopHandle? handle = _handle;
    if (handle != null) {
      ref.read(scrollTopHubProvider).unregister(AppTab.explore, handle);
    }
    _deep.dispose();
    _debounce?.cancel();
    _shuffle.dispose();
    _resultsBatch?.cancel();
    _suggestionsBatch?.cancel();
    _suggestions.removeListener(_rebuild);
    _suggestions.dispose();
    _results?.dispose();
    _resultsScroll.removeListener(_onResultsScroll);
    _resultsScroll.dispose();
    _searchFocus.removeListener(_onFocusChanged);
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// True while the field is focused, empty and no filter is narrowing the
  /// results: the recent searches take the place of the suggestions.
  bool get _showRecents {
    return _searchFocus.hasFocus &&
        _searchController.text.trim().isEmpty &&
        !_filters.isActive;
  }

  void _runRecent(String query) {
    _searchController.text = query;
    _searchController.selection = TextSelection.collapsed(offset: query.length);
    _onSubmitted(query);
  }

  bool get _idle => _query.isEmpty && !_filters.isActive;

  int get _activeFilters {
    var count = _filters.genres.length;
    if (_filters.status != null) count++;
    if (_filters.type != null) count++;
    if (_filters.yearFrom != null || _filters.yearTo != null) count++;
    if (_filters.sort != AnimeSort.newest) count++;
    return count;
  }

  Future<List<AnimeSummary>> _fetchSuggestions(int pageKey) async {
    final AnimeRepository repository = ref.read(animeRepositoryProvider);
    if (pageKey == 0) {
      final Completer<List<AnimeSummary>> first =
          Completer<List<AnimeSummary>>();
      await _suggestionsBatch?.cancel();
      _suggestionsBatch = repository.featuredBatches().listen(
        (PagedResult<AnimeSummary> batch) {
          _suggestionsMore = batch.hasNextPage;
          if (first.isCompleted) {
            _appendBatch(_suggestions, batch.items);
          } else if (batch.items.isNotEmpty) {
            // The first catalogue that answers may be empty or failing; the
            // list waits for actual content instead of showing «لا توجد».
            first.complete(batch.items);
          }
        },
        onError: (Object error, StackTrace stack) {
          if (!first.isCompleted) first.completeError(error, stack);
        },
        onDone: () {
          if (!first.isCompleted) first.complete(const <AnimeSummary>[]);
        },
      );
      final List<AnimeSummary> items = await first.future;
      if (items.isEmpty) return items;
      final List<AnimeSummary> rotated = rotateAvoiding(
        items,
        seed: _launchSeed,
        recent: _recentSuggestions,
        keyOf: (AnimeSummary item) => item.ref.opaque,
      );
      unawaited(_rememberSuggestions(rotated));
      return rotated;
    }

    final Set<String> known = <String>{
      for (final List<AnimeSummary> page in _suggestions.value.pages)
        for (final AnimeSummary item in page) item.ref.opaque,
    };
    final PagedResult<AnimeSummary> next = await repository.nextFeatured();
    _suggestionsMore = next.hasNextPage;
    return <AnimeSummary>[
      for (final AnimeSummary item in next.items)
        if (!known.contains(item.ref.opaque)) item,
    ];
  }

  /// Keeps the titles this session opened with, so the next launch pushes
  /// them behind the rest of the pool.
  Future<void> _rememberSuggestions(List<AnimeSummary> items) async {
    await ref.read(sharedPreferencesProvider).setStringList(
      StorageKeys.suggestionsHistory,
      <String>[
        for (final AnimeSummary item in items.take(12)) item.ref.opaque,
      ],
    );
  }

  Future<List<AnimeSummary>> _fetchResults(
    int pageKey,
    String query,
    AnimeFilters filters,
  ) async {
    final AnimeRepository repository = ref.read(animeRepositoryProvider);
    final String key = '$query|${filters.toJson()}';
    if (pageKey == 0) {
      final Completer<List<AnimeSummary>> first =
          Completer<List<AnimeSummary>>();
      await _resultsBatch?.cancel();
      if (mounted) {
        setState(() {
          _searching = true;
        });
      }
      _resultsBatch = repository
          .searchBatches(query, filters)
          .listen(
            (PagedResult<AnimeSummary> batch) {
              if (key != _resultsKey) return;
              _resultsMore = batch.hasNextPage;
              final List<AnimeSummary> ranked = _ingestResults(
                batch.items,
                query,
                key,
              );
              if (ranked.isEmpty) return;
              if (first.isCompleted) {
                _applyRanked(ranked);
              } else {
                // The empty state waits until every catalogue finished: a fast
                // source that simply had no match must never mask the ones
                // still searching.
                first.complete(ranked);
              }
            },
            onError: (Object error, StackTrace stack) {
              if (!first.isCompleted) first.completeError(error, stack);
            },
            onDone: () {
              if (!first.isCompleted) first.complete(const <AnimeSummary>[]);
              if (mounted && key == _resultsKey) {
                setState(() => _searching = false);
              }
            },
          );
      return first.future;
    }

    final PagingController<int, AnimeSummary>? controller = _results;
    final Set<String> known = <String>{
      if (controller != null)
        for (final List<AnimeSummary> page in controller.value.pages)
          for (final AnimeSummary item in page) item.ref.opaque,
    };
    final PagedResult<AnimeSummary> next = await repository.nextSearch();
    _resultsMore = next.hasNextPage;
    final List<AnimeSummary> extra = <AnimeSummary>[
      for (final AnimeSummary item in next.items)
        if (!known.contains(item.ref.opaque)) item,
    ];
    if (extra.isNotEmpty) {
      final List<AnimeSummary> ranked = _ingestResults(extra, query, key);
      _applyRanked(ranked, appendOnly: true);
    }
    return const <AnimeSummary>[];
  }

  /// Adds a new answer to the pool and re-reads the franchise order.
  List<AnimeSummary> _ingestResults(
    List<AnimeSummary> items,
    String query,
    String key,
  ) {
    if (key != _resultsKey) return const <AnimeSummary>[];
    final Set<String> seen = <String>{
      for (final AnimeSummary item in _resultPool) item.ref.opaque,
    };
    for (final AnimeSummary item in items) {
      if (seen.add(item.ref.opaque)) _resultPool.add(item);
    }
    final FranchiseEngine engine = ref.read(animeRepositoryProvider).franchises;
    _resultGroups = engine.rank(_resultPool, query).groups;
    return <AnimeSummary>[
      for (final FranchiseGroup group in _resultGroups) ...group.all,
    ];
  }

  /// Writes the ranked pool into the list.
  ///
  /// While the reader is near the top the whole list takes the new order; a
  /// reader who has scrolled keeps what is under the finger and only gets the
  /// new cards at the end.
  void _applyRanked(
    List<AnimeSummary> ranked, {
    bool appendOnly = false,
  }) {
    final PagingController<int, AnimeSummary>? controller = _results;
    if (!mounted || controller == null) return;
    final List<AnimeSummary> current = <AnimeSummary>[
      for (final List<AnimeSummary> page in controller.value.pages) ...page,
    ];
    final Set<String> known = <String>{
      for (final AnimeSummary item in current) item.ref.opaque,
    };
    // Only the first answer sets the order. A later catalogue adds its cards
    // at the end, so nothing already under the reader's finger moves.
    final List<AnimeSummary> ordered = appendOnly || current.isNotEmpty
        ? <AnimeSummary>[
            ...current,
            for (final AnimeSummary item in ranked)
              if (!known.contains(item.ref.opaque)) item,
          ]
        : ranked;
    controller.value = PagingState<int, AnimeSummary>(
      pages: <List<AnimeSummary>>[ordered],
      keys: const <int>[0],
      hasNextPage: _resultsMore,
    );
    if (_resultsKey.isNotEmpty) {
      _searchCache[_resultsKey] = List<AnimeSummary>.of(ordered);
      if (_searchCache.length > 8) {
        _searchCache.remove(_searchCache.keys.first);
      }
    }
  }

  /// Asks for the next page when the reader passes 70% of the list.
  void _onResultsScroll() {
    if (!_resultsScroll.hasClients) return;
    final ScrollPosition position = _resultsScroll.position;
    if (_loadingMore || !_resultsMore) return;
    if (position.maxScrollExtent <= 0) return;
    if (position.pixels < position.maxScrollExtent * 0.7) return;
    _loadingMore = true;
    _results?.fetchNextPage();
    unawaited(
      Future<void>.delayed(
        const Duration(milliseconds: 600),
        () => _loadingMore = false,
      ),
    );
  }

  Future<void> _scrollToTop() async {
    final NestedScrollViewState? state = _nestedKey.currentState;
    if (state == null) return;
    final Duration duration = prefersReducedMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 600);
    final Curve curve = Curves.easeOutCubic;
    if (state.outerController.hasClients) {
      if (duration == Duration.zero) {
        state.outerController.jumpTo(0);
      } else {
        unawaited(
          state.outerController.animateTo(0, duration: duration, curve: curve),
        );
      }
    }
    if (state.innerController.hasClients) {
      if (duration == Duration.zero) {
        state.innerController.jumpTo(0);
      } else {
        await state.innerController.animateTo(
          0,
          duration: duration,
          curve: curve,
        );
      }
    }
  }

  /// The current inner list's depth, for the floating «back to top» button.
  bool _trackScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification.depth > 1) return false;
    final bool deep =
        notification.metrics.pixels >
        notification.metrics.viewportDimension * 1.5;
    if (_deep.value != deep) _deep.value = deep;
    return false;
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _apply(value));
  }

  void _onSubmitted(String value) {
    _debounce?.cancel();
    final String query = value.trim();
    if (query.isNotEmpty) {
      unawaited(ref.read(recentSearchesProvider.notifier).record(query));
    }
    _apply(value);
  }

  void _clear() {
    _debounce?.cancel();
    _searchController.clear();
    _apply('');
  }

  void _apply(String raw) {
    if (!mounted) return;

    final String query = raw.trim();
    final bool idle = query.isEmpty && !_filters.isActive;

    // One letter matches nearly everything and costs a request per keystroke;
    // a filter alone still searches.
    if (!idle && !_filters.isActive && query.runes.length < 2) {
      if (_query != query) setState(() => _query = query);
      return;
    }

    if (idle) {
      if (_query.isEmpty && _results == null) {
        setState(() => _query = query);
        return;
      }
      _disposeResults();
      setState(() => _query = query);
      return;
    }

    final String key = '$query|${_filters.toJson()}';
    if (key == _resultsKey && _results != null) {
      if (_query != query) setState(() => _query = query);
      return;
    }

    _disposeResults();
    final AnimeFilters filters = _filters;
    final PagingController<int, AnimeSummary> controller =
        PagingController<int, AnimeSummary>(
          getNextPageKey: (PagingState<int, AnimeSummary> state) {
            if (!_resultsMore) return null;
            return state.keys.isEmpty ? 0 : state.keys.last + 1;
          },
          fetchPage: (int pageKey) => _fetchResults(pageKey, query, filters),
        );
    controller.addListener(_rebuild);
    setState(() {
      _query = query;
      _resultsKey = key;
      _results = controller;
      _resultsMore = true;
    });
    // A query this session already answered paints before the network moves.
    final List<AnimeSummary>? saved = _searchCache[key];
    if (saved != null && saved.isNotEmpty) {
      _resultPool
        ..clear()
        ..addAll(saved);
      _ingestResults(const <AnimeSummary>[], query, key);
      controller.value = PagingState<int, AnimeSummary>(
        pages: <List<AnimeSummary>>[saved],
        keys: const <int>[0],
        hasNextPage: true,
      );
    }
    controller.fetchNextPage();
  }

  void _disposeResults() {
    _resultsBatch?.cancel();
    _resultsBatch = null;
    _resultPool.clear();
    _resultGroups = <FranchiseGroup>[];
    _sectionFilter = null;
    _results?.removeListener(_rebuild);
    _results?.dispose();
    _results = null;
    _resultsKey = '';
    _resultsMore = true;
  }

  /// Appends a later batch without moving anything already on screen.
  void _appendBatch(
    PagingController<int, AnimeSummary>? controller,
    List<AnimeSummary> items, {
    String? key,
  }) {
    if (!mounted || controller == null) return;
    if (key != null && key != _resultsKey) return;
    final PagingState<int, AnimeSummary> state = controller.value;
    final Set<String> seen = <String>{
      for (final List<AnimeSummary> page in state.pages)
        for (final AnimeSummary item in page) item.ref.opaque,
    };
    final List<AnimeSummary> extra = <AnimeSummary>[
      for (final AnimeSummary item in items)
        if (seen.add(item.ref.opaque)) item,
    ];
    if (extra.isEmpty) return;
    // A later catalogue answered before the page controller had stored the
    // first page: the batch becomes that page instead of being dropped.
    if (state.pages.isEmpty) {
      controller.value = PagingState<int, AnimeSummary>(
        pages: <List<AnimeSummary>>[extra],
        keys: const <int>[0],
        hasNextPage: key == null ? _suggestionsMore : _resultsMore,
      );
      return;
    }
    final List<List<AnimeSummary>> pages = state.pages
        .map(List<AnimeSummary>.of)
        .toList();
    pages[pages.length - 1] = <AnimeSummary>[...pages.last, ...extra];
    controller.value = PagingState<int, AnimeSummary>(
      pages: pages,
      keys: state.keys.toList(),
      hasNextPage: key == null ? _suggestionsMore : _resultsMore,
    );
  }

  void _retryResults() {
    final String query = _searchController.text.trim();
    _disposeResults();
    _apply(query);
  }

  void _setFilters(AnimeFilters filters) {
    setState(() => _filters = filters);
    _debounce?.cancel();
    _apply(_searchController.text);
  }

  Future<void> _openFilters() async {
    _searchFocus.unfocus();
    final AnimeFilters? chosen = await showFiltersSheet(
      context,
      filters: _filters,
    );
    if (chosen == null || !mounted) return;
    _setFilters(chosen);
  }

  void _openDetails(AnimeSummary item) {
    // Opening a result is a strong signal that the query was useful.
    final String query = _searchController.text.trim();
    if (query.isNotEmpty) {
      unawaited(ref.read(recentSearchesProvider.notifier).record(query));
    }
    context.push('/anime/${item.ref.opaque}', extra: item);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AnimeCardLayout layout = ref.watch(appSettingsProvider).cardLayout;
    final ContentGate gate = ref.watch(contentGateProvider);
    final List<String> hints = <String>[
      for (final List<AnimeSummary> page in _suggestions.value.pages)
        for (final AnimeSummary item in page)
          if (!gate.hidesSummary(item)) item.title,
    ].take(6).toList(growable: false);
    ref.listen<AnimeFilters?>(exploreRequestProvider, (
      AnimeFilters? previous,
      AnimeFilters? next,
    ) {
      if (next == null) return;
      ref.read(exploreRequestProvider.notifier).consume();
      _filters = next;
      _apply(_searchController.text);
    });

    return PopScope(
      canPop:
          !_searchFocus.hasFocus && _searchController.text.trim().isEmpty,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        _closeSearch();
      },
      child: Scaffold(
      body: NotificationListener<ScrollNotification>(
        onNotification: _trackScroll,
        child: NestedScrollView(
          key: _nestedKey,
          headerSliverBuilder: (BuildContext context, bool innerScrolled) =>
              <Widget>[
                LargeTitleHeader(
                  title: l10n.exploreTab,
                  actions: <Widget>[
                    RotationTransition(
                      turns: Tween<double>(begin: 0, end: 0.75).animate(
                        CurvedAnimation(
                          parent: _shuffle,
                          curve: Curves.easeInOutCubic,
                        ),
                      ),
                      child: IconButton(
                        onPressed: _shuffling ? null : _randomAnime,
                        tooltip: l10n.randomAnimeAction,
                        icon: const Icon(PhosphorIconsRegular.shuffle),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                  ],
                ),
                PinnedBar(
                  height: 60,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.xs,
                    ),
                    child: ExploreSearchField(
                      controller: _searchController,
                      focusNode: _searchFocus,
                      hint: l10n.searchHint,
                      clearTooltip: l10n.clearSearch,
                      filtersTooltip: _activeFilters > 0
                          ? l10n.filtersActive(_activeFilters)
                          : l10n.openFilters,
                      activeFilters: _activeFilters,
                      hints: hints,
                      onChanged: _onChanged,
                      onSubmitted: _onSubmitted,
                      onClear: _clear,
                      onOpenFilters: _openFilters,
                      cancelLabel: l10n.searchCancel,
                      expanded: _searchFocus.hasFocus,
                      searching: _searching,
                      onCancel: _closeSearch,
                    ),
                  ),
                ),
                if (_activeFilters > 0)
                  SliverToBoxAdapter(child: _activeFiltersRow(l10n)),
              ],
          body: NavBarBottomInset(
            child: AnimatedSwitcher(
              duration: motionDuration(context, AppDurations.normal),
              switchInCurve: AppCurves.standard,
              switchOutCurve: AppCurves.standard,
              child: _showRecents
                  ? KeyedSubtree(
                      key: const ValueKey<String>('recents'),
                      child: _searchStartView(l10n),
                    )
                  : _idle
                  ? KeyedSubtree(
                      key: const ValueKey<String>('suggestions'),
                      child: _suggestionsView(l10n, layout),
                    )
                  : KeyedSubtree(
                      key: const ValueKey<String>('results'),
                      child: _resultsView(l10n, layout),
                    ),
            ),
          ),
        ),
      ),
      ),
    );
  }

  /// The focused, empty search: recent queries only.
  Widget _searchStartView(AppLocalizations l10n) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<String> recent = ref.watch(recentSearchesProvider);
    final bool hideRecent = ref.watch(incognitoProvider);

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.xl),
      children: <Widget>[
        if (!hideRecent && recent.isNotEmpty) ...<Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.xs,
              0,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    l10n.recentSearchesTitle,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      ref.read(recentSearchesProvider.notifier).clear(),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: AppSpacing.sm,
                    ),
                    textStyle: theme.textTheme.labelMedium,
                    foregroundColor: scheme.onSurfaceVariant,
                  ),
                  child: Text(l10n.clearAllSearches),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              0,
            ),
            child: Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: <Widget>[
                for (final String query in recent)
                  InputChip(
                    label: Text(
                      query,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: () => _runRecent(query),
                    onDeleted: () =>
                        ref.read(recentSearchesProvider.notifier).remove(query),
                    deleteIcon: const Icon(
                      PhosphorIconsRegular.x,
                      size: 14,
                    ),
                    deleteIconColor: scheme.onSurfaceVariant,
                    backgroundColor: scheme.surfaceContainerHighest,
                    side: BorderSide(
                      color: scheme.onSurface.withValues(alpha: 0.06),
                    ),
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadii.pillShape,
                    ),
                    labelStyle: theme.textTheme.labelMedium,
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }


  Widget _suggestionsView(AppLocalizations l10n, AnimeCardLayout layout) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: Text(
            l10n.suggestionsTitle,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: _dismissKeyboard(
            _swap(
              _suggestions,
              layout == AnimeCardLayout.grid
                  ? _suggestionsGrid(l10n)
                  : PagedListView<int, AnimeSummary>(
                      state: _suggestions.value,
                      fetchNextPage: _suggestions.fetchNextPage,
                      padding: EdgeInsets.zero,
                      builderDelegate: PagedChildBuilderDelegate<AnimeSummary>(
                        itemBuilder:
                            (
                              BuildContext context,
                              AnimeSummary item,
                              int index,
                            ) => _suggestionCard(item, index),
                        firstPageErrorIndicatorBuilder:
                            (BuildContext context, Object error) =>
                                AppErrorState(
                                  icon: PhosphorIconsRegular.wifiSlash,
                                  message: l10n.errorLoad,
                                  retryLabel: l10n.retry,
                                  onRetry: _suggestions.refresh,
                                ),
                        noItemsFoundIndicatorBuilder:
                            (BuildContext context) => AppEmptyState(
                              icon: PhosphorIconsRegular.sparkle,
                              message: l10n.emptySuggestions,
                            ),
                        newPageProgressIndicatorBuilder:
                            (BuildContext context) => const PagingFooter(),
                        newPageErrorIndicatorBuilder:
                            (BuildContext context, Object error) =>
                                PagingErrorRow(
                                  message: l10n.errorUnexpected,
                                  retryLabel: l10n.retry,
                                  onRetry: _suggestions.fetchNextPage,
                                ),
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _suggestionCard(AnimeSummary item, int index) {
    final int loaded = _suggestions.value.pages.fold<int>(
      0,
      (int sum, List<AnimeSummary> page) => sum + page.length,
    );
    return Column(
      children: [
        AnimeListCard.anime(
          anime: item,
          onTap: () => _openDetails(item),
          onLongPress: () {
            unawaited(cardLongPressHaptic());
            unawaited(showAnimeCardActions(context, ref, item));
          },
        ),
        if (index != loaded - 1) const AppCardDivider(),
      ],
    );
  }

  EdgeInsetsDirectional get _gridPadding =>
      const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.lg,
      );

  /// Asks for the next page a few cards before the end.
  void _prefetchNear(
    PagingController<int, AnimeSummary> controller,
    int index,
  ) {
    final PagingState<int, AnimeSummary> state = controller.value;
    final int total = state.pages.fold<int>(
      0,
      (int sum, List<AnimeSummary> page) => sum + page.length,
    );
    if (index < total - 3 || !state.hasNextPage || _prefetching) return;
    _prefetching = true;
    controller.fetchNextPage();
    unawaited(
      Future<void>.delayed(
        const Duration(seconds: 2),
        () => _prefetching = false,
      ),
    );
  }

  Widget _suggestionsGrid(AppLocalizations l10n) {
    return PagedGridView<int, AnimeSummary>(
      state: _suggestions.value,
      fetchNextPage: _suggestions.fetchNextPage,
      padding: _gridPadding,
      gridDelegate: animeGridDelegateFor(context),
      builderDelegate: PagedChildBuilderDelegate<AnimeSummary>(
        itemBuilder: (BuildContext context, AnimeSummary item, int index) {
          _prefetchNear(_suggestions, index);
          return AnimeGridCard(
            anime: item,
            onTap: () => _openDetails(item),
            onLongPress: () {
              unawaited(cardLongPressHaptic());
              unawaited(showAnimeCardActions(context, ref, item));
            },
          );
        },
        firstPageProgressIndicatorBuilder: (BuildContext context) =>
            const CardsSkeleton(),
        firstPageErrorIndicatorBuilder: (BuildContext context, Object error) =>
            AppErrorState(
              icon: PhosphorIconsRegular.wifiSlash,
              message: l10n.errorLoad,
              retryLabel: l10n.retry,
              onRetry: _suggestions.refresh,
            ),
        noItemsFoundIndicatorBuilder: (BuildContext context) => AppEmptyState(
          icon: PhosphorIconsRegular.sparkle,
          message: l10n.emptySuggestions,
        ),
        newPageProgressIndicatorBuilder: (BuildContext context) =>
            const PagingFooter(),
        newPageErrorIndicatorBuilder: (BuildContext context, Object error) =>
            PagingErrorRow(
              message: l10n.errorUnexpected,
              retryLabel: l10n.retry,
              onRetry: _suggestions.fetchNextPage,
            ),
      ),
    );
  }

  Widget _resultsGrid(
    AppLocalizations l10n,
    PagingController<int, AnimeSummary> results,
  ) {
    return PagedGridView<int, AnimeSummary>(
      key: ValueKey<String>('$_resultsKey-grid'),
      state: results.value,
      fetchNextPage: results.fetchNextPage,
      padding: _gridPadding,
      gridDelegate: animeGridDelegateFor(context),
      builderDelegate: PagedChildBuilderDelegate<AnimeSummary>(
        itemBuilder: (BuildContext context, AnimeSummary item, int index) {
          _prefetchNear(results, index);
          return AnimeGridCard(
            anime: item,
            highlightQuery: _query,
            onTap: () => _openDetails(item),
            onLongPress: () {
              unawaited(cardLongPressHaptic());
              unawaited(showAnimeCardActions(context, ref, item));
            },
          );
        },
        firstPageProgressIndicatorBuilder: (BuildContext context) =>
            const CardsSkeleton(),
        firstPageErrorIndicatorBuilder: (BuildContext context, Object error) =>
            AppErrorState(
              icon: PhosphorIconsRegular.wifiSlash,
              message: l10n.errorLoad,
              retryLabel: l10n.retry,
              onRetry: _retryResults,
            ),
        noItemsFoundIndicatorBuilder: (BuildContext context) =>
            EmptySearchResult(onQuery: _runRecent),
        newPageProgressIndicatorBuilder: (BuildContext context) =>
            const PagingFooter(),
        newPageErrorIndicatorBuilder: (BuildContext context, Object error) =>
            PagingErrorRow(
              message: l10n.errorUnexpected,
              retryLabel: l10n.retry,
              onRetry: results.fetchNextPage,
            ),
      ),
    );
  }

  Widget _resultsView(AppLocalizations l10n, AnimeCardLayout layout) {
    final PagingController<int, AnimeSummary>? results = _results;
    if (results == null) return const SizedBox.shrink();

    final Widget body = layout == AnimeCardLayout.grid
        ? _resultsGrid(l10n, results)
        : _resultsList(l10n);

    return _dismissKeyboard(_swap(results, body));
  }

  /// The results: the best match first, then each franchise with a pinned
  /// title and a count. A late catalogue only adds rows; the row under the
  /// reader never moves.
  Widget _resultsList(AppLocalizations l10n) {
    final List<AnimeSummary> flat = <AnimeSummary>[
      for (final FranchiseGroup group in _resultGroups) ...group.all,
    ];
    if (flat.isEmpty) {
      if (ref.watch(offlineProvider) && !_searching) {
        return OfflineState(l10n: l10n, onRetry: _retryResults);
      }
      if (!_searching) {
        return EmptySearchResult(
          onQuery: _runRecent,
          onClearFilters: _filters.isActive
              ? () => _setFilters(const AnimeFilters())
              : null,
        );
      }
      return ListView(
        controller: _resultsScroll,
        padding: EdgeInsets.zero,
        children: const <Widget>[CardsSkeleton()],
      );
    }
    final bool offline = ref.watch(offlineProvider);
    final AnimeSummary? top = _topMatch();
    final List<AnimeSummary> ordered = <AnimeSummary>[
      for (final FranchiseGroup group in _resultGroups) ...group.all,
    ];
    final List<SearchSectionResult> sections = groupSearchResults(
      ordered,
      only: _sectionFilter,
    );
    // A chip only exists while its shelf has cards, so this can only happen
    // after a refresh emptied it. The reader gets the whole list back instead
    // of a blank page.
    final List<SearchSectionResult> shownSections = sections.isEmpty
        ? groupSearchResults(ordered)
        : sections;
    final AnimeSummary? shownTop =
        top != null &&
            (_sectionFilter == null || searchSectionOf(top) == _sectionFilter)
        ? top
        : null;
    final List<Widget> slivers = <Widget>[
      if (offline)
        SliverToBoxAdapter(
          child: OfflineStrip(
            message: l10n.offlineShowingSaved,
            onRetry: _retryResults,
          ),
        ),
      if (shownTop != null)
        SliverToBoxAdapter(
          child: TopResultCard(
            anime: shownTop,
            l10n: l10n,
            onTap: () => _openDetails(shownTop),
          ),
        ),
      if (shownSections.length > 1)
        SliverToBoxAdapter(
          child: _sectionChips(l10n, groupSearchResults(ordered)),
        ),
    ];

    if (shownSections.isEmpty) {
      slivers.add(_resultSliver(flat, shownTop));
    } else {
      slivers.add(
        MultiSliver(
          children: <Widget>[
            for (final SearchSectionResult section in shownSections)
              ..._sectionSlivers(section, l10n, shownTop),
          ],
        ),
      );
    }

    return CustomScrollView(
      controller: _resultsScroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: <Widget>[
        ...slivers,
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xl)),
      ],
    );
  }

  /// The filter chips: every shelf in the order it appears.
  Widget _sectionChips(
    AppLocalizations l10n,
    List<SearchSectionResult> sections,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        children: <Widget>[
          _sectionChip(l10n.filterAll, null, theme, scheme),
          for (final SearchSectionResult section in sections)
            _sectionChip(
              _sectionLabel(l10n, section.section),
              section.section,
              theme,
              scheme,
            ),
        ],
      ),
    );
  }

  Widget _sectionChip(
    String label,
    SearchSection? section,
    ThemeData theme,
    ColorScheme scheme,
  ) {
    final bool selected = _sectionFilter == section;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
      child: ChoiceChip(
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) {
          if (_sectionFilter == section) return;
          setState(() => _sectionFilter = section);
          if (_resultsScroll.hasClients) _resultsScroll.jumpTo(0);
        },
        backgroundColor: scheme.surfaceContainerHighest,
        selectedColor: scheme.primary.withValues(alpha: 0.18),
        side: BorderSide(
          color: selected
              ? scheme.primary.withValues(alpha: 0.5)
              : scheme.onSurface.withValues(alpha: 0.06),
        ),
        labelStyle: theme.textTheme.labelMedium?.copyWith(
          color: selected ? scheme.primary : scheme.onSurfaceVariant,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        ),
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  String _sectionLabel(AppLocalizations l10n, SearchSection section) {
    return switch (section) {
      SearchSection.series => l10n.searchGroupSeasons,
      SearchSection.movies => l10n.searchGroupMovies,
      SearchSection.specials => l10n.searchGroupSpecials,
      SearchSection.dubbed => l10n.searchGroupDubbed,
    };
  }

  List<Widget> _sectionSlivers(
    SearchSectionResult section,
    AppLocalizations l10n,
    AnimeSummary? top,
  ) {
    final List<AnimeSummary> items = <AnimeSummary>[
      for (final AnimeSummary item in section.items)
        if (item.ref != top?.ref) item,
    ];
    if (items.isEmpty) return const <Widget>[];
    if (section.items.length < 2) {
      return <Widget>[_resultSliver(items, null)];
    }
    return <Widget>[
      SliverMainAxisGroup(
        slivers: <Widget>[
          PinnedHeaderSliver(
            child: ResultsGroupHeader(
              label: _sectionLabel(l10n, section.section),
              count: items.length,
            ),
          ),
          _resultSliver(items, null),
        ],
      ),
    ];
  }

  Widget _resultSliver(List<AnimeSummary> items, AnimeSummary? skip) {
    final List<AnimeSummary> shown = <AnimeSummary>[
      for (final AnimeSummary item in items)
        if (item.ref != skip?.ref) item,
    ];
    if (shown.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (BuildContext context, int index) {
          final AnimeSummary item = shown[index];
          return Column(
            children: <Widget>[
              AnimeListCard.anime(
                anime: item,
                highlightQuery: _query,
                onTap: () => _openDetails(item),
                onLongPress: () {
                  unawaited(cardLongPressHaptic());
                  unawaited(showAnimeCardActions(context, ref, item));
                },
              ),
              if (index != shown.length - 1) const AppCardDivider(),
            ],
          );
        },
        childCount: shown.length,
        addAutomaticKeepAlives: false,
      ),
    );
  }

  /// The one result that is worth a large card: the query names its franchise
  /// and not just one word of it.
  AnimeSummary? _topMatch() {
    if (_resultGroups.isEmpty) return null;
    final FranchiseGroup first = _resultGroups.first;
    if (first.tier != 0 || first.all.isEmpty) return null;
    if (_query.trim().runes.length < 3) return null;
    return first.all.first;
  }

  /// Leaves the focused search: the field empties and the suggestions return.
  void _closeSearch() {
    _debounce?.cancel();
    _searchFocus.unfocus();
    _searchController.clear();
    _disposeResults();
    setState(() => _query = '');
  }


  Widget _swap(
    PagingController<int, AnimeSummary> controller,
    Widget child,
  ) {
    return SkeletonSwap(
      loading: controller.value.pages.isEmpty && controller.value.error == null,
      skeleton: ListView(
        padding: EdgeInsets.zero,
        children: const <Widget>[CardsSkeleton()],
      ),
      child: child,
    );
  }

  Widget _dismissKeyboard(Widget child) {
    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification notification) {
        // Only a real focus change is worth a rebuild; this runs on every
        // scroll frame while the field is open.
        if (notification is ScrollUpdateNotification &&
            _searchFocus.hasFocus) {
          _searchFocus.unfocus();
        }
        return false;
      },
      child: child,
    );
  }

  Widget _activeFiltersRow(AppLocalizations l10n) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    InputChip chip(String label, VoidCallback onDeleted) => InputChip(
      label: Text(label),
      onDeleted: onDeleted,
      deleteIconColor: scheme.onSurfaceVariant,
      backgroundColor: scheme.surfaceContainerHighest,
      side: BorderSide.none,
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.pillShape),
      visualDensity: VisualDensity.compact,
      labelStyle: theme.textTheme.labelSmall?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
      labelPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
    );

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        children: [
          for (final String genre in _filters.genres)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
              child: chip(genre, () {
                _setFilters(
                  _filters.copyWith(
                    genres: <String>[..._filters.genres]..remove(genre),
                  ),
                );
              }),
            ),
          if (_filters.status != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
              child: chip(
                _statusLabel(l10n, _filters.status!),
                () => _setFilters(_filters.copyWith(clearStatus: true)),
              ),
            ),
          if (_filters.type != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
              child: chip(
                _typeLabel(l10n, _filters.type!),
                () => _setFilters(_filters.copyWith(clearType: true)),
              ),
            ),
          if (_filters.yearFrom != null || _filters.yearTo != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
              child: chip(
                '${_filters.yearFrom ?? 1980} – '
                '${_filters.yearTo ?? DateTime.now().year}',
                () => _setFilters(_filters.copyWith(clearYears: true)),
              ),
            ),
          if (_filters.sort != AnimeSort.newest)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
              child: chip(
                _sortLabel(l10n, _filters.sort),
                () => _setFilters(_filters.copyWith(sort: AnimeSort.newest)),
              ),
            ),
          ActionChip(
            onPressed: () => _setFilters(const AnimeFilters()),
            label: Text(l10n.clearAll),
            backgroundColor: Colors.transparent,
            side: BorderSide(color: scheme.outlineVariant),
            shape: const RoundedRectangleBorder(
              borderRadius: AppRadii.pillShape,
            ),
            visualDensity: VisualDensity.compact,
            labelStyle: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  static String _statusLabel(AppLocalizations l10n, AnimeStatus status) =>
      switch (status) {
        AnimeStatus.ongoing => l10n.statusOngoing,
        AnimeStatus.completed => l10n.statusCompleted,
        AnimeStatus.upcoming => l10n.statusUpcoming,
        AnimeStatus.paused => l10n.statusPaused,
        AnimeStatus.unknown => l10n.filterAll,
      };

  static String _typeLabel(AppLocalizations l10n, AnimeType type) =>
      switch (type) {
        AnimeType.tv => l10n.typeTv,
        AnimeType.movie => l10n.typeMovie,
        AnimeType.ova => l10n.typeOva,
        AnimeType.ona => l10n.typeOna,
        AnimeType.special => l10n.typeSpecial,
        AnimeType.unknown => l10n.filterAll,
      };

  static String _sortLabel(AppLocalizations l10n, AnimeSort sort) =>
      switch (sort) {
        AnimeSort.newest => l10n.sortNewest,
        AnimeSort.topRated => l10n.sortTopRated,
        AnimeSort.alphabetical => l10n.sortAlphabetical,
      };
}
