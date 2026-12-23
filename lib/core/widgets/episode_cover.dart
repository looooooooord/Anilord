import 'dart:ui' show ImageFilter;

import 'package:anilord/core/sources/support/cover_placeholder.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// One cache entry per distinct fallback set, so a card or list row keeps the
/// same resolved artwork across rebuilds and never flickers between sources.
class _ResolvedChoice {
  const _ResolvedChoice(this.candidates, this.posterIndex);

  final List<String> candidates;
  final int posterIndex;
}

/// The shared episode image used everywhere an episode cover appears.
///
/// Fallback chain (in order): the episode's own cover, the work's wide image
/// (banner or landscape image), the work's poster, then a neutral placeholder.
/// Known source placeholders, failed URLs and images detected as tiny/blank
/// are skipped. The slot size is never changed, and a portrait poster in a
/// wide slot is fitted without stretching.
class EpisodeCover extends StatefulWidget {
  const EpisodeCover({
    super.key,
    this.episodeUrl,
    this.wideUrl,
    this.posterUrl,
    this.sourceId,
    this.animeKey,
    this.width,
    this.height,
    this.radius = AppRadii.medium,
    this.cacheWidth,
    this.cacheHeight,
    this.fadeIn = true,
    this.alignment = Alignment.topCenter,
  });

  /// The episode's own still, when the source publishes one.
  final String? episodeUrl;

  /// The work's wide image (banner or landscape artwork).
  final String? wideUrl;

  /// The work's portrait poster.
  final String? posterUrl;

  /// The catalogue id, used by the placeholder detector.
  final String? sourceId;

  /// The title key, used to detect one image repeated across many titles.
  final String? animeKey;

  final double? width;
  final double? height;
  final double radius;
  final int? cacheWidth;
  final int? cacheHeight;
  final bool fadeIn;
  final Alignment alignment;

  /// Resolves the ordered, valid list of candidate URLs for a cover.
  static List<String> resolveCandidates({
    String? episodeUrl,
    String? wideUrl,
    String? posterUrl,
    String? sourceId,
    String? animeKey,
  }) {
    final CoverPlaceholderDetector detector = CoverPlaceholderDetector.instance;
    final List<String> out = <String>[];
    void add(String? url) {
      final String clean = url?.trim() ?? '';
      if (clean.isEmpty) return;
      if (out.contains(clean)) return;
      if (detector.isKnownBad(clean, sourceId: sourceId, animeKey: animeKey)) {
        return;
      }
      out.add(clean);
    }

    add(episodeUrl);
    add(wideUrl);
    add(posterUrl);
    return out;
  }

  /// A stable resolution keyed by the three URLs and the source.
  static _ResolvedChoice _resolve({
    String? episodeUrl,
    String? wideUrl,
    String? posterUrl,
    String? sourceId,
    String? animeKey,
  }) {
    final String key =
        '${_c(episodeUrl)}|${_c(wideUrl)}|${_c(posterUrl)}|'
        '${sourceId ?? ''}|${animeKey ?? ''}';
    final _ResolvedChoice? cached = _cache[key];
    if (cached != null) return cached;
    final List<String> candidates = resolveCandidates(
      episodeUrl: episodeUrl,
      wideUrl: wideUrl,
      posterUrl: posterUrl,
      sourceId: sourceId,
      animeKey: animeKey,
    );
    final String poster = _c(posterUrl);
    final int posterIndex = poster.isEmpty ? -1 : candidates.indexOf(poster);
    final _ResolvedChoice resolved = _ResolvedChoice(candidates, posterIndex);
    if (_cache.length > 400) _cache.clear();
    _cache[key] = resolved;
    return resolved;
  }

  static final Map<String, _ResolvedChoice> _cache =
      <String, _ResolvedChoice>{};

  /// Clears the resolved-choice cache; tests call it between cases.
  static void clearCache() => _cache.clear();

  static String _c(String? value) => value?.trim() ?? '';

  /// True when a URL failed earlier and will not be retried as a candidate.
  static bool isFailed(String? url) =>
      CoverPlaceholderDetector.instance.hasFailed(url);

  @override
  State<EpisodeCover> createState() => _EpisodeCoverState();
}

class _EpisodeCoverState extends State<EpisodeCover> {
  int _failedCount = 0;
  List<String> _candidates = const <String>[];
  String _posterUrl = '';

  @override
  void initState() {
    super.initState();
    _capture();
  }

  void _capture() {
    final _ResolvedChoice choice = EpisodeCover._resolve(
      episodeUrl: widget.episodeUrl,
      wideUrl: widget.wideUrl,
      posterUrl: widget.posterUrl,
      sourceId: widget.sourceId,
      animeKey: widget.animeKey,
    );
    _candidates = List<String>.of(choice.candidates);
    _posterUrl = EpisodeCover._c(widget.posterUrl);
  }

