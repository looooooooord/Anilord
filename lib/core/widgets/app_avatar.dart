import 'dart:convert';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

/// The person's picture in a circle, ringed in a neutral hairline.
///
/// A stored photo (base64 data URL or a local file path) and a Google photo
/// (https URL) are both shown; without one the circle falls back to the
/// first letter of the display name on a deterministic colour.
class AppAvatar extends StatelessWidget {
  const AppAvatar({
    this.avatarUrl,
    this.displayName,
    this.size = 88,
    super.key,
  });

  final String? avatarUrl;
  final String? displayName;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String? path = avatarUrl;
    final int cacheWidth =
        (size * MediaQuery.devicePixelRatioOf(context)).round();

    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: scheme.onSurface.withValues(alpha: 0.12),
          width: 1.2,
        ),
      ),
      child: ClipOval(
        child: path == null || path.isEmpty
            ? _fallback(scheme)
            : (            path.startsWith('http://') || path.startsWith('https://')
                ? CachedNetworkImage(
                    imageUrl: path,
                    fit: BoxFit.cover,
                    memCacheWidth: cacheWidth,
                    placeholder: (
                      BuildContext context,
                      String url,
                    ) =>
                        _photoBlock(scheme),
                    errorWidget: (
                      BuildContext context,
                      String url,
                      Object error,
                    ) =>
                        _fallback(scheme),
                  )
                : path.startsWith('data:')
                    ? Image.memory(
                        base64Decode(path.split(',').last),
                        fit: BoxFit.cover,
                        cacheWidth: cacheWidth,
                        errorBuilder: (
                          BuildContext context,
                          Object error,
                          StackTrace? stack,
                        ) =>
                            _fallback(scheme),
                      )
                    : Image.file(
                        File(path),
                        fit: BoxFit.cover,
                        cacheWidth: cacheWidth,
                        errorBuilder: (
                          BuildContext context,
                          Object error,
                          StackTrace? stack,
                        ) =>
                            _fallback(scheme),
                      )),
      ),
    );
  }

  Widget _photoBlock(ColorScheme scheme) {
    return ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: const SizedBox.expand(),
    );
  }

  /// The initial of the display name on a colour chosen only by that letter,
  /// so the same person always gets the same circle.
  Widget _fallback(ColorScheme scheme) {
    final String name = (displayName ?? '').trim();
    final String initial = name.isEmpty ? '' : name.substring(0, 1);
    final Color background = initial.isEmpty
        ? scheme.surfaceContainerHighest
        : _tint(initial.codeUnitAt(0), scheme.brightness);
    return ColoredBox(
      color: background,
      child: Center(
        child: initial.isEmpty
            ? Icon(
                PhosphorIconsRegular.user,
                size: size * 0.42,
                color: scheme.onSurfaceVariant,
              )
            : Text(
                initial.toUpperCase(),
                style: TextStyle(
                  fontSize: size * 0.34,
                  fontWeight: FontWeight.w600,
                  color: scheme.brightness == Brightness.dark
                      ? scheme.onSurface
                      : Colors.white,
                ),
              ),
      ),
    );
  }

  /// Eight muted tints; the letter picks one deterministically.
  static Color _tint(int seed, Brightness brightness) {
    const List<int> hues = <int>[
      0xFF7F8C99,
      0xFF8C7F99,
      0xFF997F86,
      0xFF7F9989,
      0xFF998C7F,
      0xFF7F8C99,
    ];
    final Color base = Color(hues[seed % hues.length]);
    return brightness == Brightness.dark
        ? Color.alphaBlend(base.withValues(alpha: 0.55), Colors.black)
        : base;
  }
}
