import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/images/cover_palette.dart';
import 'package:anilord/core/widgets/app_network_image.dart';

/// A cover in its frame, tinted with the artwork's own soft accent while it
/// loads — and, when asked, lit by a quiet radial glow of that same accent
/// behind it. The glow is a gradient only: no blur, and never over 25%.
class CoverFrame extends ConsumerWidget {
  const CoverFrame({
    required this.url,
    required this.width,
    required this.height,
    required this.radius,
    this.cacheWidth,
    this.cacheHeight,
    this.glow = false,
    super.key,
  });

  final String url;
  final double width;
  final double height;
  final double radius;
  final int? cacheWidth;
  final int? cacheHeight;
  final bool glow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color? accent = ref.watch(coverAccentProvider(url)).value;
    final Color? soft = accent == null
        ? null
        : CoverPalette.soft(accent, theme.brightness);
    final Color? placeholder = soft == null
        ? null
        : Color.alphaBlend(
            soft.withValues(alpha: 0.22),
            scheme.surfaceContainerHighest,
          );

    final Widget frame = AppNetworkImage(
      url: url,
      width: width,
      height: height,
      radius: radius,
      cacheWidth: cacheWidth,
      cacheHeight: cacheHeight,
      placeholderColor: placeholder,
    );
    if (!glow || soft == null) return frame;

    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Positioned(
          left: -30,
          top: -24,
          right: -30,
          bottom: -20,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: <Color>[
                    soft.withValues(alpha: 0.24),
                    soft.withValues(alpha: 0),
                  ],
                  stops: const <double>[0, 1],
                ),
              ),
            ),
          ),
        ),
        frame,
      ],
    );
  }
}
