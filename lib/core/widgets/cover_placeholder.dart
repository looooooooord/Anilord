import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/images/cover_art.dart';

/// What stands in for a cover while it loads, in three tiers: the cover's own
/// tiny picture scaled up (the upscale itself is the soft blur), then a soft
/// gradient of its colours, then a calm neutral tint. It is never empty and
/// never transparent, so a card can never flash a hole.
class CoverPlaceholder extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final CoverArt? art = url.isEmpty
        ? null
        : ref.watch(coverArtProvider(url)).value;
    final Widget content = _content(theme, art);
    if (borderRadius == null) return content;
    return ClipRRect(borderRadius: borderRadius!, child: content);
  }

  Widget _content(ThemeData theme, CoverArt? art) {
    final Uint8List? thumb = art?.thumb;
    if (thumb != null && thumb.isNotEmpty) {
      return SizedBox(
        width: width,
        height: height,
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
      width: width,
      height: height,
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
  // At most two extractions at a time, and only for covers something asked
  // to show.
  while (_extracting >= 2) {
    await Future<void>.delayed(const Duration(milliseconds: 80));
  }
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
