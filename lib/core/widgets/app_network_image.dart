import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/images/image_cache_manager.dart';
import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/core/widgets/cover_placeholder.dart';
import 'package:anilord/core/theme/app_tokens.dart';

/// Every network image in the app: a soft fade-in, a calm surface block while
/// it loads, and the same block with a muted mark if it fails. Never a broken
/// image, never a spinner.
class AppNetworkImage extends ConsumerWidget {
  const AppNetworkImage({
    required this.url,
    this.headers = const <String, String>{},
    this.width,
    this.height,
    this.radius = AppRadii.medium,
    this.cacheWidth,
    this.cacheHeight,
    this.fadeIn = true,
    this.alignment = Alignment.center,
    this.placeholderColor,
    super.key,
  });

  final String url;

  /// Headers the media host requires, when the model provides them.
  final Map<String, String> headers;
  final double? width;
  final double? height;
  final double radius;

  /// Decode width, sized for the slot so memory stays low.
  final int? cacheWidth;

  /// Kept for callers that know only the height. It is treated as a decode
  /// width too: giving the codec both dimensions squeezes the picture and
  /// defeats `BoxFit.cover`.
  final int? cacheHeight;
  final bool fadeIn;
  final Alignment alignment;

  /// The block shown while the picture loads; the artwork's own soft tint
  /// when the caller has one, the neutral surface otherwise.
  final Color? placeholderColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final BorderRadius shape = BorderRadius.circular(radius);
    // Data saver decodes covers at a smaller size; the frame is unchanged.
    final bool saver = ref.watch(dataSaverActiveProvider);
    int? scaled(int? value) =>
        value == null || !saver ? value : (value * 0.6).round();
    // One decoded dimension only: `memCacheWidth`. Passing both makes the
    // codec resize to a fixed width AND height, which squeezes the picture
    // and defeats BoxFit.cover.
    final int? targetWidth = scaled(cacheWidth ?? cacheHeight);
    // Dark and black surfaces need a hairline to separate a poster from the
    // page; light already separates it. The border sits inside the same
    // frame and radius, so the layout is unchanged.
    final bool hairline = Theme.of(context).brightness == Brightness.dark;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    Widget framed(Widget child) => Container(
      foregroundDecoration: hairline
          ? BoxDecoration(
              borderRadius: shape,
              border: Border.all(
                color: scheme.onSurface.withValues(alpha: 0.1),
                width: 0.8,
              ),
            )
          : null,
      child: child,
    );
    if (url.isEmpty) {
      return ClipRRect(
        borderRadius: shape,
        child: framed(_ImageBlock(width: width, height: height, failed: true)),
      );
    }
    return ClipRRect(
      borderRadius: shape,
      child: framed(CachedNetworkImage(
        imageUrl: url,
        cacheManager: AppImageCacheManager.instance,
        httpHeaders: headers,
        width: width,
        height: height,
        fit: BoxFit.cover,
        alignment: alignment,
        memCacheWidth: targetWidth,
        fadeInDuration: fadeIn
            ? const Duration(milliseconds: 250)
            : Duration.zero,
        placeholder: (BuildContext context, String url) => placeholderColor !=
                null
            ? _ImageBlock(
                width: width,
                height: height,
                color: placeholderColor,
              )
            // The cover's own soft tint, then its colours, then neutral: a
            // placeholder that is never an empty box.
            : CoverPlaceholder(url: url, width: width, height: height),
        errorWidget: (BuildContext context, String url, Object error) =>
            _ImageBlock(
              width: width,
              height: height,
              failed: true,
              color: placeholderColor,
            ),
      )),
    );
  }
}

/// The calm surface block used while an image loads or after it fails.
class _ImageBlock extends StatelessWidget {
  const _ImageBlock({
    this.width,
    this.height,
    this.failed = false,
    this.color,
  });

  final double? width;
  final double? height;
  final bool failed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: width,
      height: height,
      child: ColoredBox(
        color: color ?? scheme.surfaceContainerHighest,
        child: failed
            ? Center(
                child: Icon(
                  PhosphorIconsRegular.image,
                  size: AppIconSizes.small,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                ),
              )
            : null,
      ),
    );
  }
}

/// A plain surface block mirroring a slot, used inside skeletons.
class SurfaceBlock extends StatelessWidget {
  const SurfaceBlock({
    this.width,
    this.height,
    this.radius = AppRadii.medium,
    super.key,
  });

  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
