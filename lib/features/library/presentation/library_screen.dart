import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/navigation/tab_scroll_hub.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/motion.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/large_title_header.dart';
import 'package:anilord/core/widgets/skeleton_swap.dart';
import 'dart:async';

import 'package:anilord/core/widgets/anime_grid_card.dart';
import 'package:anilord/core/widgets/card_actions.dart';
import 'package:anilord/core/widgets/anime_list_card.dart';
import 'package:anilord/core/widgets/cards_skeleton.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/core/widgets/feedback_states.dart';
import 'package:anilord/core/widgets/selection_mode.dart';
import 'package:anilord/core/widgets/nav_bar_bottom_inset.dart';
import 'package:anilord/features/downloads/presentation/widgets/downloads_entry_button.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/library_repository.dart';
import 'package:anilord/features/library/domain/library_section.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/library/presentation/library_labels.dart';
import 'package:anilord/features/library/presentation/widgets/library_sort_sheet.dart';

/// The library tab: four shelves of saved titles, live from the local
/// storage, each swipeable and keeping its own scroll position. Titles can be
/// searched locally and ordered by the user's own sort choice.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: LibrarySection.values.length,
    vsync: this,
  );
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final GlobalKey<NestedScrollViewState> _nestedKey =
      GlobalKey<NestedScrollViewState>();
  final ValueNotifier<bool> _deep = ValueNotifier<bool>(false);
  ScrollTopHandle? _handle;

  LibrarySort _sort = LibrarySort.lastUpdated;
  bool _ascending = false;
  bool _searching = false;
  String _query = '';

  /// The titles picked for a bulk action, by their ref.
  final Set<String> _selected = <String>{};
  int _tabIndex = 0;

  bool get _selecting => _selected.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _tabIndex = _tabs.index;
    _tabs.addListener(_handleTabChange);
    _handle = ScrollTopHandle(scrollToTop: _scrollToTop, deep: _deep);
    ref.read(scrollTopHubProvider).register(AppTab.library, _handle!);
    final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
    _sort = LibrarySort.fromName(
      prefs.getString(StorageKeys.librarySort),
    );
    _ascending = prefs.getBool(StorageKeys.librarySortAscending) ?? false;
  }

  @override
  void dispose() {
    final ScrollTopHandle? handle = _handle;
    if (handle != null) {
      ref.read(scrollTopHubProvider).unregister(AppTab.library, handle);
    }
    _deep.dispose();
    _tabs.removeListener(_handleTabChange);
    _tabs.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// A selection belongs to the shelf it was made on: changing the shelf
  /// clears it instead of acting on titles that are no longer on screen.
  void _handleTabChange() {
    if (_tabs.index == _tabIndex) return;
    _tabIndex = _tabs.index;
    _clearSelection();
  }

  Future<void> _scrollToTop() async {
    final NestedScrollViewState? state = _nestedKey.currentState;
    if (state == null) return;
    final Duration duration = prefersReducedMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 600);
    if (state.outerController.hasClients) {
      if (duration == Duration.zero) {
        state.outerController.jumpTo(0);
      } else {
        unawaited(
          state.outerController.animateTo(
            0,
            duration: duration,
            curve: Curves.easeOutCubic,
          ),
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
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  bool _trackScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification.depth > 1) return false;
    final bool deep =
        notification.metrics.pixels >
        notification.metrics.viewportDimension * 1.5;
    if (_deep.value != deep) _deep.value = deep;
    return false;
  }

  void _syncSelectionCount() {
    ref.read(selectionModeProvider.notifier).setCount(_selected.length);
  }

  void _clearSelection() {
    if (_selected.isEmpty) {
      ref.read(selectionModeProvider.notifier).clear();
      return;
    }
    setState(_selected.clear);
    ref.read(selectionModeProvider.notifier).clear();
  }

  void _toggleSelection(LibraryEntry entry) {
    setState(() {
      if (!_selected.remove(entry.animeRef.opaque)) {
        _selected.add(entry.animeRef.opaque);
      }
    });
    _syncSelectionCount();
  }

  void _startSelection(LibraryEntry entry) {
    setState(() => _selected.add(entry.animeRef.opaque));
    _syncSelectionCount();
  }

  void _selectAllInSection() {
    final LibrarySection section = LibrarySection.values[_tabs.index];
    final List<LibraryEntry> entries =
        ref.read(libraryEntriesProvider).asData?.value ??
        const <LibraryEntry>[];
    setState(() {
      for (final LibraryEntry entry in entries) {
        if (entry.section == section) _selected.add(entry.animeRef.opaque);
      }
    });
    _syncSelectionCount();
  }

  Map<String, LibraryEntry> _entriesByKey() => <String, LibraryEntry>{
    for (final LibraryEntry entry
        in ref.read(libraryEntriesProvider).asData?.value ??
            const <LibraryEntry>[])
      entry.animeRef.opaque: entry,
  };

  Future<void> _moveSelected() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final LibrarySection? target = await AppSheets.show<LibrarySection>(
      context,
      title: l10n.moveToSection,
      children: <Widget>[
        for (final LibrarySection section in LibrarySection.values)
          Builder(
            builder: (BuildContext tileContext) => ListTile(
              leading: Icon(section.icon),
              title: Text(section.label(l10n)),
              onTap: () => Navigator.of(tileContext).pop(section),
            ),
          ),
      ],
    );
    if (target == null || !mounted) return;
    final LibraryRepository repository = ref.read(libraryRepositoryProvider);
    final Map<String, LibraryEntry> byKey = _entriesByKey();
    try {
      for (final String key in <String>[..._selected]) {
        final LibraryEntry? entry = byKey[key];
        if (entry == null) continue;
        await repository.move(entry.animeRef, target);
      }
      if (!mounted) return;
      _clearSelection();
      AppToast.success(context, l10n.libraryMoved(target.label(l10n)));
    } on Object {
      if (mounted) AppToast.error(context, l10n.librarySaveFailed);
    }
  }

  Future<void> _removeSelected() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final LibraryRepository repository = ref.read(libraryRepositoryProvider);
    final Map<String, LibraryEntry> byKey = _entriesByKey();
    final List<LibraryEntry> removed = <LibraryEntry>[
      for (final String key in _selected)
        if (byKey[key] != null) byKey[key]!,
    ];
    final double bottom = AppToast.bottomMarginFor(context);
    try {
      for (final LibraryEntry entry in removed) {
        await repository.remove(entry.animeRef);
      }
      if (!mounted) return;
      _clearSelection();
      AppToast.afterDismiss(
        l10n.libraryRemoved,
        bottom: bottom,
        actionLabel: l10n.undo,
        onAction: () {
          for (final LibraryEntry entry in removed) {
            unawaited(repository.add(entry.snapshot, entry.section));
          }
        },
      );
    } on Object {
      if (mounted) AppToast.error(context, l10n.actionFailed);
    }
  }

  Future<void> _persistSort() async {
    final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(StorageKeys.librarySort, _sort.name);
    await prefs.setBool(StorageKeys.librarySortAscending, _ascending);
  }

  Future<void> _openSort() async {
    _searchFocus.unfocus();
    final LibrarySortChoice? choice = await showLibrarySortSheet(
      context,
      sort: _sort,
      ascending: _ascending,
    );
    if (choice == null || !mounted) return;
    setState(() {
      _sort = choice.sort;
      _ascending = choice.ascending;
    });
    await _persistSort();
  }

  void _openSearch() {
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _closeSearch() {
    _search.clear();
    _searchFocus.unfocus();
    setState(() {
      _query = '';
      _searching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final AsyncValue<List<LibraryEntry>> entriesAsync =
        ref.watch(libraryEntriesProvider);
    final List<LibraryEntry> entries =
        entriesAsync.asData?.value ?? const <LibraryEntry>[];
    final List<WatchProgress> progress =
        ref.watch(watchProgressProvider).asData?.value ??
            const <WatchProgress>[];
    final AnimeCardLayout layout = ref.watch(appSettingsProvider).cardLayout;
    final Map<LibrarySection, int> counts = <LibrarySection, int>{
      for (final LibrarySection section in LibrarySection.values)
        section: entries
            .where((LibraryEntry entry) => entry.section == section)
            .length,
    };

    return PopScope(
      // The back gesture leaves selection mode first, then the tab.
      canPop: !_selecting,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop && _selecting) _clearSelection();
      },
      child: Scaffold(
        body: NotificationListener<ScrollNotification>(
          onNotification: _trackScroll,
          child: NestedScrollView(
            key: _nestedKey,
            headerSliverBuilder: (BuildContext context, bool innerScrolled) =>
                <Widget>[
                  LargeTitleHeader(
                    title: _selecting
                        ? l10n.selectionCount(_selected.length)
                        : l10n.libraryTab,
                    actions: _selecting
                        ? _selectionActions(scheme, l10n)
                        : _headerActions(scheme, l10n),
                  ),
                  if (_searching)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          AppSpacing.md,
                          0,
                          AppSpacing.md,
                          AppSpacing.xs,
                        ),
                        child: _searchBar(theme, scheme, l10n),
                      ),
                    ),
                  PinnedBar(
                    height: 52,
                    child: _tabBar(theme, scheme, l10n, counts, isDark),
                  ),
                ],
            body: NavBarBottomInset(
              child: TabBarView(
                controller: _tabs,
                children: <Widget>[
                  for (final LibrarySection section in LibrarySection.values)
                    SkeletonSwap(
                      loading: entriesAsync.isLoading && entries.isEmpty,
                      skeleton: ListView(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          AppSpacing.md,
                          AppSpacing.xs,
                          AppSpacing.md,
                          AppSpacing.xl,
                        ),
                        children: const <Widget>[CardsSkeleton()],
                      ),
                      child: _SectionList(
                        section: section,
                        layout: layout,
                        entries: entries,
                        progress: progress,
                        query: _query,
                        sort: _sort,
                        ascending: _ascending,
                        loading: false,
                        failed: entriesAsync.hasError && entries.isEmpty,
                        onRetry: () => ref.invalidate(libraryEntriesProvider),
                        selected: _selected,
                        selecting: _selecting,
                        onToggle: _toggleSelection,
                        onSelectMode: _startSelection,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _headerActions(ColorScheme scheme, AppLocalizations l10n) {
    return <Widget>[
      IconButton(
        onPressed: _openSearch,
        tooltip: l10n.librarySearchHint,
        icon: const Icon(PhosphorIconsRegular.magnifyingGlass, size: 22),
        color: scheme.onSurface,
      ),
      IconButton(
        onPressed: _openSort,
        tooltip: l10n.sortByTitle,
        icon: const Icon(PhosphorIconsRegular.arrowsDownUp, size: 22),
        color: scheme.onSurface,
      ),
      const DownloadsEntryButton(),
    ];
  }

  List<Widget> _selectionActions(ColorScheme scheme, AppLocalizations l10n) {
    return <Widget>[
      IconButton(
        onPressed: _selectAllInSection,
        tooltip: l10n.selectAll,
        icon: const Icon(PhosphorIconsRegular.checkSquare, size: 22),
        color: scheme.onSurfaceVariant,
      ),
      IconButton(
        onPressed: _moveSelected,
        tooltip: l10n.moveToSection,
        icon: const Icon(PhosphorIconsRegular.arrowsLeftRight, size: 22),
        color: scheme.onSurfaceVariant,
      ),
      IconButton(
        onPressed: _removeSelected,
        tooltip: l10n.removeFromLibrary,
        icon: const Icon(PhosphorIconsRegular.trash, size: 22),
        color: scheme.error,
      ),
      IconButton(
        onPressed: _clearSelection,
        tooltip: l10n.cancel,
        icon: const Icon(PhosphorIconsRegular.x, size: 22),
        color: scheme.onSurface,
      ),
      const SizedBox(width: AppSpacing.xxs),
    ];
  }

  Widget _tabBar(
    ThemeData theme,
    ColorScheme scheme,
    AppLocalizations l10n,
    Map<LibrarySection, int> counts,
    bool isDark,
  ) {
    return TabBar(
      controller: _tabs,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
      overlayColor: WidgetStatePropertyAll<Color>(
        scheme.onSurface.withValues(alpha: 0.04),
      ),
      indicator: BoxDecoration(
        borderRadius: AppRadii.pillShape,
        color: scheme.primary.withValues(alpha: isDark ? 0.22 : 0.12),
      ),
      labelColor: scheme.primary,
      unselectedLabelColor: scheme.onSurfaceVariant,
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      tabs: <Widget>[
        for (final LibrarySection section in LibrarySection.values)
          _tab(section, counts[section] ?? 0, theme, l10n),
      ],
    );
  }

  Widget _searchBar(
    ThemeData theme,
    ColorScheme scheme,
    AppLocalizations l10n,
  ) {
    return Row(
      key: const ValueKey<String>('library-search'),
      children: <Widget>[
        Expanded(
          child: TextField(
            controller: _search,
            focusNode: _searchFocus,
            autofocus: false,
            textInputAction: TextInputAction.search,
            onChanged: (String value) => setState(() => _query = value),
            style: theme.textTheme.bodyLarge,
            cursorColor: scheme.primary,
            decoration: InputDecoration(
              hintText: l10n.librarySearchHint,
              hintStyle: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
              prefixIcon: Icon(
                PhosphorIconsRegular.magnifyingGlass,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
              filled: true,
              fillColor: scheme.surfaceContainerHighest.withValues(
                alpha: theme.brightness == Brightness.dark ? 0.5 : 0.6,
              ),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: AppRadii.pillShape,
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: AppRadii.pillShape,
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: AppRadii.pillShape,
                borderSide: BorderSide(color: scheme.primary, width: 1.4),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
            ),
          ),
        ),
        IconButton(
          onPressed: _closeSearch,
          tooltip: l10n.clearSearch,
          icon: const Icon(PhosphorIconsRegular.x, size: 22),
          color: scheme.onSurfaceVariant,
        ),
      ],
    );
  }

  Widget _tab(
    LibrarySection section,
    int count,
    ThemeData theme,
    AppLocalizations l10n,
  ) {
    return Tab(
      height: 40,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(section.label(l10n), style: theme.textTheme.labelLarge),
          if (count > 0) ...<Widget>[
            const SizedBox(width: AppSpacing.xs),
            Container(
              constraints: const BoxConstraints(minWidth: 18),
              height: 18,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.14,
                ),
                borderRadius: AppRadii.pillShape,
              ),
              child: Text(
                '$count',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 10,
                  height: 1,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionList extends ConsumerWidget {
  const _SectionList({
    required this.section,
    required this.layout,
    required this.entries,
    required this.progress,
    required this.query,
    required this.sort,
    required this.ascending,
    required this.loading,
    required this.failed,
    required this.onRetry,
    required this.selected,
    required this.selecting,
    required this.onToggle,
    required this.onSelectMode,
  });

  final LibrarySection section;
  final AnimeCardLayout layout;
  final List<LibraryEntry> entries;
  final List<WatchProgress> progress;
  final String query;
  final LibrarySort sort;
  final bool ascending;
  final bool loading;
  final bool failed;
  final VoidCallback onRetry;
  final Set<String> selected;
  final bool selecting;
  final ValueChanged<LibraryEntry> onToggle;
  final ValueChanged<LibraryEntry> onSelectMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    if (loading) return const CardsSkeleton();

    if (failed) {
      return AppErrorState(
        icon: PhosphorIconsRegular.wifiSlash,
        message: l10n.errorLoad,
        retryLabel: l10n.retry,
        onRetry: onRetry,
      );
    }

    // One pass for the whole list: looking a title's progress up per row used
    // to re-scan and re-sort every entry on each rebuild.
    final Map<String, WatchProgress> latestProgress =
        <String, WatchProgress>{};
    for (final WatchProgress item in progress) {
      final WatchProgress? current = latestProgress[item.animeRef.opaque];
      if (current == null || item.updatedAt.isAfter(current.updatedAt)) {
        latestProgress[item.animeRef.opaque] = item;
      }
    }

    final String needle = query.trim().toLowerCase();
    final List<LibraryEntry> items = <LibraryEntry>[
      for (final LibraryEntry entry in entries)
        if (entry.section == section)
          if (needle.isEmpty || entry.snapshot.title.toLowerCase().contains(needle))
            entry,
    ]..sort((LibraryEntry a, LibraryEntry b) => _compare(a, b));

    if (items.isEmpty) {
      if (needle.isNotEmpty) {
        return Padding(
          padding: const EdgeInsetsDirectional.only(top: AppSpacing.xxl),
          child: AppEmptyState(
            icon: PhosphorIconsRegular.magnifyingGlass,
            message: l10n.librarySearchEmpty,
          ),
        );
      }
      return Padding(
        padding: const EdgeInsetsDirectional.only(top: AppSpacing.xxl),
        child: AppEmptyState(
          icon: section.icon,
          message: l10n.emptySection(section.label(l10n)),
        ),
      );
    }

    if (layout == AnimeCardLayout.grid) {
      return GridView.builder(
        key: PageStorageKey<String>('library-grid-${section.name}'),
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.md,
          AppSpacing.xl,
        ),
        gridDelegate: animeGridDelegateFor(context),
        itemCount: items.length,
        itemBuilder: (BuildContext context, int index) {
          final LibraryEntry entry = items[index];
          return SelectableCard(
            selecting: selecting,
            selected: selected.contains(entry.animeRef.opaque),
            child: AnimeGridCard(
              anime: entry.snapshot,
              onTap: () {
                if (selecting) {
                  onToggle(entry);
                } else {
                  context.push(
                    '/anime/${entry.animeRef.opaque}',
                    extra: entry.snapshot,
                  );
                }
              },
              onLongPress: () {
                unawaited(cardLongPressHaptic());
                if (selecting) {
                  onToggle(entry);
                } else {
                  unawaited(
                    showLibraryCardActions(
                      context,
                      ref,
                      entry,
                      onSelect: () => onSelectMode(entry),
                    ),
                  );
                }
              },
            ),
          );
        },
      );
    }

    return ListView.builder(
      key: PageStorageKey<String>('library-${section.name}'),
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.xl,
      ),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      // Rows are cheap to rebuild and expensive to keep alive: a long library
      // must not hold a widget state for every entry.
      addAutomaticKeepAlives: false,
      itemCount: items.length,
      itemBuilder: (BuildContext context, int index) {
        final LibraryEntry entry = items[index];
        final WatchProgress? last = section == LibrarySection.watching
            ? latestProgress[entry.animeRef.opaque]
            : null;

        return Column(
          children: <Widget>[
            SelectableCard(
              selecting: selecting,
              selected: selected.contains(entry.animeRef.opaque),
              child: AnimeListCard.anime(
                anime: entry.snapshot,
                onTap: () {
                  if (selecting) {
                    onToggle(entry);
                  } else {
                    context.push(
                      '/anime/${entry.animeRef.opaque}',
                      extra: entry.snapshot,
                    );
                  }
                },
                onLongPress: () {
                  unawaited(cardLongPressHaptic());
                  if (selecting) {
                    onToggle(entry);
                  } else {
                    unawaited(
                      showLibraryCardActions(
                        context,
                        ref,
                        entry,
                        onSelect: () => onSelectMode(entry),
                      ),
                    );
                  }
                },
              ),
            ),
            if (last != null)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpacing.md + _coverWidth + 14,
                  AppSpacing.xxs,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      entry.snapshot.type == AnimeType.movie
                          ? l10n.typeMovie
                          : l10n.lastWatchedEpisode(last.episodeNumber),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: AppRadii.pillShape,
                      child: LinearProgressIndicator(
                        value: last.fraction,
                        minHeight: 3,
                        backgroundColor: scheme.surfaceContainerHighest,
                        color: scheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            if (index != items.length - 1) const AppCardDivider(),
          ],
        );
      },
    );
  }

  static const double _coverWidth = 72;

  int _compare(LibraryEntry a, LibraryEntry b) {
    final int result = switch (sort) {
      LibrarySort.lastUpdated => a.updatedAt.compareTo(b.updatedAt),
      LibrarySort.dateAdded => a.addedAt.compareTo(b.addedAt),
      LibrarySort.alphabetical => a.snapshot.title.compareTo(b.snapshot.title),
      LibrarySort.topRated =>
        (a.snapshot.rating ?? 0).compareTo(b.snapshot.rating ?? 0),
    };
    return ascending ? result : -result;
  }

}
