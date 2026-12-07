import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:hive_ce/hive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_color_utilities/material_color_utilities.dart'
    hide Box;
import 'package:material_ui/material_ui.dart';

/// What a cover looks like before it arrives: a tiny picture and the artwork's
/// leading colours.
///
/// Both are derived once, stored on the device by a hash of the address, and
/// reused for every later frame. Nothing here is account data and nothing is
/// synced.
@immutable
class CoverArt {
  const CoverArt({this.thumb, this.colors = const <int>[]});

  /// A downscaled PNG, a few hundred bytes; scaling it up gives the soft blur.
  final Uint8List? thumb;

  /// Two or three dominant colours, as ARGB integers.
  final List<int> colors;

  bool get isEmpty => thumb == null && colors.isEmpty;

  Map<String, Object?> toJson() => <String, Object?>{
    if (thumb != null) 't': base64Encode(thumb!),
    if (colors.isNotEmpty) 'c': colors,
  };

  static CoverArt fromJson(Map<String, Object?> json) {
    final Object? rawThumb = json['t'];
    final Object? rawColors = json['c'];
    Uint8List? thumb;
    if (rawThumb is String && rawThumb.isNotEmpty) {
      try {
        thumb = base64Decode(rawThumb);
      } on Object {
        thumb = null;
      }
    }
    return CoverArt(
      thumb: thumb,
      colors: <int>[
        if (rawColors is List)
          for (final Object? value in rawColors)
            if (value is num) value.toInt(),
      ],
    );
  }
}

