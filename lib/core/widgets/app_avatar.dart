import 'dart:convert';
import 'dart:io';

import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// One decoded provider for every avatar picture, keyed by its stored value
/// and decode width.
///
/// The photo is stored in Firestore as a base64 data URL. Decoding it inside
/// `build` created a new [MemoryImage] on every rebuild, so each new provider
/// started from an empty cache: the picture dropped back to its placeholder
/// and decoded again while the page transition ran. That is the flicker the
/// Settings and Profile pages showed. The cache below decodes a stored photo
/// once, off the UI isolate, and hands the same provider instance to every
/// widget that shows it, so a returning page paints the picture on its first
/// frame.
abstract final class AvatarImageCache {
  /// Stored photos are small after the crop step; the bound only prevents an
  /// unbounded map if a few accounts are switched in one session.
  static const int _maxEntries = 16;

  static final Map<String, Uint8List> _bytes = <String, Uint8List>{};
  static final Map<String, ImageProvider<Object>> _providers =
      <String, ImageProvider<Object>>{};
  static final Map<String, Future<ImageProvider<Object>?>> _pending =
      <String, Future<ImageProvider<Object>?>>{};

  /// The provider for a stored photo, or null while it is being decoded.
  static ImageProvider<Object>? stored(
    String dataUrl, {
    required int cacheWidth,
  }) {
    final String key = '$cacheWidth:$dataUrl';
    final ImageProvider<Object>? hit = _providers[key];
    if (hit != null) return hit;
    final Uint8List? bytes = _bytes[dataUrl];
    if (bytes == null) return null;
    return _store(key, bytes, cacheWidth);
  }

  /// Decodes a stored photo once and reuses the result for later readers.
  ///
  /// Returns null when the value is not a usable image. Concurrent callers
  /// share one decode.
  static Future<ImageProvider<Object>?> warm(
    String dataUrl, {
    required int cacheWidth,
  }) {
    final ImageProvider<Object>? hit = stored(
      dataUrl,
      cacheWidth: cacheWidth,
    );
    if (hit != null) return Future<ImageProvider<Object>?>.value(hit);
    final String key = 'warm:$cacheWidth:$dataUrl';
    final Future<ImageProvider<Object>?>? running = _pending[key];
    if (running != null) return running;
    final Future<ImageProvider<Object>?> job = _decode(
      dataUrl,
      cacheWidth: cacheWidth,
    ).whenComplete(() {
      // A block body: returning the removed future here would make the job
      // wait for itself and never finish.
      _pending.remove(key);
    });
    _pending[key] = job;
    return job;
  }

  static Future<ImageProvider<Object>?> _decode(
    String dataUrl,
    {required int cacheWidth}
  ) async {
    final int comma = dataUrl.indexOf(',');
    if (!dataUrl.startsWith('data:') || comma < 0) return null;
    // The base64 step is one linear pass over a small cropped photo; it runs
    // once per stored value, not once per build, and the picture decode itself
    // happens on the engine's image thread.
    final Uint8List? bytes = _decodeBase64(dataUrl.substring(comma + 1));
    if (bytes == null || bytes.isEmpty) return null;
    _bytes[dataUrl] = bytes;
    _trim();
    return _store('$cacheWidth:$dataUrl', bytes, cacheWidth);
  }

  static ImageProvider<Object> _store(
    String key,
    Uint8List bytes,
    int cacheWidth,
  ) {
    final ImageProvider<Object>? existing = _providers[key];
    if (existing != null) return existing;
    final ImageProvider<Object> provider = MemoryImage(bytes);
    _providers[key] = provider;
    _trim();
    return provider;
  }

  /// Network photos are cached by URL too, so a rebuild never reloads one.
  static ImageProvider<Object> network(String url, {required int cacheWidth}) {
    final String key = 'net:$cacheWidth:$url';
    final ImageProvider<Object>? hit = _providers[key];
    if (hit != null) return hit;
    // Only one of the two decode dimensions is ever set; a stretched cover is
    // never produced by the cache.
    final ImageProvider<Object> provider = ResizeImage(
      CachedNetworkImageProvider(url),
      width: cacheWidth,
      allowUpscaling: false,
    );
    _providers[key] = provider;
    _trim();
    return provider;
  }

  static ImageProvider<Object> file(String path) {
    final String key = 'file:$path';
    final ImageProvider<Object>? hit = _providers[key];
    if (hit != null) return hit;
    final ImageProvider<Object> provider = FileImage(File(path));
    _providers[key] = provider;
    _trim();
    return provider;
  }

