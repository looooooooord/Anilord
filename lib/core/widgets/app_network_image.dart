import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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
    this.fit = BoxFit.cover,
    this.onError,
    this.placeholder,
    super.key,
  });

  final String url;

  /// Headers the media host requires, when the model provides them.
  final Map<String, String> headers;
  final double? width;
  final double? height;
  final double radius;

  /// Decode size, sized for the slot so memory stays low.
  final int? cacheWidth;
  final int? cacheHeight;
  final bool fadeIn;
  final Alignment alignment;
  final BoxFit fit;

  /// Called after a load fails, once the current frame is done. The shared
  /// episode cover uses this to advance to the next fallback source.
  final ValueChanged<Object>? onError;

  /// Optional custom placeholder; defaults to the calm surface block.
  final Widget? placeholder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final BorderRadius shape = BorderRadius.circular(radius);
    // Data saver decodes covers at a smaller size; the frame is unchanged.
    final bool saver = ref.watch(dataSaverActiveProvider);
    int? scaled(int? value) =>
        value == null || !saver ? value : (value * 0.6).round();
    // Only one decoded dimension is ever given: passing both makes the codec
    // resize to a fixed width AND height, which squeezes the picture and
    // defeats BoxFit.cover.
    final int? targetWidth = scaled(cacheWidth);
    final int? targetHeight = targetWidth == null ? scaled(cacheHeight) : null;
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
      child: framed(
        CachedNetworkImage(
          imageUrl: url,
          httpHeaders: headers,
          width: width,
          height: height,
          fit: fit,
          alignment: alignment,
          memCacheWidth: targetWidth,
          memCacheHeight: targetHeight,
          fadeInDuration: fadeIn
              ? const Duration(milliseconds: 250)
              : Duration.zero,
          placeholder: (BuildContext context, String url) =>
              placeholder ?? _ImageBlock(width: width, height: height),
          errorWidget: (BuildContext context, String url, Object error) {
            final ValueChanged<Object>? callback = onError;
            if (callback != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                callback(error);
              });
            }
            return _ImageBlock(width: width, height: height, failed: true);
          },
        ),
      ),
    );
  }
}

/// The calm surface block used while an image loads or after it fails.
class _ImageBlock extends StatelessWidget {
  const _ImageBlock({this.width, this.height, this.failed = false});

  final double? width;
  final double? height;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: width,
      height: height,
      child: ColoredBox(
        color: scheme.surfaceContainerHighest,
        child: failed
            ? Center(
                child: Icon(
                  AppIcons.image,
                  size: 22,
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
