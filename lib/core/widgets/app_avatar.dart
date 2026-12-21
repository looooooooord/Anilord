import 'dart:convert';

import 'package:anilord/core/theme/app_colors.dart';

import 'package:anilord/core/theme/app_icons.dart';

import 'dart:io';

import 'package:material_ui/material_ui.dart';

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
    final int cacheWidth = (size * MediaQuery.devicePixelRatioOf(context))
        .round();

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
            ? _fallback(context, scheme)
            : (path.startsWith('http://') || path.startsWith('https://')
                  ? Image.network(
                      path,
                      fit: BoxFit.cover,
                      cacheWidth: cacheWidth,
                      loadingBuilder: (
                        BuildContext context,
                        Widget child,
                        ImageChunkEvent? progress,
                      ) => progress == null ? child : _skeleton(scheme),
                      errorBuilder: (
                        BuildContext context,
                        Object error,
                        StackTrace? stack,
                      ) => _fallback(context, scheme),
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
                      ) => _fallback(context, scheme),
                    )
                  : Image.file(
                      File(path),
                      fit: BoxFit.cover,
                      cacheWidth: cacheWidth,
                      errorBuilder: (
                        BuildContext context,
                        Object error,
                        StackTrace? stack,
                      ) => _fallback(context, scheme),
                    )),
      ),
    );
  }

  Widget _skeleton(ColorScheme scheme) {
    return ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: const SizedBox.expand(),
    );
  }

  /// The initial of the display name on a colour chosen only by that letter,
  /// so the same person always gets the same circle.
  Widget _fallback(BuildContext context, ColorScheme scheme) {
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
                AppIcons.user,
                size: size * 0.42,
                color: scheme.onSurfaceVariant,
              )
            : Text(
                initial.toUpperCase(),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontSize: size * 0.34,
                  fontWeight: FontWeight.w600,
                  color: scheme.brightness == Brightness.dark
                      ? scheme.onSurface
                      : AppColors.mediaWhite,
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
        ? Color.alphaBlend(base.withValues(alpha: 0.55), AppColors.mediaScrim)
        : base;
  }
}
