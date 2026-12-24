import 'dart:async';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/navigation/focus_policy.dart';
import 'package:anilord/core/navigation/navigation_guard.dart';
import 'package:anilord/core/search/search_vocabulary.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/anime_source.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/sources/support/title_normalization.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/utils/rotation.dart';
import 'package:anilord/core/widgets/anime_grid_card.dart';
import 'package:anilord/core/widgets/anime_list_card.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/core/widgets/card_actions.dart';
import 'package:anilord/core/widgets/cards_skeleton.dart';
import 'package:anilord/core/widgets/dock_inset.dart';
import 'package:anilord/core/widgets/feedback_states.dart';
import 'package:anilord/features/explore/data/recent_searches.dart';
import 'package:anilord/features/explore/domain/explore_request.dart';
import 'package:anilord/features/explore/domain/search_state.dart';
import 'package:anilord/features/explore/presentation/widgets/explore_search_field.dart';
import 'package:anilord/features/explore/presentation/widgets/filters_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';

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

  late SearchVocabulary _vocab;
  String? _didYouMean;
  int? _didYouMeanGeneration;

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

  // The suggestion shuffle is stable for the session and the day: the same
  // seed all day, a new one tomorrow, or earlier on pull-to-refresh.
  late final int _launchSeed = timeBucketSeed(
    DateTime.now(),
    bucket: const Duration(days: 1),
  );
  Set<String> _recentSuggestions = <String>{};

  // Explicit search states; a newer query cancels the old stream and timeout.
  final SearchStateMachine _search = SearchStateMachine();
  StreamSubscription<SearchSourceEvent>? _searchEvents;
  Timer? _searchTimeout;
  String _searchKey = '';
  StreamSubscription<PagedResult<AnimeSummary>>? _suggestionsBatch;
  int _suggestTagId = 0;
  int _searchTagGen = 0;
  String _suggestTag = '';

  @override
  void initState() {
    super.initState();
    _suggestTagId = DateTime.now().microsecondsSinceEpoch;
    _suggestions = PagingController<int, AnimeSummary>(
      getNextPageKey: (PagingState<int, AnimeSummary> state) {
        if (!_suggestionsMore) return null;
        return state.keys.isEmpty ? 0 : state.keys.last + 1;
      },
      fetchPage: _fetchSuggestions,
    );
    final String profile = ref.read(contentGateProvider).hidesAdult
        ? 'safe'
        : 'adult';
    _vocab = SearchVocabulary(ref.read(sharedPreferencesProvider), profile);
    _vocab.load();
    _recentSuggestions = <String>{
      ...?ref
          .read(sharedPreferencesProvider)
          .getStringList(StorageKeys.suggestionsHistory),
    };
    _searchFocus.addListener(_onFocusChanged);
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
    _debounce?.cancel();
    _shuffle.dispose();
    final String searchTag = _searchKey;
    if (searchTag.isNotEmpty) _searchEvents?.cancel();
    _searchEvents?.cancel();
    _searchTimeout?.cancel();
    _suggestionsBatch?.cancel();
    try {
      final AnimeRepository repository = ref.read(animeRepositoryProvider);
      if (searchTag.isNotEmpty) repository.cancelSearchTag(searchTag);
      if (_suggestTag.isNotEmpty) repository.cancelTag(_suggestTag);
    } on Object {
      // The repository may already be gone during dispose.
    }
    _suggestions.removeListener(_rebuild);
    _suggestions.dispose();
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
      if (_suggestTag.isNotEmpty) repository.cancelTag(_suggestTag);
      _suggestTag = 'explore:suggest:$_suggestTagId:${++_searchTagGen}';
      await _suggestionsBatch?.cancel();
      _suggestionsBatch = repository
          .featuredBatches(cancelTag: _suggestTag)
          .listen(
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
    final PagedResult<AnimeSummary> next = await repository.nextFeatured(
      cancelTag: _suggestTag,
    );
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
      <String>[for (final AnimeSummary item in items.take(12)) item.ref.opaque],
    );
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
    // The search action key ends the typing session: the keyboard closes and
    // stays closed when the person moves on.
    _searchFocus.unfocus();
    AppFocusPolicy.dismissKeyboard();
  }

  void _clear() {
    _debounce?.cancel();
    _searchController.clear();
    _apply('');
  }

  void _runDidYouMean(String title) {
    _searchController.text = title;
    _searchController.selection = TextSelection.collapsed(offset: title.length);
    _onSubmitted(title);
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
      if (_query.isEmpty && _search.state.phase == SearchPhase.idle) {
        setState(() => _query = query);
        return;
      }
      _cancelSearch();
      setState(() => _query = query);
      return;
    }

    final String key = '$query|${_filters.toJson()}';
    if (key == _searchKey && !_search.state.isFinished) {
      if (_query != query) setState(() => _query = query);
      return;
    }

    _cancelSearch();
    final AnimeFilters filters = _filters;
    final AnimeRepository repository = ref.read(animeRepositoryProvider);
    final List<String> sources = <String>[
      for (final AnimeSource source in repository.sources) source.id,
    ];
    final SearchState initial = _search.begin(query: query, sources: sources);
    _didYouMean = _vocab.suggest(query);
    _didYouMeanGeneration = initial.generation;
    _searchKey = key;
    final List<AnimeSummary>? cached = repository.cachedSearch(query, filters);
    if (cached != null && cached.isNotEmpty) {
      _search.seedCached(initial.generation, cached);
    }
    setState(() => _query = query);
    _listenSearch(query, filters, initial.generation);
  }

  void _listenSearch(String query, AnimeFilters filters, int generation) {
    final AnimeRepository repository = ref.read(animeRepositoryProvider);
    _searchEvents = repository
        .searchEvents(query, filters, cancelTag: _searchKey)
        .listen(
          (SearchSourceEvent event) {
            if (!mounted) return;
            if (event.failed) {
              _search.sourceFailed(generation, event.sourceId);
            } else {
              _search.sourceResult(generation, event.sourceId, event.items);
              _vocab.addTitles(event.items.map((AnimeSummary a) => a.title));
              if (event.items.isNotEmpty) {
                final double top = titleSimilarity(
                  query,
                  event.items.first.title,
                );
                if (top >= 0.92) _didYouMean = null;
              }
            }
            setState(() {});
          },
          onError: (Object error, StackTrace stack) {
            if (!mounted) return;
            _search.timeout(generation);
            setState(() {});
          },
          onDone: () {
            if (!mounted) return;
            _search.timeout(generation);
            _searchTimeout?.cancel();
            setState(() {});
          },
        );
    _searchTimeout?.cancel();
    _searchTimeout = Timer(const Duration(seconds: 8), () {
      if (!mounted) return;
      _search.timeout(generation);
      setState(() {});
    });
  }

  void _cancelSearch() {
    final String tag = _searchKey;
    _searchEvents?.cancel();
    _searchEvents = null;
    _searchTimeout?.cancel();
    _searchTimeout = null;
    if (tag.isNotEmpty) {
      ref.read(animeRepositoryProvider).cancelSearchTag(tag);
    }
    _search.cancel();
    _searchKey = '';
  }

  /// Appends a later batch without moving anything already on screen.
  void _appendBatch(
    PagingController<int, AnimeSummary>? controller,
    List<AnimeSummary> items,
  ) {
    if (!mounted || controller == null) return;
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
        hasNextPage: _suggestionsMore,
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
      hasNextPage: _suggestionsMore,
    );
  }

  void _retryResults() {
    final String query = _searchController.text.trim();
    _cancelSearch();
    _apply(query);
  }

  void _setFilters(AnimeFilters filters) {
    setState(() => _filters = filters);
    _debounce?.cancel();
    _apply(_searchController.text);
  }

  Future<void> _openFilters() async {
    AppFocusPolicy.dismissKeyboard();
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
    AppNavigation.pushOnce(context, '/anime/${item.ref.opaque}', extra: item);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AnimeCardLayout layout = ref.watch(appSettingsProvider).cardLayout;
    ref.listen<AnimeFilters?>(exploreRequestProvider, (
      AnimeFilters? previous,
      AnimeFilters? next,
    ) {
      if (next == null) return;
      ref.read(exploreRequestProvider.notifier).consume();
      _filters = next;
      _apply(_searchController.text);
    });

    // A content-type or +18 change rebuilds the repository: refill the
    // suggestions from the newly enabled catalogues and rerun an active search.
    ref.listen<AnimeRepository>(animeRepositoryProvider, (
      AnimeRepository? previous,
      AnimeRepository next,
    ) {
      if (identical(previous, next)) return;
      _cancelSearch();
      _suggestions.refresh();
      if (_query.isNotEmpty || _filters.isActive) {
        _apply(_searchController.text);
      }
    });

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: KeyboardDismissOnTap(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  0,
                ),
                child: Text(
                  l10n.exploreTab,
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.xs,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: ExploreSearchField(
                        controller: _searchController,
                        focusNode: _searchFocus,
                        hint: l10n.searchHint,
                        clearTooltip: l10n.clearSearch,
                        filtersTooltip: _activeFilters > 0
                            ? l10n.filtersActive(_activeFilters)
                            : l10n.openFilters,
                        activeFilters: _activeFilters,
                        onChanged: _onChanged,
                        onSubmitted: _onSubmitted,
                        onClear: _clear,
                        onOpenFilters: _openFilters,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xxs),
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
                        icon: const Icon(AppIcons.shuffle),
                      ),
                    ),
                  ],
                ),
              ),
              if (_activeFilters > 0) _activeFiltersRow(l10n),
              Expanded(
                child: AnimatedSwitcher(
                  duration: AppDurations.normal,
                  switchInCurve: AppCurves.standard,
                  switchOutCurve: AppCurves.standard,
                  child: _showRecents
                      ? KeyedSubtree(
                          key: const ValueKey<String>('recents'),
                          child: _recentSearchesView(l10n),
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _recentSearchesView(AppLocalizations l10n) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<String> recent = ref.watch(recentSearchesProvider);
    if (recent.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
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
        Expanded(
          child: DockInsetBuilder(
            extra: AppSpacing.lg,
            builder: (BuildContext context, double bottom) => ListView.builder(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsetsDirectional.only(bottom: bottom),
              itemCount: recent.length,
              itemBuilder: (BuildContext context, int index) {
                final String query = recent[index];
                return ListTile(
                  onTap: () => _runRecent(query),
                  contentPadding: const EdgeInsetsDirectional.fromSTEB(
                    AppSpacing.md,
                    0,
                    AppSpacing.xs,
                    0,
                  ),
                  leading: Icon(
                    AppIcons.clockCounterClockwise,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: Text(
                    query,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                  trailing: IconButton(
                    onPressed: () =>
                        ref.read(recentSearchesProvider.notifier).remove(query),
                    tooltip: l10n.removeSearchAction,
                    icon: Icon(
                      AppIcons.x,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _suggestionsView(AppLocalizations l10n, AnimeCardLayout layout) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: Text(
            l10n.suggestionsTitle,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(
          child: _dismissKeyboard(
            DockInsetBuilder(
              extra: AppSpacing.lg,
              builder: (BuildContext context, double bottom) =>
                  layout == AnimeCardLayout.grid
                  ? _suggestionsGrid(l10n, bottom)
                  : PagedListView<int, AnimeSummary>(
                      state: _suggestions.value,
                      fetchNextPage: _suggestions.fetchNextPage,
                      padding: EdgeInsetsDirectional.only(bottom: bottom),
                      builderDelegate: PagedChildBuilderDelegate<AnimeSummary>(
                        itemBuilder: (
                          BuildContext context,
                          AnimeSummary item,
                          int index,
                        ) => _suggestionCard(item, index),
                        firstPageProgressIndicatorBuilder: (
                          BuildContext context,
                        ) => const CardsSkeleton(),
                        firstPageErrorIndicatorBuilder:
                            (BuildContext context, Object error) =>
                                AppErrorState(
                                  icon: AppIcons.wifiSlash,
                                  message: l10n.errorLoad,
                                  retryLabel: l10n.retry,
                                  onRetry: _suggestions.refresh,
                                ),
                        noItemsFoundIndicatorBuilder: (BuildContext context) =>
                            AppEmptyState(
                              icon: AppIcons.sparkle,
                              message: l10n.emptySuggestions,
                            ),
                        newPageProgressIndicatorBuilder: (
                          BuildContext context,
                        ) => const PagingFooter(),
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

  EdgeInsetsDirectional _gridPaddingFor(double bottom) =>
      EdgeInsetsDirectional.fromSTEB(AppSpacing.md, 0, AppSpacing.md, bottom);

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

  Widget _suggestionsGrid(AppLocalizations l10n, double bottom) {
    return PagedGridView<int, AnimeSummary>(
      state: _suggestions.value,
      fetchNextPage: _suggestions.fetchNextPage,
      padding: _gridPaddingFor(bottom),
      gridDelegate: animeGridDelegate,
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
              icon: AppIcons.wifiSlash,
              message: l10n.errorLoad,
              retryLabel: l10n.retry,
              onRetry: _suggestions.refresh,
            ),
        noItemsFoundIndicatorBuilder: (BuildContext context) => AppEmptyState(
          icon: AppIcons.sparkle,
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

  /// The explicit search state decides what is shown: skeleton while any
  /// source is still pending with no items, error when every source failed,
  /// «لا توجد نتائج» only after every source finished with an empty merge.
  Widget _resultsBody(
    AppLocalizations l10n,
    SearchState state,
    Widget Function(List<AnimeSummary> items) builder,
  ) {
    if (state.items.isEmpty) {
      switch (state.phase) {
        case SearchPhase.idle:
        case SearchPhase.loading:
        case SearchPhase.partial:
          return const CardsSkeleton();
        case SearchPhase.empty:
          if (_didYouMean != null &&
              _didYouMeanGeneration == state.generation) {
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                TextButton(
                  onPressed: () => _runDidYouMean(_didYouMean!),
                  child: Text('هل تقصد: $_didYouMean؟'),
                ),
              ],
            );
          }
          return AppEmptyState(
            icon: AppIcons.magnifyingGlass,
            message: l10n.emptySearch,
          );
        case SearchPhase.error:
          return AppErrorState(
            icon: AppIcons.wifiSlash,
            message: l10n.errorLoad,
            retryLabel: l10n.retry,
            onRetry: _retryResults,
          );
        case SearchPhase.results:
          return const SizedBox.shrink();
      }
    }
    return Column(
      children: [
        if (_didYouMean != null && _didYouMeanGeneration == state.generation)
          Padding(
            padding: const EdgeInsetsDirectional.all(AppSpacing.sm),
            child: TextButton(
              onPressed: () => _runDidYouMean(_didYouMean!),
              child: Text('هل تقصد: $_didYouMean؟'),
            ),
          ),
        Expanded(child: builder(state.items)),
        if (state.isPending) const LinearProgressIndicator(minHeight: 2),
      ],
    );
  }

  Widget _resultsView(AppLocalizations l10n, AnimeCardLayout layout) {
    final SearchState state = _search.state;
    return _dismissKeyboard(
      KeyedSubtree(
        key: ValueKey<String>('results-${state.generation}'),
        child: _resultsBody(
          l10n,
          state,
          (List<AnimeSummary> items) => DockInsetBuilder(
            extra: AppSpacing.lg,
            builder: (BuildContext context, double bottom) =>
                layout == AnimeCardLayout.grid
                ? GridView.builder(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: _gridPaddingFor(bottom),
                    gridDelegate: animeGridDelegate,
                    itemCount: items.length,
                    itemBuilder: (BuildContext context, int index) {
                      final AnimeSummary item = items[index];
                      return KeyedSubtree(
                        key: ValueKey<String>(item.ref.opaque),
                        child: AnimeGridCard(
                          anime: item,
                          onTap: () => _openDetails(item),
                          onLongPress: () {
                            unawaited(cardLongPressHaptic());
                            unawaited(showAnimeCardActions(context, ref, item));
                          },
                        ),
                      );
                    },
                  )
                : ListView.builder(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsetsDirectional.only(bottom: bottom),
                    itemCount: items.length,
                    itemBuilder: (BuildContext context, int index) {
                      final AnimeSummary item = items[index];
                      return Column(
                        key: ValueKey<String>(item.ref.opaque),
                        children: [
                          AnimeListCard.anime(
                            anime: item,
                            onTap: () => _openDetails(item),
                            onLongPress: () {
                              unawaited(cardLongPressHaptic());
                              unawaited(
                                showAnimeCardActions(context, ref, item),
                              );
                            },
                          ),
                          if (index != items.length - 1) const AppCardDivider(),
                        ],
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }

  Widget _dismissKeyboard(Widget child) {
    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification notification) {
        if (notification is ScrollUpdateNotification) {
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
            backgroundColor: AppColors.transparent,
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
