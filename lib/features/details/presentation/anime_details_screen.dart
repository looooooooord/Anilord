import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:avatar_glow/avatar_glow.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:skeletonizer/skeletonizer.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/format/episode_number.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/widgets/cover_frame.dart';
import 'package:anilord/features/details/data/upcoming_reminders.dart';
import 'package:anilord/features/details/domain/franchise.dart';
import 'package:anilord/features/details/presentation/widgets/poster_viewer.dart';
import 'package:anilord/features/details/presentation/widgets/share_sheet.dart';
import 'package:anilord/features/library/presentation/widgets/library_control.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/sources/failures/anime_failure.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/movie_work.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/theme/app_text_styles.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/theme/app_palette.dart';
import 'package:anilord/core/widgets/app_title_text.dart';
import 'package:anilord/core/widgets/balanced_text.dart';
import 'package:anilord/core/widgets/rating_star.dart';
import 'package:anilord/features/settings/presentation/widgets/problem_report_sheet.dart';
import 'package:anilord/core/utils/copy_title.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/core/utils/motion.dart';
import 'package:anilord/core/widgets/app_network_image.dart';
import 'package:anilord/core/widgets/visible_ticker.dart';
import 'package:anilord/core/widgets/feedback_states.dart';
import 'package:anilord/core/widgets/section_header.dart';
import 'package:anilord/features/explore/domain/explore_request.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/library_section.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/downloads/data/download_notifications.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_button.dart';
import 'package:anilord/features/auth/presentation/widgets/guest_prompt.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_sheets.dart';
import 'package:anilord/features/player/domain/player_launch.dart';

const int _episodesPerRange = 50;
const double _posterWidth = 110;
const double _posterHeight = 165;

/// The title page: a collapsing banner hero, its actions, information, the
/// episode shelf and related titles, all reading through the repository and
/// the local library.
class AnimeDetailsScreen extends ConsumerStatefulWidget {
  const AnimeDetailsScreen({this.opaque, super.key});

  final String? opaque;

  @override
  ConsumerState<AnimeDetailsScreen> createState() => _AnimeDetailsScreenState();
}

class _AnimeDetailsScreenState extends ConsumerState<AnimeDetailsScreen> {
  final ScrollController _scroll = ScrollController();
  final ValueNotifier<bool> _collapsed = ValueNotifier<bool>(false);

  bool _expandedSynopsis = false;
  bool _ascending = true;
  int? _rangeIndex;

