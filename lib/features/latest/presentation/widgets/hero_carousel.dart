import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/failures/anime_failure.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/theme/app_palette.dart';
import 'package:anilord/core/utils/motion.dart';
import 'package:anilord/core/utils/parallax.dart';
import 'package:anilord/core/widgets/app_network_image.dart';
import 'package:anilord/core/widgets/app_title_text.dart';
import 'package:anilord/core/widgets/balanced_text.dart';
import 'package:anilord/core/widgets/card_actions.dart';
import 'package:anilord/core/widgets/rating_star.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/library/presentation/library_labels.dart';
import 'package:anilord/features/library/presentation/widgets/library_sheet.dart';
import 'package:anilord/features/player/domain/player_launch.dart';

/// The hero at the top of the Latest tab: a poster carousel built on
/// `carousel_slider` over a blurred backdrop of the current title.
///
/// Posters are shown in their native 2:3 shape, so nothing is stretched. The
/// hero advances every ten seconds and pauses while the reader is touching it,
/// while the tab is off screen, or while the app is in the background.
class HeroCarousel extends ConsumerStatefulWidget {
  const HeroCarousel({required this.items, this.parallax, super.key});

  final List<AnimeSummary> items;

  /// The Latest page's scroll offset; the backdrop moves at 30% of it inside
  /// its own layer, so the artwork trails the page without a relayout.
  final ValueListenable<double>? parallax;

