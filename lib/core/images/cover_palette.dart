import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_color_utilities/material_color_utilities.dart';
import 'package:material_ui/material_ui.dart';

/// The soft accent colour of a cover, read once per artwork.
///
/// The image is decoded at a small size and quantised in a background
/// isolate; the result is clamped to a calm chroma and tone so it can only
/// ever be an ambient tint, never a second brand colour. Answers are cached
/// for the session by URL hash, and nothing here ever throws.
abstract final class CoverPalette {
  /// Longest side of the copy that is quantised.
  static const int sampleSize = 112;

  static const int _cacheLimit = 160;
  static final Map<int, Color?> _cache = <int, Color?>{};
  static final Set<int> _running = <int>{};

  /// The answer already known for [url], if one was read.
  static Color? known(String url) => _cache[url.hashCode];

  /// Whether [url] has been read and its answer remembered.
  @visibleForTesting
  static bool remembers(String url) => _cache.containsKey(url.hashCode);

  @visibleForTesting
  static void forgetAll() => _cache.clear();

  /// The accent of [url], or null when the artwork has none.
  static Future<Color?> accentOf(String url) async {
    if (url.isEmpty) return null;
    final int key = url.hashCode;
    if (_cache.containsKey(key)) return _cache[key];
    if (!_running.add(key)) return null;
    try {
      final Uint8List? pixels = await _rgba(url);
      if (pixels == null) {
        _remember(key, null);
        return null;
      }
      final int? argb = await compute(_dominantArgb, pixels);
      final Color? color = argb == null ? null : Color(argb);
      _remember(key, color);
      return color;
    } catch (_) {
      _remember(key, null);
      return null;
    } finally {
      _running.remove(key);
    }
  }

  /// [accent] at a calm chroma and an appearance-appropriate tone.
  static Color soft(Color accent, Brightness brightness) {
    final Hct base = Hct.fromInt(accent.toARGB32());
    if (base.chroma < 6) return const Color(0xFF8A8A8A);
    final double tone = brightness == Brightness.dark ? 36 : 82;
    return Color(Hct.from(base.hue, math.min(base.chroma, 26), tone).toInt());
  }

  static void _remember(int key, Color? color) {
    if (_cache.length >= _cacheLimit) _cache.remove(_cache.keys.first);
    _cache[key] = color;
  }

  @visibleForTesting
  static Future<Color?> dominantOf(Uint8List rgba) async {
    final int? argb = await _dominantArgb(rgba);
    return argb == null ? null : Color(argb);
  }

  static Future<Uint8List?> _rgba(String url) {
    final Completer<Uint8List?> done = Completer<Uint8List?>();
    final ImageProvider provider = ResizeImage(
      CachedNetworkImageProvider(url),
      width: sampleSize,
      allowUpscaling: false,
    );
    final ImageStream stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool synchronous) {
        final ui.Image image = info.image;
        unawaited(() async {
          try {
            final ByteData? data = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            if (!done.isCompleted) {
              done.complete(data?.buffer.asUint8List());
            }
          } catch (_) {
            if (!done.isCompleted) done.complete(null);
          }
        }());
      },
      onError: (Object error, StackTrace? stack) {
        if (!done.isCompleted) done.complete(null);
      },
    );
    stream.addListener(listener);
    unawaited(
      done.future.whenComplete(() {
        stream.removeListener(listener);
      }),
    );
    return done.future;
  }
}

/// Runs in a background isolate: RGBA bytes to the artwork's leading colour.
Future<int?> _dominantArgb(Uint8List rgba) async {
  if (rgba.length < 4) return null;
  final List<int> argb = <int>[];
  for (int i = 0; i + 3 < rgba.length; i += 4) {
    final int a = rgba[i + 3];
    if (a < 128) continue;
    argb.add((a << 24) | (rgba[i] << 16) | (rgba[i + 1] << 8) | rgba[i + 2]);
  }
  if (argb.isEmpty) return null;
  final QuantizerResult result = await QuantizerCelebi().quantize(argb, 64);
  final List<int> ranked = Score.score(result.colorToCount, desired: 4);
  for (final int value in ranked) {
    final Hct hct = Hct.fromInt(value);
    if (hct.chroma < 8) continue;
    if (hct.tone < 14 || hct.tone > 90) continue;
    return value;
  }
  return ranked.isEmpty ? null : ranked.first;
}

/// The accent of one cover, resolved once and shared by every reader.
final coverAccentProvider = FutureProvider.family<Color?, String>((
  Ref ref,
  String url,
) async {
  final Color? known = CoverPalette.known(url);
  if (known != null) return known;
  return CoverPalette.accentOf(url);
});
