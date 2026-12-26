import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/features/entry/data/entry_logo_loader.dart';
import 'package:anilord/features/entry/presentation/widgets/entry_logo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<ui.Image> _render(
  ui.Image logo,
  Color background,
  double alpha,
  Size size,
) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final Canvas canvas = Canvas(recorder);
  canvas.drawRect(Offset.zero & size, Paint()..color = background);
  EntryLogoPainter(image: logo, alpha: alpha).paint(canvas, size);
  final ui.Picture picture = recorder.endRecording();
  return picture.toImage(size.width.toInt(), size.height.toInt());
}

Future<Uint8List> _bytes(ui.Image image) async {
  final ByteData? data = await image.toByteData(
    format: ui.ImageByteFormat.rawRgba,
  );
  return data!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('brand mark asset is fully transparent at its corners', () async {
    final ui.Image? image = await loadEntryLogo();
    expect(image, isNotNull);
    final int width = image!.width;
    final int height = image.height;
    final Uint8List rgba = await _bytes(image);
    int alphaAt(int x, int y) => rgba[(y * width + x) * 4 + 3];
    expect(alphaAt(0, 0), 0);
    expect(alphaAt(width - 1, 0), 0);
    expect(alphaAt(0, height - 1), 0);
    expect(alphaAt(width - 1, height - 1), 0);
    // The mark itself must carry visible pixels.
    int visible = 0;
    for (int i = 3; i < rgba.length; i += 4) {
      if (rgba[i] > 200) visible++;
    }
    expect(visible, greaterThan(1000));
  });

  testWidgets('fading the painter leaves every background outside the mark unchanged', (
    WidgetTester tester,
  ) async {
    final ui.Image? logo = await tester.runAsync<ui.Image?>(() async => loadEntryLogo());
    expect(logo, isNotNull);
    const Size size = Size(180, 180);
    const List<Color> backgrounds = <Color>[
      AppEntryColors.light,
      AppEntryColors.dark,
      Color(0xFF000000),
      Color(0xFFFFFFFF),
    ];
    const List<double> alphas = <double>[1, 0.75, 0.5, 0.25, 0];

    await tester.runAsync(() async {
      // Corners far outside the mark's transparent shape.
      const List<Offset> outside = <Offset>[
        Offset(1, 1),
        Offset(178, 1),
        Offset(1, 178),
        Offset(178, 178),
        Offset(90, 2),
      ];
      for (final Color background in backgrounds) {
        for (final double alpha in alphas) {
          final ui.Image rendered = await _render(logo!, background, alpha, size);
          final Uint8List rgba = await _bytes(rendered);
          int at(int x, int y) {
            final int i = (y * 180 + x) * 4;
            return (rgba[i] << 24) | (rgba[i + 1] << 16) | (rgba[i + 2] << 8) | rgba[i + 3];
          }

          final int expected = (background.r * 255).round() << 24 |
              (background.g * 255).round() << 16 |
              (background.b * 255).round() << 8 |
              255;
          for (final Offset point in outside) {
            expect(
              at(point.dx.toInt(), point.dy.toInt()),
              expected,
              reason: 'background $background changed at $point with alpha $alpha',
            );
          }
          rendered.dispose();
        }
      }

      // At alpha 0 the whole canvas is the unchanged background.
      final ui.Image zero = await _render(logo!, const Color(0xFF121011), 0, size);
      final Uint8List zeroBytes = await _bytes(zero);
      for (final Offset point in outside) {
        final int i = (point.dy.toInt() * 180 + point.dx.toInt()) * 4;
        expect(zeroBytes[i], 0x12);
        expect(zeroBytes[i + 1], 0x10);
        expect(zeroBytes[i + 2], 0x11);
        expect(zeroBytes[i + 3], 0xFF);
      }
      zero.dispose();
    });
  });

  test('splash and header logo geometry share size and are integer aligned', () {
    const Size stage = Size(360, 800);
    final Rect splash = EntryLogoGeometry.splashRect(stage);
    final Rect header = EntryLogoGeometry.headerRect(stage, 24);
    expect(splash.size, const Size(158, 158));
    expect(splash.center, const Offset(180, 400));
    expect(header.size, const Size(64, 64));
    expect(header.top, 36);
    expect(header.center.dx, 180);
    for (final double value in <double>[
      splash.left,
      splash.top,
      header.left,
      header.top,
    ]) {
      expect(value, value.roundToDouble());
    }
    final Rect mid = EntryLogoGeometry.lerp(splash, header, 0.5);
    expect(mid.left, mid.left.roundToDouble());
    expect(mid.top, mid.top.roundToDouble());
    expect(mid.width, mid.width.roundToDouble());
    expect(mid.height, mid.height.roundToDouble());
  });
}