  @override
  ConsumerState<HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends ConsumerState<HeroCarousel>
    with WidgetsBindingObserver {
  static const Duration _interval = Duration(seconds: 10);
  static const Duration _slide = Duration(milliseconds: 700);

  final CarouselSliderController _controller = CarouselSliderController();

  Timer? _timer;
  Timer? _scrollTimer;
  int _index = 0;
  bool _touching = false;
  bool _visible = true;
  bool _inView = true;

  /// The page is moving under the finger; rotation waits until it stops, so
  /// the hero never animates two things at once.
  bool _scrolling = false;

  bool get _autoplay =>
      widget.items.length > 1 &&
      !_touching &&
      !_scrolling &&
      _visible &&
      _inView &&
      (ModalRoute.of(context)?.isCurrent ?? true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.parallax?.addListener(_onScroll);
    _restart();
  }

  void _onScroll() {
    _scrolling = true;
    _stop();
    _scrollTimer?.cancel();
    _scrollTimer = Timer(const Duration(milliseconds: 900), () {
      _scrolling = false;
      _restart();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    _restart();
  }

  @override
  void didUpdateWidget(covariant HeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.parallax != widget.parallax) {
      oldWidget.parallax?.removeListener(_onScroll);
      widget.parallax?.addListener(_onScroll);
    }
    if (_index >= widget.items.length) _index = 0;
    // A rebuild of the page that leaves the same titles in place must not
    // restart the rotation; only a new set does.
    if (listEquals(oldWidget.items, widget.items)) return;
    _restart();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visible = state == AppLifecycleState.resumed;
    _restart();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.parallax?.removeListener(_onScroll);
    _timer?.cancel();
    _scrollTimer?.cancel();
    super.dispose();
  }

  void _restart() {
    _timer?.cancel();
    if (!_autoplay) return;
    _timer = Timer(_interval, _advance);
  }

  Future<void> _advance() async {
    if (!mounted || widget.items.isEmpty) return;
    // A hidden tab keeps its widgets alive; its rotation must not keep
    // animating behind the screen the person is actually looking at.
    if (!TickerMode.valuesOf(context).enabled) {
      _restart();
      return;
    }
    await _controller.nextPage(duration: _slide, curve: Curves.easeInOutCubic);
    _restart();
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _precache() {
    final int count = widget.items.length;
    if (count < 2) return;
    for (final int offset in <int>[-1, 1]) {
      final AnimeSummary neighbour =
          widget.items[(_index + offset + count) % count];
      final String url = neighbour.coverUrl.isNotEmpty
          ? neighbour.coverUrl
          : (neighbour.bannerUrl ?? '');
      if (url.isEmpty) continue;
      unawaited(precacheImage(CachedNetworkImageProvider(url), context));
    }
  }

  /// Starts the saved episode straight away, or the first episode when the
  /// title has never been opened.
  Future<void> _watch(AnimeSummary item) async {
    final WatchProgress? progress = ref
        .read(watchProgressRepositoryProvider)
        .continueEpisode(item.ref);
    EpisodeRef? target = progress?.episodeRef;

    if (target == null) {
      try {
        final List<Episode> episodes = await ref
            .read(animeRepositoryProvider)
            .episodes(item.ref);
        if (episodes.isEmpty) {
          if (mounted) _openDetails(item);
          return;
        }
        final List<Episode> sorted = <Episode>[...episodes]
          ..sort((Episode a, Episode b) => a.number.compareTo(b.number));
        target = sorted.first.ref;
      } on AnimeFailure {
        if (mounted) _openDetails(item);
        return;
      }
    }

    if (!mounted) return;
    context.push(
      '/watch/${target.opaque}',
      extra: PlayerLaunch(anime: item, episodeRef: target),
    );
  }

  void _openDetails(AnimeSummary item) =>
      context.push('/anime/${item.ref.opaque}', extra: item);

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();

    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Size screen = MediaQuery.sizeOf(context);
    final double topInset = MediaQuery.viewPaddingOf(context).top;
    final double height = (screen.height * 0.6).clamp(420.0, 600.0);

    // The poster keeps its 2:3 shape; the bottom block is reserved first so
    // nothing ever sits on top of the artwork.
    const double textBlock = 192;
    final double available = height - topInset - textBlock - 12;
    double posterHeight = (screen.width * 0.62) * 1.5;
    if (posterHeight > available) posterHeight = available;
    posterHeight = posterHeight.clamp(170.0, 430.0);
    final double posterWidth = posterHeight * 2 / 3;
    final double viewport = (posterWidth / screen.width).clamp(0.4, 0.72);

    final AnimeSummary item = widget.items[_index];
    final LibraryEntry? entry = _entryOf(item);
    final String backdrop = item.coverUrl.isNotEmpty
        ? item.coverUrl
        : (item.bannerUrl ?? '');

    return VisibilityDetector(
      key: const ValueKey<String>('hero-visibility'),
      onVisibilityChanged: (VisibilityInfo info) {
        final bool inView = info.visibleFraction > 0.02;
        if (inView == _inView) return;
        _inView = inView;
        // The rotation picks up again from the same slide: nothing jumps.
        _restart();
      },
      child: SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          // Heavily blurred backdrop, crossfading with the current poster.
          RepaintBoundary(child: _backdrop(backdrop, screen.width, height)),
          ColoredBox(color: Colors.black.withValues(alpha: 0.52)),
          // Keeps the status icons legible.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Color(0x99000000), Colors.transparent],
                stops: <double>[0, 0.32],
              ),
            ),
          ),
          // Melts the artwork into the page colour of the current mode.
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
                stops: const <double>[0.45, 0.9, 1],
              ),
            ),
          ),
          const AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: SizedBox.shrink(),
          ),
          PositionedDirectional(
            start: 0,
            end: 0,
            top: topInset + AppSpacing.xs,
            child: Listener(
              onPointerDown: (_) {
                _touching = true;
                _stop();
              },
              onPointerUp: (_) {
                _touching = false;
                _restart();
              },
              onPointerCancel: (_) {
                _touching = false;
                _restart();
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SizedBox(
                    height: posterHeight,
                    child: CarouselSlider.builder(
                      carouselController: _controller,
                      itemCount: widget.items.length,
                      options: CarouselOptions(
                        height: posterHeight,
                        viewportFraction: viewport,
                        padEnds: true,
                        enlargeCenterPage: true,
                        enlargeStrategy: CenterPageEnlargeStrategy.scale,
                        enlargeFactor: 0.18,
                        pageSnapping: true,
                        autoPlay: false,
                        onPageChanged: (int index, CarouselPageChangedReason _) {
                          setState(() => _index = index);
                          _precache();
                          _restart();
                        },
                      ),
                      itemBuilder:
                          (BuildContext context, int index, int pageIndex) {
                            final AnimeSummary card = widget.items[index];
                            return _Poster(
                              item: card,
                              width: posterWidth,
                              height: posterHeight,
                              onTap: () => _openDetails(card),
                              onLongPress: () {
                                unawaited(cardLongPressHaptic());
                                unawaited(showHeroActions(context, ref, card));
                              },
                            );
                          },
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _caption(item, l10n, theme, scheme),
                  const SizedBox(height: AppSpacing.xs),
                  _actions(item, entry, l10n, theme, scheme),
                  const SizedBox(height: AppSpacing.xs),
                  _dots(scheme),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }

  /// The blurred artwork, translated at 30% of the page's scroll inside its
  /// own repaint boundary. Under reduce-motion it simply stays still.
  Widget _backdrop(String url, double width, double height) {
    final Widget image = AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      child: ClipRect(
        key: ValueKey<int>(_index),
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: AppNetworkImage(
            url: url,
            width: width,
            height: height,
            radius: 0,
            fadeIn: false,
            alignment: Alignment.topCenter,
          ),
        ),
      ),
    );
    final ValueListenable<double>? parallax = widget.parallax;
    if (parallax == null || prefersReducedMotion(context)) return image;
    return ValueListenableBuilder<double>(
      valueListenable: parallax,
      child: image,
      builder: (BuildContext context, double offset, Widget? child) {
        return Transform.translate(
          offset: Offset(0, parallaxShift(offset, height)),
          child: child,
        );
      },
    );
  }

  LibraryEntry? _entryOf(AnimeSummary item) {
    final List<LibraryEntry> entries =
        ref.watch(libraryEntriesProvider).asData?.value ??
        const <LibraryEntry>[];
    for (final LibraryEntry entry in entries) {
      if (entry.animeRef == item.ref) return entry;
    }
    return null;
  }

  Widget _caption(
    AnimeSummary item,
    AppLocalizations l10n,
    ThemeData theme,
    ColorScheme scheme,
  ) {
    final String genres = item.genres.take(3).join(' • ');
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      switchInCurve: AppCurves.standard,
      switchOutCurve: AppCurves.standard,
      transitionBuilder: (Widget child, Animation<double> animation) =>
          FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
      child: Column(
        key: ValueKey<int>(_index),
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: BalancedText(
              AppTitleText.isolate(item.title),
              textAlign: TextAlign.center,
              maxLines: 2,
              textDirection: AppTitleText.directionOf(item.title),
              semanticsLabel: item.title,
              style: theme.textTheme.titleLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
          ),
          if (genres.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Text(
                genres,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: Colors.white.withValues(alpha: 0.72),
                ),
              ),
            ),
          ],
          if (item.rating != null) ...<Widget>[
            const SizedBox(height: 6),
            RatingStar(
              rating: item.rating,
              size: 13,
              color: scheme.primary,
              valueStyle: theme.textTheme.labelMedium?.copyWith(
                color: Colors.white,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _actions(
    AnimeSummary item,
    LibraryEntry? entry,
    AppLocalizations l10n,
    ThemeData theme,
    ColorScheme scheme,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        FilledButton.icon(
          onPressed: () => _watch(item),
          icon: const Icon(PhosphorIconsFill.play, size: 16),
          label: Text(l10n.heroWatchNow),
          style: FilledButton.styleFrom(
            backgroundColor: scheme.primary,
            foregroundColor: scheme.onPrimary,
            minimumSize: const Size(0, 46),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            shape: const RoundedRectangleBorder(
              borderRadius: AppRadii.pillShape,
            ),
            textStyle: theme.textTheme.labelLarge,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        SizedBox(
          width: 46,
          height: 46,
          child: Material(
            color: Colors.white.withValues(alpha: 0.16),
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => showLibrarySheet(context, item),
              customBorder: const CircleBorder(),
              child: Icon(
                entry == null
                    ? PhosphorIconsRegular.plus
                    : entry.section.activeIcon,
                size: 20,
                color: entry == null ? Colors.white : scheme.primary,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _dots(ColorScheme scheme) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (int i = 0; i < widget.items.length; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: AppCurves.standard,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == _index ? 16 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == _index
                  ? scheme.primary
                  : Colors.white.withValues(alpha: 0.4),
              borderRadius: AppRadii.pillShape,
            ),
          ),
      ],
    );
  }
}

const double _posterRadius = 20;

class _Poster extends StatelessWidget {
  const _Poster({
    required this.item,
    required this.width,
    required this.height,
    required this.onTap,
    required this.onLongPress,
  });

  final AnimeSummary item;
  final double width;
  final double height;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final double ratio = MediaQuery.devicePixelRatioOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        behavior: HitTestBehavior.opaque,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_posterRadius),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Hero(
            tag: 'hero-poster:${item.ref.opaque}',
            child: AppNetworkImage(
              url: item.coverUrl,
              width: width,
              height: height,
              radius: _posterRadius,
              fadeIn: true,
              cacheWidth: (width * ratio).round(),
            ),
          ),
        ),
      ),
    );
  }
}
