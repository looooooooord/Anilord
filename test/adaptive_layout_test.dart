import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/layout/adaptive.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/adaptive_nav_rail.dart';
import 'package:anilord/core/widgets/anime_grid_card.dart';
import 'package:anilord/core/widgets/floating_nav_bar.dart';

const List<String> _labels = <String>[
  'الأحدث',
  'استكشاف',
  'مكتبتي',
  'الإعدادات',
];

Widget _host({required Size size, required Widget child}) {
  return MediaQuery(
    data: MediaQueryData(size: size, devicePixelRatio: 2),
    child: MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: child),
      ),
    ),
  );
}

/// The widths the app is checked at, portrait and landscape.
const List<Size> _screens = <Size>[
  Size(360, 800),
  Size(360, 700),
  Size(700, 1000),
  Size(1000, 700),
  Size(840, 1200),
  Size(1200, 840),
  Size(1280, 800),
  Size(800, 1280),
];

void main() {
  test('the width classes follow the 600 and 840 breakpoints', () {
    expect(AppBreakpoints.sizeOf(360), AppWindowSize.compact);
    expect(AppBreakpoints.sizeOf(599), AppWindowSize.compact);
    expect(AppBreakpoints.sizeOf(600), AppWindowSize.medium);
    expect(AppBreakpoints.sizeOf(840), AppWindowSize.expanded);
    expect(AppBreakpoints.sizeOf(1280), AppWindowSize.expanded);
  });

  test('a phone keeps three posters and wider pages add columns', () {
    expect(AppBreakpoints.posterColumns(360), 3);
    expect(AppBreakpoints.posterColumns(599), 3);
    expect(AppBreakpoints.posterColumns(700), greaterThan(3));
    expect(AppBreakpoints.posterColumns(840), greaterThanOrEqualTo(4));
    expect(AppBreakpoints.posterColumns(1280), greaterThan(6));
    // Never a poster that fills half a tablet.
    expect(AppBreakpoints.posterColumns(4000), lessThanOrEqualTo(8));
  });

  test('the rail replaces the floor dock from 840 wide', () {
    expect(AppBreakpoints.usesSideRail(360), isFalse);
    expect(AppBreakpoints.usesSideRail(700), isFalse);
    expect(AppBreakpoints.usesSideRail(840), isTrue);
    expect(AppBreakpoints.usesSideRail(1280), isTrue);
  });

  test('statistics widen their grid with the window', () {
    expect(AppBreakpoints.statColumns(360), 2);
    expect(AppBreakpoints.statColumns(700), greaterThanOrEqualTo(3));
    expect(AppBreakpoints.statColumns(1280), greaterThanOrEqualTo(5));
  });

  for (final Size size in _screens) {
    testWidgets('the rail fits at ${size.width}x${size.height}', (
      WidgetTester tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _host(
          size: size,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: SizedBox(
              height: size.height,
              child: NavRailContent(
                labels: _labels,
                selectedIndex: 0,
                onSelected: (int _) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull);
      for (final String label in _labels) {
        expect(
          find.byWidgetPredicate(
            (Widget widget) => widget is Tooltip && widget.message == label,
          ),
          findsOneWidget,
        );
      }
    });

    testWidgets('the poster grid fills ${size.width}x${size.height}', (
      WidgetTester tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _host(
          size: size,
          child: Builder(
            builder: (BuildContext context) {
              return GridView.builder(
                padding: EdgeInsetsDirectional.zero,
                gridDelegate: animeGridDelegateFor(context),
                itemCount: 8,
                itemBuilder: (BuildContext context, int index) =>
                    SizedBox.expand(key: ValueKey<int>(index)),
              );
            },
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);

      final int columns = AppBreakpoints.posterColumns(size.width);
      final double cardWidth = tester
          .getSize(find.byKey(const ValueKey<int>(0)))
          .width;
      final double expected =
          (size.width - AppSpacing.sm * (columns - 1)) / columns;
      expect(cardWidth, closeTo(expected, 0.6));
    });
  }

  testWidgets('a tablet reserves no floor space for the bar', (
    WidgetTester tester,
  ) async {
    late double phone;
    late double tablet;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(360, 800)),
        child: MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              phone = FloatingNavBar.reservedHeight(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(1024, 768)),
        child: MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              tablet = FloatingNavBar.reservedHeight(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    expect(tablet, lessThan(phone));
  });
}