  static void _trim() {
    if (_providers.length <= _maxEntries) return;
    final List<String> keys = _providers.keys.take(
      _providers.length - _maxEntries,
    ).toList();
    for (final String key in keys) {
      _providers.remove(key);
    }
  }

  @visibleForTesting
  static int get cachedProviders => _providers.length;

  @visibleForTesting
  static bool hasBytes(String dataUrl) => _bytes.containsKey(dataUrl);

  @visibleForTesting
  static void reset() {
    _bytes.clear();
    _providers.clear();
    _pending.clear();
  }
}

Uint8List? _decodeBase64(String payload) {
  try {
    return base64Decode(payload);
  } on Object {
    return null;
  }
}

/// The person's picture in a circle, ringed in a neutral hairline.
///
/// A stored photo (base64 data URL) and a Google photo (https URL) are both
/// shown; without one the circle falls back to the first letter of the display
/// name on a deterministic colour. The box always reserves its exact size, so
/// no page ever shifts as the picture loads, and the provider is reused, so
/// the picture never flashes back to a placeholder.
class AppAvatar extends StatelessWidget {
  const AppAvatar({
    this.avatarUrl,
    this.displayName,
    this.size = AppAvatar.settingsSize,
    super.key,
  });

  /// The avatar on the Settings header.
  static const double settingsSize = 88;

  /// The avatar at the top of the Profile page. Same shape, padding and
  /// border as [settingsSize]; only the drawing size is larger.
  static const double profileSize = 110;

  final String? avatarUrl;
  final String? displayName;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final int cacheWidth = (size * MediaQuery.devicePixelRatioOf(context))
        .round();

    return SizedBox(
      width: size,
      height: size,
      child: Container(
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
        child: ClipOval(child: _picture(context, scheme, cacheWidth)),
      ),
    );
  }

  Widget _picture(BuildContext context, ColorScheme scheme, int cacheWidth) {
    final String? path = avatarUrl;
    if (path == null || path.isEmpty) return _fallback(context, scheme);
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return Image(
        image: AvatarImageCache.network(path, cacheWidth: cacheWidth),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (BuildContext context, Object error, StackTrace? stack) =>
            _fallback(context, scheme),
      );
    }
    if (path.startsWith('data:')) {
      return _StoredAvatar(
        dataUrl: path,
        cacheWidth: cacheWidth,
        fallback: _fallback(context, scheme),
      );
    }
    return Image(
      image: AvatarImageCache.file(path),
      fit: BoxFit.cover,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (BuildContext context, Object error, StackTrace? stack) =>
          _fallback(context, scheme),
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

/// A stored (base64) photo: the cached provider on the first frame after the
/// first decode, the initial otherwise, and never a decode per build.
class _StoredAvatar extends StatefulWidget {
  const _StoredAvatar({
    required this.dataUrl,
    required this.cacheWidth,
    required this.fallback,
  });

  final String dataUrl;
  final int cacheWidth;
  final Widget fallback;

  @override
  State<_StoredAvatar> createState() => _StoredAvatarState();
}

class _StoredAvatarState extends State<_StoredAvatar> {
  ImageProvider<Object>? _provider;

  @override
  void initState() {
    super.initState();
    _provider = AvatarImageCache.stored(
      widget.dataUrl,
      cacheWidth: widget.cacheWidth,
    );
    if (_provider == null) _warm();
  }

  @override
  void didUpdateWidget(covariant _StoredAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dataUrl == widget.dataUrl &&
        oldWidget.cacheWidth == widget.cacheWidth) {
      return;
    }
    _provider = AvatarImageCache.stored(
      widget.dataUrl,
      cacheWidth: widget.cacheWidth,
    );
    if (_provider == null) _warm();
  }

  Future<void> _warm() async {
    final ImageProvider<Object>? provider = await AvatarImageCache.warm(
      widget.dataUrl,
      cacheWidth: widget.cacheWidth,
    );
    if (!mounted) return;
    if (provider == null) return;
    setState(() => _provider = provider);
  }

  @override
  Widget build(BuildContext context) {
    final ImageProvider<Object>? provider = _provider;
    if (provider == null) return widget.fallback;
    return Image(
      image: provider,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (BuildContext context, Object error, StackTrace? stack) =>
          widget.fallback,
    );
  }
}