  @override
  void didUpdateWidget(covariant EpisodeCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.episodeUrl != widget.episodeUrl ||
        oldWidget.wideUrl != widget.wideUrl ||
        oldWidget.posterUrl != widget.posterUrl ||
        oldWidget.sourceId != widget.sourceId) {
      _failedCount = 0;
      _capture();
    }
  }

  void _onError(String url) {
    CoverPlaceholderDetector.instance.markFailed(url);
    EpisodeCover._cache.clear();
    if (!mounted) return;
    setState(() => _failedCount++);
  }

  @override
  Widget build(BuildContext context) {
    final List<String> candidates = _candidates;
    final String? current = _failedCount < candidates.length
        ? candidates[_failedCount]
        : null;
    final bool usingPoster = current != null && current == _posterUrl;
    final bool hasPoster = (widget.posterUrl ?? '').trim().isNotEmpty;

    Widget placeholder() => const _NeutralPlaceholder();

    if (current == null) {
      return _slot(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.radius),
          child: SizedBox(
            width: widget.width,
            height: widget.height,
            child: placeholder(),
          ),
        ),
      );
    }

    final Widget image;
    if (usingPoster && !hasPoster) {
      image = placeholder();
    } else if (usingPoster) {
      image = _PosterInWideSlot(
        key: ValueKey<String>('poster:$current'),
        url: current,
        width: widget.width,
        height: widget.height,
        radius: widget.radius,
        cacheWidth: widget.cacheWidth,
        cacheHeight: widget.cacheHeight,
        fadeIn: widget.fadeIn,
        alignment: widget.alignment,
        onError: () => _onError(current),
        placeholder: placeholder,
      );
    } else {
      image = AppNetworkImage(
        key: ValueKey<String>('cover:$current'),
        url: current,
        width: widget.width,
        height: widget.height,
        radius: widget.radius,
        cacheWidth: widget.cacheWidth,
        cacheHeight: widget.cacheHeight,
        fadeIn: widget.fadeIn,
        alignment: widget.alignment,
        onError: (Object error) => _onError(current),
        placeholder: placeholder(),
      );
    }

    // A soft crossfade when the resolved image changes (for example when the
    // real cover arrives later); the slot size is fixed by the wrapper.
    return _slot(
      child: AnimatedSwitcher(
        duration: widget.fadeIn
            ? const Duration(milliseconds: 220)
            : Duration.zero,
        switchInCurve: AppCurves.standard,
        switchOutCurve: AppCurves.standard,
        layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
          fit: StackFit.passthrough,
          alignment: Alignment.center,
          children: <Widget>[...previous, ?current],
        ),
        child: KeyedSubtree(
          key: ValueKey<String>('${current}_$_failedCount'),
          child: image,
        ),
      ),
    );
  }

  Widget _slot({required Widget child}) {
    if (widget.width == null && widget.height == null) return child;
    return SizedBox(width: widget.width, height: widget.height, child: child);
  }
}

/// A portrait poster placed in a wide slot. For moderate ratios it uses a
/// top-center cover fit (never stretched). For extreme wide slots the crop
/// would cut too much, so the poster sits centered at its own ratio over a
/// soft, darkened, blurred copy of itself filling the slot.
class _PosterInWideSlot extends StatelessWidget {
  const _PosterInWideSlot({
    required this.url,
    required this.width,
    required this.height,
    required this.radius,
    required this.cacheWidth,
    required this.cacheHeight,
    required this.fadeIn,
    required this.alignment,
    required this.onError,
    required this.placeholder,
    super.key,
  });

  final String url;
  final double? width;
  final double? height;
  final double radius;
  final int? cacheWidth;
  final int? cacheHeight;
  final bool fadeIn;
  final Alignment alignment;
  final VoidCallback onError;
  final Widget Function() placeholder;

  static const double _posterRatio = 2 / 3;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double slotWidth =
            width ?? (constraints.hasBoundedWidth ? constraints.maxWidth : 0);
        final double slotHeight =
            height ??
            (constraints.hasBoundedHeight ? constraints.maxHeight : 0);
        if (slotWidth <= 0 || slotHeight <= 0) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: SizedBox(
              width: width,
              height: height,
              child: AppNetworkImage(
                url: url,
                radius: 0,
                fadeIn: fadeIn,
                alignment: alignment,
                cacheWidth: cacheWidth,
                cacheHeight: cacheHeight,
                onError: (Object error) => onError(),
                placeholder: placeholder(),
              ),
            ),
          );
        }
        final double slotRatio = slotWidth / slotHeight;
        // A wide slot where cover-fit would keep less than half the poster's
        // width is an extreme crop: show the whole poster over a soft copy.
        final bool extreme = slotRatio > _posterRatio * 2.1;
        if (!extreme) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: SizedBox(
              width: slotWidth,
              height: slotHeight,
              child: AppNetworkImage(
                url: url,
                radius: 0,
                fadeIn: fadeIn,
                alignment: alignment,
                cacheWidth: cacheWidth,
                cacheHeight: cacheHeight,
                onError: (Object error) => onError(),
                placeholder: placeholder(),
              ),
            ),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: SizedBox(
            width: slotWidth,
            height: slotHeight,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                  child: AppNetworkImage(
                    url: url,
                    radius: 0,
                    fadeIn: fadeIn,
                    alignment: alignment,
                    cacheWidth: cacheWidth,
                    cacheHeight: cacheHeight,
                    onError: (Object error) => onError(),
                    placeholder: placeholder(),
                  ),
                ),
                const _PosterDim(),
                Center(
                  child: AspectRatio(
                    aspectRatio: _posterRatio,
                    child: AppNetworkImage(
                      url: url,
                      radius: 0,
                      fadeIn: fadeIn,
                      alignment: Alignment.topCenter,
                      cacheWidth: cacheWidth,
                      cacheHeight: cacheHeight,
                      onError: (Object error) => onError(),
                      placeholder: placeholder(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// A very light dark wash over the blurred poster copy so the centered poster
/// stays readable without hiding the background.
class _PosterDim extends StatelessWidget {
  const _PosterDim();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.mediaScrim.withValues(alpha: 0.38),
    ),
  );
}

/// The neutral block used when no candidate image exists. It keeps the exact
/// slot size and never shows a broken-image icon.
class _NeutralPlaceholder extends StatelessWidget {
  const _NeutralPlaceholder();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          AppIcons.image,
          size: 22,
          color: scheme.onSurfaceVariant.withValues(alpha: 0.45),
        ),
      ),
    );
  }
}
