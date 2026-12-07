import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/images/cover_art.dart';
import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/core/widgets/app_network_image.dart';
import 'package:anilord/core/widgets/cover_placeholder.dart';

/// 1×1 PNG, enough for `Image.memory` to have a real picture to decode.
final Uint8List _onePixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQ'
  'DwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

class _FakeStorage implements CoverArtStorage {
  final Map<String, CoverArt> data = <String, CoverArt>{};
  int reads = 0;
  int writes = 0;
  final List<String> deletes = <String>[];

  @override
  Future<void> delete(String key) async {
    deletes.add(key);
    data.remove(key);
  }

  @override
  Future<CoverArt?> read(String key) async {
    reads++;
    return data[key];
  }

  @override
  Future<void> write(String key, CoverArt art) async {
    writes++;
    data[key] = art;
  }
}

class _FakeLoader implements CoverArtLoader {
  _FakeLoader(this.answer);

  final CoverArt? answer;
  int calls = 0;

  @override
  Future<CoverArt?> load(String url) async {
    calls++;
    return answer;
  }
}

Widget _host(Widget child, {required CoverArtCache cache, CoverArtLoader? loader}) {
  return ProviderScope(
    overrides: [
      dataSaverActiveProvider.overrideWithValue(false),
      coverArtCacheProvider.overrideWith((Ref ref) async => cache),
      coverArtLoaderProvider.overrideWithValue(loader ?? _FakeLoader(null)),
    ],
    child: MaterialApp(
      theme: ThemeData.light(),
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  group('CoverArt', () {
    test('survives a JSON round trip with its picture and colours', () {
      final CoverArt art = CoverArt(
        thumb: _onePixel,
        colors: <int>[0xFF112233, 0xFF445566],
      );
      final CoverArt back = CoverArt.fromJson(art.toJson());
      expect(back.thumb, _onePixel);
      expect(back.colors, <int>[0xFF112233, 0xFF445566]);
    });

    test('tolerates a broken or empty record', () {
      expect(CoverArt.fromJson(<String, Object?>{}).isEmpty, isTrue);
      expect(
        CoverArt.fromJson(<String, Object?>{'t': '!!!not base64!!!'}).thumb,
        isNull,
      );
      expect(
        CoverArt.fromJson(<String, Object?>{'c': <Object?>['x', 2]}).colors,
        <int>[2],
      );
    });
  });

  group('coverArtKey', () {
    test('is stable, short, and never contains the address', () {
      const String url =
          'https://mirror.example/path/anime-cover.jpg?token=secret';
      final String key = coverArtKey(url);
      expect(key, coverArtKey(url));
      expect(key.length, 8);
      expect(key, isNot(contains('mirror')));
      expect(key, matches(RegExp(r'^[0-9a-f]{8}$')));
      expect(coverArtKey('$url-other'), isNot(key));
    });
  });

  group('CoverArtCache', () {
    test('a miss asks the disk, a write is shared with the next reader', () async {
      final _FakeStorage storage = _FakeStorage();
      final CoverArtCache cache = CoverArtCache(storage: storage);
      expect(await cache.read('https://a/1.jpg'), isNull);
      expect(storage.reads, 1);

      await cache.write('https://a/1.jpg', const CoverArt(colors: <int>[7]));
      expect(storage.writes, 1);

      final CoverArt? second = await cache.read('https://a/1.jpg');
      expect(second?.colors, <int>[7]);
      // Served from memory the second time.
      expect(storage.reads, 1);
    });

    test('keeps the limit and drops the least recently used from disk', () async {
      final _FakeStorage storage = _FakeStorage();
      final CoverArtCache cache = CoverArtCache(storage: storage, limit: 2);
      await cache.write('https://a/1.jpg', const CoverArt(colors: <int>[1]));
      await cache.write('https://a/2.jpg', const CoverArt(colors: <int>[2]));
      expect(cache.length, 2);

      // Reading the first makes the second the oldest.
      await cache.read('https://a/2.jpg');
      await cache.write('https://a/3.jpg', const CoverArt(colors: <int>[3]));
      expect(cache.length, 2);
      expect(storage.deletes, <String>[coverArtKey('https://a/1.jpg')]);
      expect(storage.data.containsKey(coverArtKey('https://a/1.jpg')), isFalse);
      expect(storage.data.containsKey(coverArtKey('https://a/3.jpg')), isTrue);
    });

    test('an empty address is never cached', () async {
      final _FakeStorage storage = _FakeStorage();
      final CoverArtCache cache = CoverArtCache(storage: storage);
      expect(await cache.read(''), isNull);
      await cache.write('', const CoverArt(colors: <int>[1]));
      expect(storage.reads, 0);
      expect(storage.writes, 0);
    });
  });

  group('coverGradient', () {
    test('clamps chroma and tone for the appearance', () {
      final List<Color> light = coverGradient(<int>[0xFFFF0000], Brightness.light);
      expect(light.length, 2);
      expect(light.first.toARGB32(), light.last.toARGB32());
      expect(HSLColor.fromColor(light.first).lightness, greaterThan(0.6));

      final List<Color> dark = coverGradient(<int>[0xFFFF0000], Brightness.dark);
      expect(HSLColor.fromColor(dark.first).lightness, lessThan(0.4));
    });

    test('has nothing to paint without colours', () {
      expect(coverGradient(const <int>[], Brightness.dark), isEmpty);
    });
  });

  group('CoverPlaceholder', () {
    testWidgets('first tier: the tiny picture, scaled up', (WidgetTester tester) async {
      final CoverArtCache cache = CoverArtCache(storage: _FakeStorage());
      await tester.pumpWidget(
        _host(
          const CoverPlaceholder(url: 'https://a/1.jpg', width: 120, height: 180),
          cache: cache,
          loader: _FakeLoader(CoverArt(thumb: _onePixel, colors: <int>[0xFF223344])),
        ),
      );
      // The artwork is derived after the cover stays on screen a moment.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      final Image image = tester.widget<Image>(find.byType(Image));
      expect(image.fit, BoxFit.cover);
      expect(image.filterQuality, FilterQuality.medium);
      expect(tester.getSize(find.byType(Image)), const Size(120, 180));
    });

    testWidgets('second tier: a soft gradient of the colours', (WidgetTester tester) async {
      final CoverArtCache cache = CoverArtCache(storage: _FakeStorage());
      await tester.pumpWidget(
        _host(
          const CoverPlaceholder(url: 'https://a/2.jpg', width: 120, height: 180),
          cache: cache,
          loader: _FakeLoader(const CoverArt(colors: <int>[0xFF3355AA, 0xFFAA3355])),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(find.byType(Image), findsNothing);
      final Container box = tester.widget<Container>(
        find.descendant(
          of: find.byType(CoverPlaceholder),
          matching: find.byType(Container),
        ),
      );
      final LinearGradient gradient =
          (box.decoration! as BoxDecoration).gradient! as LinearGradient;
      expect(gradient.colors.length, 2);
      expect(gradient.colors.every((Color c) => c.a == 1.0), isTrue);
    });

    testWidgets('third tier: a neutral tint that is never empty', (WidgetTester tester) async {
      final CoverArtCache cache = CoverArtCache(storage: _FakeStorage());
      await tester.pumpWidget(
        _host(
          const CoverPlaceholder(url: 'https://a/3.jpg', width: 120, height: 180),
          cache: cache,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      final Container box = tester.widget<Container>(find.byType(Container));
      final BoxDecoration decoration = box.decoration! as BoxDecoration;
      final LinearGradient gradient = decoration.gradient! as LinearGradient;
      expect(gradient.colors.length, 2);
      expect(gradient.colors.first.a, 1.0);
      expect(gradient.colors.last.a, 1.0);
      expect(tester.getSize(find.byType(Container)), const Size(120, 180));
    });

    testWidgets('a cached cover is shown without touching the loader', (WidgetTester tester) async {
      final _FakeStorage storage = _FakeStorage();
      final CoverArtCache cache = CoverArtCache(storage: storage);
      await cache.write(
        'https://a/4.jpg',
        CoverArt(thumb: _onePixel, colors: <int>[0xFF102030]),
      );
      final _FakeLoader loader = _FakeLoader(null);
      await tester.pumpWidget(
        _host(
          const CoverPlaceholder(url: 'https://a/4.jpg', width: 60, height: 90),
          cache: cache,
          loader: loader,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(loader.calls, 0);
    });

    testWidgets('an extracted cover is written once for next time', (WidgetTester tester) async {
      final _FakeStorage storage = _FakeStorage();
      final CoverArtCache cache = CoverArtCache(storage: storage);
      await tester.pumpWidget(
        _host(
          const CoverPlaceholder(url: 'https://a/5.jpg', width: 60, height: 90),
          cache: cache,
          loader: _FakeLoader(const CoverArt(colors: <int>[0xFF203040])),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(storage.writes, 1);
    });
  });

  group('AppNetworkImage', () {
    testWidgets('uses the cover placeholder while the picture loads',
        (WidgetTester tester) async {
      final CoverArtCache cache = CoverArtCache(storage: _FakeStorage());
      await tester.pumpWidget(
        _host(
          const AppNetworkImage(url: 'https://a/6.jpg', width: 120, height: 180),
          cache: cache,
          loader: _FakeLoader(const CoverArt(colors: <int>[0xFF203040])),
        ),
      );
      await tester.pump();
      expect(find.byType(CoverPlaceholder), findsOneWidget);
    });

    testWidgets('an explicit tint still wins, and a failed picture is framed',
        (WidgetTester tester) async {
      final CoverArtCache cache = CoverArtCache(storage: _FakeStorage());
      await tester.pumpWidget(
        _host(
          const AppNetworkImage(
            url: 'https://a/7.jpg',
            width: 80,
            height: 120,
            placeholderColor: Color(0xFF123456),
          ),
          cache: cache,
        ),
      );
      await tester.pump();
      expect(find.byType(CoverPlaceholder), findsNothing);
    });
  });
}