/// A neutral, stable key for an address. The address itself is never stored.
String coverArtKey(String url) {
  int hash = 0x811c9dc5;
  for (final int unit in url.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// Where the derived artwork lives. A fake drives the tests.
abstract class CoverArtStorage {
  Future<CoverArt?> read(String key);

  Future<void> write(String key, CoverArt art);

  Future<void> delete(String key);
}

/// The size-capped, least-recently-used cache in front of the storage.
class CoverArtCache {
  CoverArtCache({required this.storage, this.limit = 400});

  final CoverArtStorage storage;

  /// How many artworks stay on the device; older ones are dropped first.
  final int limit;

  final Map<String, CoverArt> _hot = <String, CoverArt>{};
  final List<String> _order = <String>[];

  int get length => _hot.length;

  /// Reads without waiting for the disk when the artwork is already hot.
  CoverArt? peek(String url) => _hot[coverArtKey(url)];

  Future<CoverArt?> read(String url) async {
    if (url.isEmpty) return null;
    final String key = coverArtKey(url);
    final CoverArt? hot = _hot[key];
    if (hot != null) {
      _touch(key);
      return hot;
    }
    final CoverArt? stored = await storage.read(key);
    if (stored != null) {
      _remember(key, stored);
    }
    return stored;
  }

  Future<void> write(String url, CoverArt art) async {
    if (url.isEmpty) return;
    final String key = coverArtKey(url);
    _remember(key, art);
    await storage.write(key, art);
    while (_order.length > limit) {
      final String oldest = _order.removeAt(0);
      _hot.remove(oldest);
      await storage.delete(oldest);
    }
  }

  void _remember(String key, CoverArt art) {
    _hot[key] = art;
    _touch(key);
  }

  void _touch(String key) {
    _order.remove(key);
    _order.add(key);
  }
}

/// A storage the app keeps in its own Hive box.
class HiveCoverArtStorage implements CoverArtStorage {
  HiveCoverArtStorage(this._open);

  final Future<Box<dynamic>> Function() _open;

  @override
  Future<CoverArt?> read(String key) async {
    try {
      final Box<dynamic> box = await _open();
      final Object? value = box.get(key);
      if (value is! Map) return null;
      return CoverArt.fromJson(
        value.map<String, Object?>(
          (Object? k, Object? v) => MapEntry<String, Object?>(k.toString(), v),
        ),
      );
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(String key, CoverArt art) async {
    try {
      final Box<dynamic> box = await _open();
      await box.put(key, art.toJson());
    } on Object {
      // A full or closed box just means the placeholder starts neutral again.
    }
  }

  @override
  Future<void> delete(String key) async {
    try {
      final Box<dynamic> box = await _open();
      await box.delete(key);
    } on Object {
      // Nothing to remove.
    }
  }
}

/// Produces the artwork of an address; injected so tests never touch a network.
abstract class CoverArtLoader {
  Future<CoverArt?> load(String url);
}

class NetworkCoverArtLoader implements CoverArtLoader {
  const NetworkCoverArtLoader();

  static const int _sample = 96;
  static const int thumbWidth = 12;
  static const int thumbHeight = 18;

  @override
  Future<CoverArt?> load(String url) async {
    final ImageInfo? info = await _decode(url);
    if (info == null) return null;
    final ui.Image image = info.image;
    try {
      final Uint8List? thumb = await _thumbnail(image);
      final ByteData? rgba = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      final List<int> colors = rgba == null
          ? const <int>[]
          : await compute(
              _colorsOf,
              rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
            );
      if (thumb == null && colors.isEmpty) return null;
      return CoverArt(thumb: thumb, colors: colors);
    } on Object {
      return null;
    } finally {
      info.dispose();
    }
  }

  Future<ImageInfo?> _decode(String url) {
    final Completer<ImageInfo?> done = Completer<ImageInfo?>();
    final ImageProvider provider = ResizeImage(
      CachedNetworkImageProvider(url),
      width: _sample,
      allowUpscaling: false,
    );
    final ImageStream stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool synchronous) {
        if (!done.isCompleted) done.complete(info);
      },
      onError: (Object error, StackTrace? stack) {
        if (!done.isCompleted) done.complete(null);
      },
    );
    stream.addListener(listener);
    unawaited(
      done.future.whenComplete(() => stream.removeListener(listener)),
    );
    return done.future;
  }

  /// Draws the decoded cover into a 12×18 canvas and returns its PNG.
  static Future<Uint8List?> _thumbnail(ui.Image image) async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    final Rect source = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final Rect target = Rect.fromLTWH(
      0,
      0,
      thumbWidth.toDouble(),
      thumbHeight.toDouble(),
    );
    canvas.drawImageRect(
      image,
      source,
      target,
      Paint()..filterQuality = FilterQuality.medium,
    );
    final ui.Picture picture = recorder.endRecording();
    final ui.Image small = await picture.toImage(thumbWidth, thumbHeight);
    try {
      final ByteData? data = await small.toByteData(
        format: ui.ImageByteFormat.png,
      );
      return data?.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      small.dispose();
      picture.dispose();
    }
  }
}

/// Runs in a background isolate: RGBA pixels to two or three dominant colours.
Future<List<int>> _colorsOf(Uint8List rgba) async {
  if (rgba.length < 4) return const <int>[];
  final List<int> argb = <int>[];
  for (int index = 0; index + 3 < rgba.length; index += 4) {
    final int alpha = rgba[index + 3];
    if (alpha < 128) continue;
    argb.add(
      (alpha << 24) |
          (rgba[index] << 16) |
          (rgba[index + 1] << 8) |
          rgba[index + 2],
    );
  }
  if (argb.isEmpty) return const <int>[];
  final QuantizerResult result = await QuantizerCelebi().quantize(argb, 32);
  final List<int> ranked = Score.score(result.colorToCount, desired: 3);
  return <int>[
    for (final int value in ranked.take(3))
      if (Hct.fromInt(value).chroma >= 4) value,
  ];
}

/// The artwork a placeholder draws, resolved once per address.
final coverArtCacheProvider = FutureProvider<CoverArtCache>((ref) async {
  ref.keepAlive();
  return CoverArtCache(
    storage: HiveCoverArtStorage(() async {
      if (!Hive.isBoxOpen(coverArtBoxName)) {
        await Hive.openBox<dynamic>(coverArtBoxName);
      }
      return Hive.box<dynamic>(coverArtBoxName);
    }),
  );
});

const String coverArtBoxName = 'coverArt';

/// Opens the artwork box with the rest of the storage, so the first card of a
/// session never waits for a box open.
Future<void> openCoverArtStorage() async {
  try {
    if (!Hive.isBoxOpen(coverArtBoxName)) {
      await Hive.openBox<dynamic>(coverArtBoxName);
    }
  } on Object {
    // Without the box every cover simply starts from the neutral tint.
  }
}

/// The loader; overridden by the tests.
final coverArtLoaderProvider = Provider<CoverArtLoader>(
  (ref) => const NetworkCoverArtLoader(),
);

/// Two soft colours for a gradient, derived from the artwork's own palette and
/// clamped so a placeholder can never shout louder than the cover.
List<Color> coverGradient(List<int> colors, Brightness brightness) {
  final List<Color> base = <Color>[
    for (final int value in colors.take(2)) Color(value),
  ];
  if (base.isEmpty) return const <Color>[];
  final Color first = _soft(base.first, brightness);
  final Color second = base.length > 1
      ? _soft(base[1], brightness)
      : _soft(base.first, brightness);
  return <Color>[first, second];
}

Color _soft(Color color, Brightness brightness) {
  final Hct hct = Hct.fromInt(color.toARGB32());
  final double tone = brightness == Brightness.dark ? 38 : 84;
  return Color(
    Hct.from(hct.hue, hct.chroma.clamp(0, 24), tone).toInt(),
  );
}

/// Warms the cache for the covers that are about to be shown, at most a few at
/// a time, without ever blocking a frame.
class CoverArtWarmer {
  CoverArtWarmer(this._ref);

  final Ref _ref;
  final Set<String> _queued = <String>{};
  static const int _concurrency = 2;
  int _running = 0;

  void warm(Iterable<String> urls) {
    for (final String url in urls) {
      if (url.isEmpty || _queued.contains(url)) continue;
      _queued.add(url);
      _schedule(url);
    }
  }

  void _schedule(String url) {
    if (_running >= _concurrency) {
      // Re-queued when a slot frees up.
      Future<void>.delayed(const Duration(milliseconds: 120)).then((_) {
        if (_queued.contains(url)) _schedule(url);
      });
      return;
    }
    _running++;
    _ref.read(coverArtCacheProvider.future).then((CoverArtCache cache) async {
      try {
        final CoverArt? cached = await cache.read(url);
        if (cached != null) return;
        final CoverArt? art = await _ref.read(coverArtLoaderProvider).load(url);
        if (art != null) await cache.write(url, art);
      } finally {
        _queued.remove(url);
        _running--;
      }
    });
  }
}

/// The cache warmed once at start-up so a returning viewer already has the
/// cover tints.
final coverArtWarmProvider = Provider<void>((ref) {
  ref.watch(coverArtCacheProvider);
});
