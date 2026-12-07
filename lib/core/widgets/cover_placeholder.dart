import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/images/cover_art.dart';

/// What stands in for a cover while it loads, in three tiers: the cover's own
/// tiny picture scaled up (the upscale itself is the soft blur), then a soft
/// gradient of its colours, then a calm neutral tint. It is never empty and
/// never transparent, so a card can never flash a hole.
///
/// The artwork is derived only after the card has stayed on screen for a
/// moment. Fast scrolling used to start a download and a disk write for every
/// cover that flew past; those requests were the bulk of the work that made
/// the feed freeze.
class CoverPlaceholder extends ConsumerStatefulWidget {
  const CoverPlaceholder({
    required this.url,
    this.width,
    this.height,
    this.borderRadius,
    super.key,
  });

  final String url;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;

  @override
  ConsumerState<CoverPlaceholder> createState() => _CoverPlaceholderState();
}

class _CoverPlaceholderState extends ConsumerState<CoverPlaceholder> {
  static const Duration _settle = Duration(milliseconds: 250);

  Timer? _timer;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(CoverPlaceholder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _ready = false;
      _schedule();
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (widget.url.isEmpty) return;
    _timer = Timer(_settle, () {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final CoverArt? art = _ready && widget.url.isNotEmpty
        ? ref.watch(coverArtProvider(widget.url)).value
        : null;
    final Widget content = _content(theme, art);
    final BorderRadius? shape = widget.borderRadius;
    if (shape == null) return content;
    return ClipRRect(borderRadius: shape, child: content);
  }

  Widget _content(ThemeData theme, CoverArt? art) {
    final Uint8List? thumb = art?.thumb;
    if (thumb != null && thumb.isNotEmpty) {
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: Image.memory(
          thumb,
          fit: BoxFit.cover,
          // The tiny picture is stretched by the GPU: cheap, and already soft
          // enough that no blur filter is needed anywhere.
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          excludeFromSemantics: true,
          errorBuilder: (BuildContext context, Object error, StackTrace? _) =>
              _gradient(theme, art),
        ),
      );
    }
    return _gradient(theme, art);
  }

  Widget _gradient(ThemeData theme, CoverArt? art) {
    final ColorScheme scheme = theme.colorScheme;
    final List<Color> colors = art == null
        ? const <Color>[]
        : coverGradient(art.colors, theme.brightness);
    final List<Color> stops = colors.isNotEmpty
        ? colors
        : <Color>[
            scheme.surfaceContainerHighest,
            Color.alphaBlend(
              scheme.onSurface.withValues(alpha: 0.06),
              scheme.surfaceContainerHighest,
            ),
          ];
    return Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: stops,
        ),
      ),
    );
  }
}

/// The resolved artwork for a cover, so a warm cache answers before the first
/// frame. The provider itself is what the placeholder reads; this alias keeps
/// call sites readable.
final coverArtProvider = FutureProvider.autoDispose.family<CoverArt?, String>((
  Ref ref,
  String url,
) async {
  if (url.isEmpty) return null;
  final CoverArtCache cache = await ref.watch(coverArtCacheProvider.future);
  final CoverArt? known = cache.peek(url);
  if (known != null) return known;
  final CoverArt? stored = await cache.read(url);
  if (stored != null) return stored;
  // A card that scrolled away has nothing to show: drop its turn instead of
  // downloading a picture nobody will look at.
  bool disposed = false;
  ref.onDispose(() => disposed = true);
  // At most two extractions at a time, and only for covers something asked
  // to show.
  while (_extracting >= 2) {
    if (disposed) return null;
    await Future<void>.delayed(const Duration(milliseconds: 80));
  }
  if (disposed) return null;
  _extracting++;
  try {
    final CoverArt? art = await ref.watch(coverArtLoaderProvider).load(url);
    if (art == null) return null;
    await cache.write(url, art);
    return art;
  } finally {
    _extracting--;
  }
});

int _extracting = 0;
