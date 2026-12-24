import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_gradients.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The seam under the hero was a gradient that ended on `surface` (white) on
/// an off-white page. These checks read actual pixels and actual theme values.
void main() {
  group('surface tokens', () {
    test('no appearance lets Material paint a tonal tint', () {
      for (final ThemeData theme in <ThemeData>[
        AppTheme.light,
        AppTheme.dark,
        AppTheme.black,
      ]) {
        expect(theme.colorScheme.surfaceTint.a, 0);
        expect(theme.cardTheme.surfaceTintColor, AppColors.transparent);
        expect(theme.appBarTheme.surfaceTintColor, AppColors.transparent);
        expect(theme.dialogTheme.surfaceTintColor, AppColors.transparent);
        expect(theme.bottomSheetTheme.surfaceTintColor, AppColors.transparent);
      }
    });

    test('a card keeps the token colour in every appearance', () {
      for (final ThemeData theme in <ThemeData>[
        AppTheme.light,
        AppTheme.dark,
        AppTheme.black,
      ]) {
        expect(theme.cardTheme.color, theme.colorScheme.surfaceContainerLow);
      }
    });

    test('the divider theme and AppDivider share one token', () {
      for (final ThemeData theme in <ThemeData>[
        AppTheme.light,
        AppTheme.dark,
        AppTheme.black,
      ]) {
        expect(
          theme.dividerTheme.color,
          AppDividers.color(theme.colorScheme),
        );
        expect(theme.dividerTheme.thickness, AppDividers.thickness);
        expect(theme.dividerTheme.space, AppDividers.thickness);
      }
    });

    test('the divider is a little stronger on dark and black', () {
      expect(
        AppDividers.alphaFor(Brightness.dark),
        greaterThan(AppDividers.alphaFor(Brightness.light)),
      );
      expect(AppDividers.color(AppTheme.light.colorScheme).a, closeTo(0.08, 0.001));
      expect(AppDividers.color(AppTheme.dark.colorScheme).a, closeTo(0.12, 0.001));
    });
  });

  testWidgets('the hero scrim meets the page with no visible band', (
    WidgetTester tester,
  ) async {
    const double width = 60;
    const double heroHeight = 160;
    const double pageHeight = 60;
    final GlobalKey key = GlobalKey();

    for (final ThemeData theme in <ThemeData>[
      AppTheme.light,
      AppTheme.dark,
      AppTheme.black,
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            body: Center(
              child: RepaintBoundary(
                key: key,
                child: SizedBox(
                  width: width,
                  height: heroHeight + pageHeight,
                  child: Column(
                    children: <Widget>[
                      SizedBox(
                        width: width,
                        height: heroHeight,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: AppGradients.heroScrim(
                              theme.scaffoldBackgroundColor,
                            ),
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                      SizedBox(
                        width: width,
                        height: pageHeight,
                        child: ColoredBox(
                          color: theme.scaffoldBackgroundColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final RenderRepaintBoundary boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      // toImage crosses into the engine; it needs real async time.
      final ByteData? data = await tester.runAsync<ByteData?>(() async {
        final ui.Image image = await boundary.toImage();
        final ByteData? bytes = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        image.dispose();
        return bytes;
      });
      expect(data, isNotNull);
      final int imageWidth = boundary.size.width.round();
      final double ratio = imageWidth / width;
      final int x = (width * ratio / 2).round();

      List<int> pixelAt(int y) {
        final int offset = (y * imageWidth + x) * 4;
        return <int>[
          data!.getUint8(offset),
          data.getUint8(offset + 1),
          data.getUint8(offset + 2),
          data.getUint8(offset + 3),
        ];
      }

      final List<int> lastHeroRow = pixelAt((heroHeight * ratio).floor() - 1);
      final List<int> firstPageRow = pixelAt((heroHeight * ratio).ceil() + 2);
      final List<int> pageMid = pixelAt(
        ((heroHeight + pageHeight / 2) * ratio).floor(),
      );

      // The row above the edge and the row below it are the same colour, and
      // both equal the page: the gradient changed only its alpha.
      for (final List<int> sample in <List<int>>[lastHeroRow, firstPageRow]) {
        for (int channel = 0; channel < 4; channel++) {
          expect(
            (sample[channel] - pageMid[channel]).abs(),
            lessThanOrEqualTo(2),
            reason: 'channel $channel differs at the hero edge',
          );
        }
      }
      expect(firstPageRow[3], 255);
    }
  });
}