  /// True while the main action button is scrolled behind the top bar.
  final ValueNotifier<bool> _watchOut = ValueNotifier<bool>(false);
  final GlobalKey _primaryKey = GlobalKey();
  final GlobalKey _focusKey = GlobalKey();
  int? _highlightNumber;
  Timer? _highlightTimer;
  List<Episode> _chronological = const <Episode>[];

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _collapsed.dispose();
    _watchOut.dispose();
    _highlightTimer?.cancel();
    super.dispose();
  }

  void _onScroll() {
    if (!mounted || !_scroll.hasClients) return;
    final double threshold =
        MediaQuery.sizeOf(context).height * 0.35 - kToolbarHeight - 40;
    _collapsed.value = _scroll.offset > threshold;

    final BuildContext? primary = _primaryKey.currentContext;
    final RenderBox? box = primary?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      final double top = box.localToGlobal(Offset.zero).dy;
      final double barBottom =
          MediaQuery.paddingOf(context).top + kToolbarHeight;
      _watchOut.value = top + box.size.height < barBottom - 4;
    }
  }

  AnimeRef? get _ref {
    final String? raw =
        widget.opaque ?? GoRouterState.of(context).pathParameters['ref'];
    return AnimeRef.parse(raw);
  }

  AnimeSummary? get _known {
    final Object? extra = GoRouterState.of(context).extra;
    return extra is AnimeSummary ? extra : null;
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AnimeRef? animeRef = _ref;
    if (animeRef == null) {
      return Scaffold(
        body: SafeArea(
          child: AppErrorState(
            icon: PhosphorIconsRegular.warningCircle,
            message: l10n.errorNotFound,
            retryLabel: l10n.backLabel,
            onRetry: () => context.go(AppRoutes.latest),
          ),
        ),
      );
    }

    final AsyncValue<AnimeDetails> detailsAsync = ref.watch(
      animeDetailsProvider(animeRef),
    );
    // Any route can carry a handle: a deep link, a notification, a stored
    // search. The gate answers here, so the page never even paints.
    if (detailsAsync.error is RestrictedContentFailure) {
      return _blocked(l10n);
    }
    final AsyncValue<List<Episode>> episodesAsync = ref.watch(
      animeEpisodesProvider(animeRef),
    );
    final List<LibraryEntry> entries =
        ref.watch(libraryEntriesProvider).asData?.value ??
        const <LibraryEntry>[];
    final List<WatchProgress> progress =
        ref.watch(watchProgressProvider).asData?.value ??
        const <WatchProgress>[];

    final AnimeDetails? details = detailsAsync.asData?.value;
    final List<Episode> episodes =
        episodesAsync.asData?.value ?? const <Episode>[];
    final AnimeSummary? known = _known;
    final LibraryEntry? entry = _entryOf(entries, animeRef);

    if (details != null) {
      _refreshSnapshot(details, entry);
    }

    if (details == null) {
      if (detailsAsync.hasError && known == null) {
        return Scaffold(
          body: SafeArea(
            child: AppErrorState(
              icon: PhosphorIconsRegular.wifiSlash,
              message: l10n.errorLoad,
              retryLabel: l10n.retry,
              onRetry: () => ref.invalidate(animeDetailsProvider(animeRef)),
            ),
          ),
        );
      }
      if (detailsAsync.hasError) {
        return _shell(
          summary: known!,
          sliver: SliverFillRemaining(
            hasScrollBody: false,
            child: AppErrorState(
              icon: PhosphorIconsRegular.wifiSlash,
              message: l10n.errorLoad,
              retryLabel: l10n.retry,
              onRetry: () => ref.invalidate(animeDetailsProvider(animeRef)),
            ),
          ),
        );
      }
      if (known != null) return _loadingKnown(known);
      return const _DetailsSkeleton();
    }

    final AnimeSummary summary = details.summary;
    final bool movie = isMovieWork(summary);
    final bool upcoming = isUpcomingWork(summary);
    if (!upcoming) _releaseIfAvailable(summary);
    final List<WatchProgress> progresses =
        <WatchProgress>[
          for (final WatchProgress item in progress)
            if (item.animeRef == animeRef) item,
        ]..sort(
          (WatchProgress a, WatchProgress b) =>
              b.updatedAt.compareTo(a.updatedAt),
        );

    final _WatchPlan? plan = _plan(episodes, progresses);
    final List<Episode> chronological = <Episode>[...episodes]
      ..sort((Episode a, Episode b) => a.number.compareTo(b.number));
    _chronological = chronological;
    final List<FranchiseEntry> franchise = franchiseOf(summary, details.related);
    final int rangeCount = chronological.isEmpty
        ? 0
        : (chronological.length / _episodesPerRange).ceil();
    final int activeRange =
        _rangeIndex ?? _defaultRange(chronological, plan?.number, rangeCount);
    final List<Episode> range = chronological.isEmpty
        ? const <Episode>[]
        : chronological.sublist(
            activeRange * _episodesPerRange,
            ((activeRange + 1) * _episodesPerRange).clamp(
              0,
              chronological.length,
            ),
          );
    final List<Episode> visible = _ascending
        ? range
        : range.reversed.toList(growable: false);

    return _shell(
      summary: summary,
      watchAction: _watchAction(plan, summary, l10n),
      header: _identity(summary, details),
      sliver: SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _actions(
                    summary,
                    details,
                    plan,
                    entry,
                    progresses,
                    chronological,
                  ),
                  if (summary.genres.isNotEmpty) _genres(summary, l10n),
                  if (details.synopsis != null &&
                      details.synopsis!.trim().isNotEmpty)
                    _synopsis(details.synopsis!, l10n),
                  if (_infoRows(details).isNotEmpty) _infoCard(details, l10n),
                  if (franchise.length > 1 && !movie && !upcoming)
                    _franchiseChips(summary, franchise, l10n),
                  // A film has no episodes, so none of the shelf's controls
                  // exist on its page at all.
                  if (!movie && !upcoming) ...<Widget>[
                    _episodesHeader(episodes.length, visible, summary, l10n),
                    if (rangeCount > 1)
                      _ranges(chronological, activeRange, rangeCount, l10n),
                    if (episodes.length > 24) _jumpControl(l10n),
                    if (episodes.isEmpty && episodesAsync.isLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
                        child: _EpisodeSkeletonList(),
                      )
                    else
                      for (final Episode episode in visible)
                        _episodeTile(
                          episode,
                          summary,
                          progresses,
                          l10n,
                          last:
                              summary.status == AnimeStatus.completed &&
                              episode.number ==
                                  (details.totalEpisodes ??
                                      chronological.last.number),
                          focused: _highlightNumber == episode.number,
                        ),
                  ],
                  _relatedShelf(animeRef, l10n),
                  SizedBox(
                    height:
                        MediaQuery.viewPaddingOf(context).bottom +
                        AppSpacing.xl,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _refreshSnapshot(AnimeDetails details, LibraryEntry? entry) {
    if (entry == null || entry.snapshot == details.summary) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref.read(libraryRepositoryProvider).refreshSnapshot(details.summary),
      );
    });
  }

  LibraryEntry? _entryOf(List<LibraryEntry> entries, AnimeRef animeRef) {
    for (final LibraryEntry entry in entries) {
      if (entry.animeRef == animeRef) return entry;
    }
    return null;
  }

  int _defaultRange(
    List<Episode> chronological,
    int? continueNumber,
    int rangeCount,
  ) {
    if (rangeCount <= 0 || continueNumber == null) return 0;
    final int index = chronological.indexWhere(
      (Episode episode) => episode.number == continueNumber,
    );
    if (index < 0) return 0;
    return index ~/ _episodesPerRange;
  }

  _WatchPlan? _plan(List<Episode> episodes, List<WatchProgress> progresses) {
    if (episodes.isEmpty) return null;
    final List<Episode> chronological = <Episode>[...episodes]
      ..sort((Episode a, Episode b) => a.number.compareTo(b.number));

    for (final WatchProgress item in progresses) {
      if (!item.isWatched) {
        return (
          number: item.episodeNumber,
          ref: item.episodeRef,
          started: true,
        );
      }
    }

    if (progresses.isNotEmpty) {
      final int next = progresses.first.episodeNumber + 1;
      for (final Episode episode in chronological) {
        if (episode.number == next) {
          return (number: next, ref: episode.ref, started: true);
        }
      }
    }

    final Episode first = chronological.first;
    return (number: first.number, ref: first.ref, started: false);
  }

  double? _fractionOf(List<WatchProgress> progresses, EpisodeRef episodeRef) {
    for (final WatchProgress item in progresses) {
      if (item.episodeRef == episodeRef) return item.fraction;
    }
    return null;
  }

  // ---------------------------------------------------------------- header

  /// The banner and the identity block as one non-clipping stack, so the
  /// poster is drawn on top of the artwork and never cut by a header clip.
  Widget _header(AnimeSummary summary, Widget? identity) {
    final double width = MediaQuery.sizeOf(context).width;
    final double top = MediaQuery.paddingOf(context).top;
    final double bannerHeight = MediaQuery.sizeOf(context).height * 0.35 + top;
    final String banner = summary.bannerUrl ?? summary.coverUrl;
    const double overhang = 44;

    return SizedBox(
      height: bannerHeight + overhang,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: bannerHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AppNetworkImage(
                  url: banner,
                  radius: 0,
                  width: width,
                  height: bannerHeight,
                ),
                // Keeps the status icons readable over a bright artwork.
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[Color(0x6B000000), Colors.transparent],
                      stops: <double>[0, 0.32],
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        Colors.transparent,
                        context.palette.background.withValues(alpha: 0.7),
                        context.palette.background,
                      ],
                      stops: const <double>[0.4, 0.78, 1],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (identity != null)
            PositionedDirectional(start: 0, end: 0, bottom: 0, child: identity),
        ],
      ),
    );
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.latest);
    }
  }

  Widget _blocked(AppLocalizations l10n) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  PhosphorIconsRegular.shieldCheck,
                  size: 42,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  l10n.contentBlockedTitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  l10n.contentBlockedBody,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                OutlinedButton(
                  onPressed: () => context.canPop()
                      ? context.pop()
                      : context.go(AppRoutes.latest),
                  style: OutlinedButton.styleFrom(
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadii.pillShape,
                    ),
                  ),
                  child: Text(l10n.backLabel),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _shell({
    required AnimeSummary summary,
    required Widget sliver,
    Widget? header,
    Widget? watchAction,
  }) {
    final ThemeData theme = Theme.of(context);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leadingWidth: 64,
        leading: Padding(
          padding: const EdgeInsetsDirectional.only(start: AppSpacing.xs),
          child: _BackButton(onPressed: _back),
        ),
        flexibleSpace: ValueListenableBuilder<bool>(
          valueListenable: _collapsed,
          builder: (BuildContext context, bool collapsed, Widget? child) =>
              AnimatedContainer(
                duration: AppDurations.fast,
                curve: AppCurves.standard,
                color: collapsed ? context.palette.background : Colors.transparent,
              ),
        ),
        title: ValueListenableBuilder<bool>(
          valueListenable: _collapsed,
          builder: (BuildContext context, bool collapsed, Widget? child) =>
              AnimatedOpacity(
                opacity: collapsed ? 1 : 0,
                duration: AppDurations.fast,
                curve: AppCurves.standard,
                child: AppTitleText(
                  summary.title,
                  maxLines: 1,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
        ),
        actions: <Widget>[
          ?watchAction,
          IconButton(
            onPressed: () {
              AppSheets.raw<void>(
                context,
                builder: (BuildContext ctx) => ProblemReportSheet(
                  animeTitle: summary.title,
                ),
              );
            },
            icon: const Icon(PhosphorIconsRegular.flag),
            tooltip: AppLocalizations.of(context).reportProblemAction,
          ),
        ],
      ),
      body: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverToBoxAdapter(child: _header(summary, header)),
          sliver,
        ],
      ),
    );
  }

  Widget _identity(AnimeSummary summary, AnimeDetails? details) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final double ratio = MediaQuery.devicePixelRatioOf(context);
    final AppNumbers numbers = ref.watch(appNumbersProvider);

    final bool movie = isMovieWork(summary);
    final bool upcoming = isUpcomingWork(summary);
    final Duration? runtime = details?.episodeDuration;
    final List<String> meta = <String>[
      if (summary.year != null) numbers.integer(summary.year!),
      if (summary.type != AnimeType.unknown) _typeLabel(l10n, summary.type),
      if (movie && runtime != null)
        movieRuntimeLabel(l10n, numbers, runtime)
      else if (!movie && !upcoming && details?.totalEpisodes != null)
        numbers.text(l10n.episodeCountLabel(details!.totalEpisodes!)),
    ];

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: AppRadii.largeShape,
              boxShadow: AppShadows.raised(theme.brightness),
            ),
            child: GestureDetector(
              onTap: () => showPoster(
                context,
                url: summary.coverUrl,
                tag: 'hero-poster:${summary.ref.opaque}',
              ),
              child: Hero(
                tag: 'hero-poster:${summary.ref.opaque}',
                child: CoverFrame(
                  url: summary.coverUrl,
                  width: _posterWidth,
                  height: _posterHeight,
                  radius: AppRadii.large,
                  cacheWidth: (_posterWidth * ratio).round(),
                  cacheHeight: (_posterHeight * ratio).round(),
                  glow: true,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(top: AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onLongPress: () => copyAnimeTitle(context, summary.title),
                    child: BalancedText(
                      AppTitleText.isolate(summary.title),
                      maxLines: 3,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
                      textDirection: AppTitleText.directionOf(summary.title),
                      semanticsLabel: summary.title,
                    ),
                  ),
                  if (summary.alternativeTitle != null &&
                      summary.alternativeTitle!.trim().isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxs),
                    AppTitleText(
                      summary.alternativeTitle!,
                      maxLines: 1,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (summary.rating != null || meta.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        if (summary.rating != null) ...<Widget>[
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              top: 1,
                            ),
                            child: RatingStar(
                              rating: summary.rating,
                              size: 14,
                              valueStyle: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurface,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (meta.isNotEmpty)
                            const SizedBox(width: AppSpacing.xs),
                        ],
                        if (meta.isNotEmpty)
                          Flexible(
                            child: Text(
                              meta.join(' • '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.numeric(
                                theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xxs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      _StatusPill(status: summary.status, l10n: l10n),
                      if (movie) _TypePill(label: l10n.typeMovie),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The compact form of the main action, in the top bar while the big button
  /// is out of view.
  Widget _watchAction(
    _WatchPlan? plan,
    AnimeSummary summary,
    AppLocalizations l10n,
  ) {
    final ThemeData theme = Theme.of(context);
    final bool movie = isMovieWork(summary);
    final String label = plan == null
        ? (movie ? l10n.watchMovie : l10n.watchNow)
        : ref
              .watch(appNumbersProvider)
              .text(
                movie
                    ? (plan.started ? l10n.continueMovie : l10n.watchMovie)
                    : (plan.started
                          ? l10n.continueWatching(plan.number)
                          : l10n.watchNow),
              );

    return ValueListenableBuilder<bool>(
      valueListenable: _watchOut,
      builder: (BuildContext context, bool out, Widget? child) {
        return AnimatedSwitcher(
          duration: motionDuration(context, AppDurations.fast),
          switchInCurve: AppCurves.standard,
          switchOutCurve: AppCurves.standard,
          transitionBuilder: (Widget child, Animation<double> animation) {
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, -0.4),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
          child: !out || plan == null
              ? const SizedBox.shrink(key: ValueKey<String>('watch-hidden'))
              : Padding(
                  key: const ValueKey<String>('watch-pill'),
                  padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
                  child: FilledButton(
                    onPressed: () => context.push(
                      '/watch/${plan.ref.opaque}',
                      extra: PlayerLaunch(
                        anime: summary,
                        episodeRef: plan.ref,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: AppSpacing.sm,
                      ),
                      shape: const RoundedRectangleBorder(
                        borderRadius: AppRadii.pillShape,
                      ),
                      textStyle: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(PhosphorIconsFill.play, size: 13),
                        const SizedBox(width: 4),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 116),
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }

  Widget _actions(
    AnimeSummary summary,
    AnimeDetails details,
    _WatchPlan? plan,
    LibraryEntry? entry,
    List<WatchProgress> progresses,
    List<Episode> episodes,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final double? fraction = plan == null
        ? null
        : _fractionOf(progresses, plan.ref);
    final bool continued = plan?.started ?? false;
    final bool movie = isMovieWork(summary);
    if (isUpcomingWork(summary)) {
      return _upcomingActions(summary, details);
    }
    final AppNumbers numbers = ref.watch(appNumbersProvider);
    final String label = movie
        ? (continued ? l10n.continueMovie : l10n.watchMovie)
        : (continued && plan != null
              ? l10n.continueWatching(plan.number)
              : l10n.watchNow);

    final Widget button = FilledButton(
      key: _primaryKey,
      onPressed: plan == null
          ? null
          : () => context.push(
              '/watch/${plan.ref.opaque}',
              extra: PlayerLaunch(anime: summary, episodeRef: plan.ref),
            ),
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.pillShape),
        textStyle: theme.textTheme.labelLarge,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(PhosphorIconsFill.play, size: 18),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (fraction != null && fraction > 0) ...[
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: AppRadii.pillShape,
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 2,
                backgroundColor: scheme.onPrimary.withValues(alpha: 0.24),
                color: scheme.onPrimary,
              ),
            ),
            if (movie && details.episodeDuration != null) ...[
              const SizedBox(height: 3),
              Text(
                movieRemainingLabel(
                  l10n,
                  numbers,
                  details.episodeDuration!,
                  fraction,
                ),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onPrimary.withValues(alpha: 0.82),
                ),
              ),
            ],
          ],
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: VisibleTicker(
              child: AvatarGlow(
                glowColor: scheme.primary,
                glowRadiusFactor: 0.12,
                glowCount: 2,
                duration: const Duration(seconds: 3),
                repeat: true,
                animate: !prefersReducedMotion(context),
                child: button,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: 52,
            height: 52,
            child: Material(
              color: scheme.surfaceContainerHighest,
              shape: const CircleBorder(),
              child: Center(
                child: LibraryControl(
                  anime: summary,
                  size: 22,
                  inactiveColor: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          _RoundAction(
            tooltip: l10n.downloadAction,
            icon: PhosphorIconsRegular.downloadSimple,
            onPressed: () {
              if (movie) {
                if (episodes.isNotEmpty) {
                  showMovieDownloadMenu(context, summary, episodes.first);
                }
                return;
              }
              showEpisodeDownloadMenu(context, summary, episodes, plan?.number);
            },
          ),
          const SizedBox(width: AppSpacing.xs),
          _RoundAction(
            tooltip: l10n.shareAction,
            icon: PhosphorIconsRegular.shareNetwork,
            busy: ref.watch(shareBusyProvider),
            onPressed: () => showShareSheet(
              context,
              summary: summary,
              details: details,
            ),
          ),
        ],
      ),
    );
  }

  /// An unreleased title offers one action: a reminder that can be cancelled.
  /// Nothing here can be watched, saved or downloaded yet.
  Widget _upcomingActions(AnimeSummary summary, AnimeDetails details) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool reminded = ref
        .watch(upcomingRemindersProvider)
        .contains(summary.ref.opaque);

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: FilledButton.tonalIcon(
              onPressed: () async {
                final bool was = reminded;
                await ref
                    .read(upcomingRemindersProvider.notifier)
                    .toggle(summary);
                if (!mounted) return;
                AppToast.show(
                  context,
                  was ? l10n.remindMeCancel : l10n.remindMeOn,
                );
              },
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 52),
                backgroundColor: reminded
                    ? scheme.primary.withValues(alpha: 0.16)
                    : scheme.surfaceContainerHighest,
                foregroundColor: reminded
                    ? scheme.primary
                    : scheme.onSurface,
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadii.pillShape,
                ),
                textStyle: theme.textTheme.labelLarge,
              ),
              icon: Icon(
                reminded
                    ? PhosphorIconsFill.bellRinging
                    : PhosphorIconsRegular.bell,
                size: 19,
              ),
              label: Text(
                reminded ? l10n.remindMeCancel : l10n.remindMe,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          _RoundAction(
            tooltip: l10n.shareAction,
            icon: PhosphorIconsRegular.shareNetwork,
            busy: ref.watch(shareBusyProvider),
            onPressed: () => showShareSheet(
              context,
              summary: summary,
              details: details,
            ),
          ),
        ],
      ),
    );
  }

  /// A reminded title that has arrived enters the library and rings once.
  void _releaseIfAvailable(AnimeSummary summary) {
    final UpcomingRemindersController reminders = ref.read(
      upcomingRemindersProvider.notifier,
    );
    if (!reminders.isReminded(summary.ref)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final AppLocalizations l10n = AppLocalizations.of(context);
      await ref.read(upcomingRemindersProvider.notifier).remove(summary.ref);
      await ref
          .read(libraryRepositoryProvider)
          .add(summary, LibrarySection.watching);
      await const DownloadNotifications().completed(
        title: summary.title,
        body: isMovieWork(summary)
            ? l10n.notificationMovieAvailable
            : l10n.notificationUpcomingAvailable,
        coverUrl: summary.coverUrl,
        route: '/anime/${summary.ref.opaque}',
      );
    });
  }

  Widget _genres(AnimeSummary summary, AppLocalizations l10n) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Wrap(
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        children: [
          for (final String genre in summary.genres)
            ActionChip(
              onPressed: () => _openGenre(genre),
              label: Text(genre),
              backgroundColor: scheme.surfaceContainerHighest,
              side: BorderSide.none,
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadii.pillShape,
              ),
              visualDensity: VisualDensity.compact,
              labelStyle: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  void _openGenre(String genre) {
    ref
        .read(exploreRequestProvider.notifier)
        .request(AnimeFilters(genres: <String>[genre]));
    HapticFeedback.selectionClick();
    context.go(AppRoutes.explore);
  }

  Widget _synopsis(String synopsis, AppLocalizations l10n) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextStyle? style = theme.textTheme.bodyMedium?.copyWith(
      height: 1.55,
      color: scheme.onSurfaceVariant,
    );
    // Ask the text itself whether it is cut, rather than trusting a length.
    final bool truncated = !_expandedSynopsis && _isTruncated(synopsis, style);

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: <Widget>[
              AnimatedSize(
                duration: AppDurations.normal,
                curve: AppCurves.standard,
                alignment: AlignmentDirectional.topStart,
                child: Text(
                  synopsis,
                  maxLines: _expandedSynopsis ? null : 3,
                  overflow: _expandedSynopsis
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                  style: style,
                ),
              ),
              if (truncated)
                PositionedDirectional(
                  start: 0,
                  end: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    child: Container(
                      height: 26,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: <Color>[
                            context.palette.background.withValues(alpha: 0),
                            context.palette.background.withValues(alpha: 0.92),
                            context.palette.background,
                          ],
                          stops: const <double>[0, 0.6, 1],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (truncated || _expandedSynopsis)
            TextButton(
              onPressed: () =>
                  setState(() => _expandedSynopsis = !_expandedSynopsis),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: theme.textTheme.labelMedium,
              ),
              child: Text(_expandedSynopsis ? l10n.showLess : l10n.showMore),
            ),
        ],
      ),
    );
  }

  List<(String, String)> _infoRows(AnimeDetails details) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return <(String, String)>[
      if (details.studio != null && details.studio!.trim().isNotEmpty)
        (l10n.infoStudio, details.studio!),
      if (details.season != null && details.season!.trim().isNotEmpty)
        (l10n.infoSeason, details.season!),
      if (details.episodeDuration != null)
        (
          l10n.infoEpisodeDuration,
          l10n.durationMinutes(details.episodeDuration!.inMinutes),
        ),
    ];
  }

  Widget _infoCard(AnimeDetails details, AppLocalizations l10n) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<(String, String)> rows = _infoRows(details);

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: AppRadii.largeShape,
        ),
        child: Column(
          children: [
            for (int index = 0; index < rows.length; index++) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(
                  children: [
                    Text(
                      rows[index].$1,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    Flexible(
                      child: Text(
                        rows[index].$2,
                        maxLines: 2,
                        textAlign: TextAlign.end,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (index != rows.length - 1)
                Divider(
                  height: 1,
                  thickness: 0.5,
                  color: scheme.onSurface.withValues(alpha: 0.06),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _episodesHeader(
    int count,
    List<Episode> visible,
    AnimeSummary summary,
    AppLocalizations l10n,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.xl,
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.xxs,
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 14,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              ref.watch(appNumbersProvider).text(l10n.episodesTitle(count)),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            onPressed: visible.isEmpty
                ? null
                : () async {
                    final blocked = await showGuestAccountPrompt(context, ref);
                    if (blocked || !mounted) return;
                    showDownloadAllRange(context, summary, visible);
                  },
            tooltip: l10n.downloadAll,
            icon: const Icon(PhosphorIconsRegular.downloadSimple),
          ),
          IconButton(
            onPressed: () => setState(() => _ascending = !_ascending),
            tooltip: l10n.episodeSort,
            icon: AnimatedRotation(
              turns: _ascending ? 0 : 0.5,
              duration: AppDurations.fast,
              curve: AppCurves.standard,
              child: const Icon(PhosphorIconsRegular.sortAscending),
            ),
          ),
        ],
      ),
    );
  }

  /// Whether the collapsed synopsis really runs past its three lines.
  bool _isTruncated(String synopsis, TextStyle? style) {
    final TextPainter painter = TextPainter(
      text: TextSpan(text: synopsis, style: style),
      maxLines: 3,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout(maxWidth: MediaQuery.sizeOf(context).width - AppSpacing.md * 2);
    final bool exceeded = painter.didExceedMaxLines;
    painter.dispose();
    return exceeded;
  }

  Widget _ranges(
    List<Episode> chronological,
    int activeRange,
    int rangeCount,
    AppLocalizations l10n,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        itemCount: rangeCount,
        separatorBuilder: (BuildContext context, int index) =>
            const SizedBox(width: AppSpacing.xs),
        itemBuilder: (BuildContext context, int index) {
          final int start = index * _episodesPerRange;
          final int end = ((index + 1) * _episodesPerRange).clamp(
            0,
            chronological.length,
          );
          final bool selected = index == activeRange;

          return ChoiceChip(
            label: Text(
              '${chronological[start].number}–'
              '${chronological[end - 1].number}',
            ),
            selected: selected,
            onSelected: (_) => setState(() => _rangeIndex = index),
            showCheckmark: false,
            selectedColor: scheme.primary,
            backgroundColor: Colors.transparent,
            side: BorderSide(
              color: selected ? Colors.transparent : scheme.outlineVariant,
            ),
            shape: const RoundedRectangleBorder(
              borderRadius: AppRadii.pillShape,
            ),
            visualDensity: VisualDensity.compact,
            labelStyle: theme.textTheme.labelSmall?.copyWith(
              color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          );
        },
      ),
    );
  }

  /// The seasons of this work, when it has any: the current one in red, the
  /// rest quiet. Choosing another season replaces this page.
  Widget _franchiseChips(
    AnimeSummary summary,
    List<FranchiseEntry> entries,
    AppLocalizations l10n,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        itemCount: entries.length,
        separatorBuilder: (BuildContext context, int index) =>
            const SizedBox(width: AppSpacing.xs),
        itemBuilder: (BuildContext context, int index) {
          final FranchiseEntry entry = entries[index];
          final bool selected = entry.anime.ref == summary.ref;
          return ChoiceChip(
            label: Text(_franchiseLabel(entry, l10n)),
            selected: selected,
            showCheckmark: false,
            selectedColor: scheme.primary,
            backgroundColor: Colors.transparent,
            side: BorderSide(
              color: selected ? Colors.transparent : scheme.outlineVariant,
            ),
            shape: const RoundedRectangleBorder(
              borderRadius: AppRadii.pillShape,
            ),
            visualDensity: VisualDensity.compact,
            labelStyle: theme.textTheme.labelSmall?.copyWith(
              color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
            onSelected: (_) {
              if (selected) return;
              context.pushReplacement(
                '/anime/${entry.anime.ref.opaque}',
                extra: entry.anime,
              );
            },
          );
        },
      ),
    );
  }

  String _franchiseLabel(FranchiseEntry entry, AppLocalizations l10n) {
    final String season = ref
        .read(appNumbersProvider)
        .text(l10n.seasonChip(entry.season));
    return switch (entry.anime.type) {
      AnimeType.movie => l10n.typeMovie,
      AnimeType.ova => l10n.typeOva,
      AnimeType.special => l10n.typeSpecial,
      _ => season,
    };
  }

  Widget _jumpControl(AppLocalizations l10n) {
    final ThemeData theme = Theme.of(context);
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          0,
          AppSpacing.sm,
          0,
        ),
        child: TextButton.icon(
          onPressed: _openJumpSheet,
          icon: const Icon(PhosphorIconsRegular.arrowBendDownRight, size: 16),
          label: Text(l10n.jumpToEpisode),
          style: TextButton.styleFrom(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: AppSpacing.xs,
            ),
            minimumSize: const Size(0, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            textStyle: theme.textTheme.labelMedium,
          ),
        ),
      ),
    );
  }

  Future<void> _openJumpSheet() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Set<int> known = <int>{
      for (final Episode episode in _chronological) episode.number,
    };
    final int? number = await AppSheets.raw<int>(
      context,
      builder: (BuildContext sheetContext) => _JumpSheet(
        known: known,
        l10n: l10n,
        numbers: ref.read(appNumbersProvider),
      ),
    );
    if (number == null || !mounted) return;
    _jumpTo(number);
  }

  void _jumpTo(int number) {
    final int index = _chronological.indexWhere(
      (Episode episode) => episode.number == number,
    );
    if (index < 0) return;
    setState(() {
      _rangeIndex = index ~/ _episodesPerRange;
      _ascending = true;
      _highlightNumber = number;
    });
    _highlightTimer?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final BuildContext? target = _focusKey.currentContext;
      if (target == null || !target.mounted) return;
      await Scrollable.ensureVisible(
        target,
        duration: motionDuration(context, const Duration(milliseconds: 420)),
        curve: AppCurves.standard,
        alignment: 0.3,
      );
    });
    _highlightTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _highlightNumber = null);
    });
  }

  Widget _episodeTile(
    Episode episode,
    AnimeSummary summary,
    List<WatchProgress> progresses,
    AppLocalizations l10n, {
    bool last = false,
    bool focused = false,
  }) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double ratio = MediaQuery.devicePixelRatioOf(context);

    WatchProgress? current;
    for (final WatchProgress item in progresses) {
      if (item.episodeRef == episode.ref) {
        current = item;
        break;
      }
    }
    final bool started = current != null && !current.isWatched;
    final bool highlighted = started || focused;
    final String url = episode.thumbnailUrl ?? summary.coverUrl;

    final Widget thumbnail = ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.medium),
      child: SizedBox(
        width: 128,
        height: 72,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AppNetworkImage(
              url: url,
              radius: 0,
              cacheWidth: (128 * ratio).round(),
              cacheHeight: (72 * ratio).round(),
            ),
            if (episode.thumbnailUrl == null)
              Container(
                color: Colors.black.withValues(alpha: 0.45),
                alignment: Alignment.center,
                child: Text(
                  '${episode.number}',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            if (current != null)
              PositionedDirectional(
                start: 0,
                end: 0,
                bottom: 0,
                child: LinearProgressIndicator(
                  value: current.isWatched ? 1 : current.fraction,
                  minHeight: 3,
                  backgroundColor: Colors.transparent,
                  color: scheme.primary,
                ),
              ),
          ],
        ),
      ),
    );

    final Widget tile = InkWell(
      onTap: () => context.push(
        '/watch/${episode.ref.opaque}',
        extra: PlayerLaunch(anime: summary, episodeRef: episode.ref),
      ),
      onLongPress: () => _episodeActions(episode),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          children: [
            thumbnail,
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          ref
                              .watch(appNumbersProvider)
                              .text(l10n.episodeBadge(episode.number)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: current?.isWatched ?? false
                                ? scheme.onSurfaceVariant
                                : scheme.onSurface,
                          ),
                        ),
                      ),
                      if (last) ...[
                        const SizedBox(width: AppSpacing.xxs),
                        Container(
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest,
                            borderRadius: AppRadii.pillShape,
                          ),
                          child: Text(
                            l10n.finalEpisodeTag,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                      if (current?.isWatched ?? false) ...[
                        const SizedBox(width: AppSpacing.xxs),
                        Icon(
                          PhosphorIconsFill.checkCircle,
                          size: 16,
                          color: context.palette.statusOngoing,
                        ),
                      ],
                    ],
                  ),
                  if (episode.title != null &&
                      episode.title!.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      episode.title!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (episode.duration != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      l10n.durationMinutes(episode.duration!.inMinutes),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xxs),
            DownloadButton(anime: summary, episode: episode),
          ],
        ),
      ),
    );

    if (!highlighted) return tile;

    return Container(
      key: focused ? _focusKey : null,
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: focused ? 0.10 : 0.06),
        border: Border.all(
          color: scheme.primary.withValues(alpha: focused ? 0.7 : 0.6),
        ),
        borderRadius: AppRadii.largeShape,
      ),
      child: tile,
    );
  }

  Future<void> _episodeActions(Episode episode) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final WatchProgress? progress = ref
        .read(watchProgressRepositoryProvider)
        .progress(episode.ref);
    final bool watched = progress?.isWatched ?? false;

    final bool? mark = await AppSheets.raw<bool>(
      context,
      builder: (BuildContext context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: 32,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: AppRadii.pillShape,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            ListTile(
              leading: Icon(
                watched
                    ? PhosphorIconsRegular.xCircle
                    : PhosphorIconsRegular.checkCircle,
              ),
              title: Text(
                watched ? l10n.markUnwatched : l10n.markWatched,
                style: theme.textTheme.bodyLarge,
              ),
              onTap: () => Navigator.of(context).pop(!watched),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
        ),
      ),
    );

    if (mark == null || !mounted) return;
    await HapticFeedback.selectionClick();
    if (!mounted) return;
    final repo = ref.read(watchProgressRepositoryProvider);
    if (mark) {
      await repo.markWatched(episode.ref);
    } else {
      await repo.markUnwatched(episode.ref);
    }
  }

  /// The shelf reads on its own, after the page is painted: a slow suggestion
  /// lookup must never hold the details back.
  Widget _relatedShelf(AnimeRef animeRef, AppLocalizations l10n) {
    final List<AnimeSummary> items =
        ref.watch(relatedTitlesProvider(animeRef)).asData?.value ??
        const <AnimeSummary>[];
    if (items.isEmpty) return const SizedBox.shrink();
    return _related(items, l10n);
  }

  Widget _related(List<AnimeSummary> items, AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: l10n.relatedTitle),
        SizedBox(
          height: 215,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            itemCount: items.length,
            separatorBuilder: (BuildContext context, int index) =>
                const SizedBox(width: AppSpacing.sm),
            itemBuilder: (BuildContext context, int index) {
              final AnimeSummary item = items[index];
              return _RelatedCard(
                anime: item,
                onTap: () =>
                    context.push('/anime/${item.ref.opaque}', extra: item),
              );
            },
          ),
        ),
      ],
    );
  }


  static String _typeLabel(AppLocalizations l10n, AnimeType type) =>
      switch (type) {
        AnimeType.tv => l10n.typeTv,
        AnimeType.movie => l10n.typeMovie,
        AnimeType.ova => l10n.typeOva,
        AnimeType.ona => l10n.typeOna,
        AnimeType.special => l10n.typeSpecial,
        AnimeType.unknown => l10n.typeTv,
      };

  // ---------------------------------------------------------- known states

  Widget _loadingKnown(AnimeSummary summary) {
    return _shell(
      summary: summary,
      sliver: SliverToBoxAdapter(
        child: Transform.translate(
          offset: const Offset(0, -44),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _identity(summary, null),
              const Skeletonizer(
                ignorePointers: true,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  child: _DetailLines(),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: _EpisodeSkeletonList(),
              ),
              SizedBox(
                height:
                    MediaQuery.viewPaddingOf(context).bottom + AppSpacing.xl,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

typedef _WatchPlan = ({int number, EpisodeRef ref, bool started});

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool rtl = Directionality.of(context) == TextDirection.rtl;

    return Center(
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              color: scheme.surface.withValues(alpha: 0.35),
              child: Icon(
                rtl
                    ? PhosphorIconsRegular.arrowRight
                    : PhosphorIconsRegular.arrowLeft,
                size: 20,
                color: scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.busy = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  /// Draws a small ring in place of the icon while the action runs.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 52,
        height: 52,
        child: Material(
          color: scheme.surfaceContainerHighest,
          shape: const CircleBorder(),
          child: InkWell(
            onTap: busy ? null : onPressed,
            customBorder: const CircleBorder(),
            child: busy
                ? Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : Icon(
                    icon,
                    size: 22,
                    color: scheme.onSurfaceVariant,
                  ),
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status, required this.l10n});

  final AnimeStatus status;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    // An unknown status says nothing instead of pretending «قريباً».
    if (status == AnimeStatus.unknown) return const SizedBox.shrink();
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;

    final AppPalette palette = context.palette;
    final Color color = switch (status) {
      AnimeStatus.ongoing => palette.statusOngoing,
      AnimeStatus.completed => palette.textSecondary,
      AnimeStatus.upcoming => palette.statusUpcoming,
      AnimeStatus.paused => palette.statusPaused,
      AnimeStatus.unknown => palette.textSecondary,
    };
    final String label = switch (status) {
      AnimeStatus.ongoing => l10n.statusOngoing,
      AnimeStatus.completed => l10n.statusCompleted,
      AnimeStatus.upcoming => l10n.statusUpcoming,
      AnimeStatus.paused => l10n.statusPaused,
      AnimeStatus.unknown => l10n.statusUpcoming,
    };

    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: 4,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.18 : 0.12),
          borderRadius: AppRadii.pillShape,
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _TypePill extends StatelessWidget {
  const _TypePill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.12),
        borderRadius: AppRadii.pillShape,
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: scheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _RelatedCard extends StatelessWidget {
  const _RelatedCard({required this.anime, required this.onTap});

  final AnimeSummary anime;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double ratio = MediaQuery.devicePixelRatioOf(context);

    return SizedBox(
      width: _posterWidth,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Hero(
              tag: 'anime-cover:${anime.ref.opaque}',
              child: AppNetworkImage(
                url: anime.coverUrl,
                width: _posterWidth,
                height: _posterHeight,
                radius: AppRadii.medium,
                cacheWidth: (_posterWidth * ratio).round(),
                cacheHeight: (_posterHeight * ratio).round(),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            AppTitleText(
              anime.title,
              maxLines: 2,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurface,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailLines extends StatelessWidget {
  const _DetailLines();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _line(scheme, width: 240),
        const SizedBox(height: AppSpacing.xs),
        _line(scheme, width: 180),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            _line(scheme, width: 120, height: 44, radius: AppRadii.pill),
            const SizedBox(width: AppSpacing.sm),
            _line(scheme, width: 44, height: 44, radius: AppRadii.pill),
            const SizedBox(width: AppSpacing.sm),
            _line(scheme, width: 44, height: 44, radius: AppRadii.pill),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        _line(scheme, width: 90),
        const SizedBox(height: AppSpacing.xs),
        _line(scheme, width: double.infinity),
        const SizedBox(height: AppSpacing.xxs),
        _line(scheme, width: double.infinity),
      ],
    );
  }

  Widget _line(
    ColorScheme scheme, {
    required double width,
    double height = 12,
    double radius = AppSpacing.xxs,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class _EpisodeSkeletonList extends StatelessWidget {
  const _EpisodeSkeletonList();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Skeletonizer(
      ignorePointers: true,
      child: Column(
        children: [
          for (int index = 0; index < 5; index++)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              child: Row(
                children: [
                  Container(
                    width: 128,
                    height: 72,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(AppRadii.medium),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 100,
                          height: 12,
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Container(
                          width: 160,
                          height: 10,
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DetailsSkeleton extends StatelessWidget {
  const _DetailsSkeleton();

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: Stack(
        children: [
          Skeletonizer(
            ignorePointers: true,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                Container(
                  height: MediaQuery.sizeOf(context).height * 0.35,
                  color: scheme.surfaceContainerHighest,
                ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: _posterWidth,
                        height: _posterHeight,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: AppRadii.largeShape,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              height: 22,
                              width: 200,
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Container(
                              height: 12,
                              width: 140,
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const _DetailLines(),
                const _EpisodeSkeletonList(),
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xs),
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: ClipOval(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                    child: IconButton(
                      onPressed: () => context.canPop()
                          ? context.pop()
                          : context.go(AppRoutes.latest),
                      tooltip: l10n.backLabel,
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black.withValues(alpha: 0.3),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(PhosphorIconsRegular.arrowLeft),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks for an episode number and answers with it, or null.
class _JumpSheet extends StatefulWidget {
  const _JumpSheet({
    required this.known,
    required this.l10n,
    required this.numbers,
  });

  final Set<int> known;
  final AppLocalizations l10n;
  final AppNumbers numbers;

  @override
  State<_JumpSheet> createState() => _JumpSheetState();
}

class _JumpSheetState extends State<_JumpSheet> {
  final TextEditingController _controller = TextEditingController();
  bool _invalid = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final int? number = parseEpisodeNumber(_controller.text);
    if (number == null || !widget.known.contains(number)) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.of(context).pop(number);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return SafeArea(
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          MediaQuery.viewInsetsOf(context).bottom + AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              width: 32,
              height: 4,
              margin: const EdgeInsets.only(bottom: AppSpacing.md),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: AppRadii.pillShape,
              ),
            ),
            Text(
              widget.l10n.jumpToEpisode,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.go,
              onChanged: (_) {
                if (_invalid) setState(() => _invalid = false);
              },
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: widget.l10n.episodeNumberField,
                errorText: _invalid ? widget.l10n.jumpEpisodeMissing : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadii.medium),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(onPressed: _submit, child: Text(widget.l10n.goAction)),
            const SizedBox(height: AppSpacing.xs),
          ],
        ),
      ),
    );
  }
}
