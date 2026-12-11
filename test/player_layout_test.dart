import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/widgets/app_buttons.dart';
import 'package:anilord/features/player/presentation/widgets/player_panels.dart';

const List<PlayerTool> _tools = <PlayerTool>[
  PlayerTool(
    icon: PhosphorIconsRegular.hardDrives,
    tooltip: 'Servers',
    onPressed: _noop,
  ),
  PlayerTool(
    icon: PhosphorIconsRegular.monitorPlay,
    tooltip: 'Quality',
    onPressed: _noop,
  ),
  PlayerTool(label: '1×', tooltip: 'Speed', onPressed: _noop),
  PlayerTool(
    icon: PhosphorIconsRegular.stack,
    tooltip: 'Episodes',
    onPressed: _noop,
  ),
  PlayerTool(
    icon: PhosphorIconsRegular.lockSimple,
    tooltip: 'Lock',
    onPressed: _noop,
  ),
  PlayerTool(
    icon: PhosphorIconsRegular.deviceRotate,
    tooltip: 'Rotate',
    onPressed: _noop,
  ),
  PlayerTool(
    icon: PhosphorIconsRegular.crop,
    tooltip: 'Fit',
    onPressed: _noop,
  ),
];

void _noop() {}

Widget _rail({required Size size, required double scale}) {
  return MaterialApp(
    theme: AppTheme.dark,
    home: MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text(
                  'تنتهي ١١:٤٥ م',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white70),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: PlayerToolRail(
                    tools: _tools,
                    moreTooltip: 'More',
                    onMore: _noop,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('the tool rail never overflows and keeps 48dp targets', () {
    for (final Size size in <Size>[
      const Size(320, 720),
      const Size(360, 800),
      const Size(412, 915),
      const Size(600, 960),
      const Size(840, 1180),
      const Size(1280, 800),
      const Size(720, 320),
      const Size(960, 600),
    ]) {
      for (final double scale in <double>[1.0, 1.3]) {
        testWidgets('${size.width}x${size.height} at ${scale}x', (
          WidgetTester tester,
        ) async {
          tester.view.physicalSize = size * 3;
          tester.view.devicePixelRatio = 3;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(_rail(size: size, scale: scale));
          await tester.pump();

          expect(tester.takeException(), isNull);
          expect(find.byType(PlayerToolRail), findsOneWidget);

          // Every visible target is at least 48 by 48.
          for (final IconButton button in tester.widgetList<IconButton>(
            find.descendant(
              of: find.byType(PlayerToolRail),
              matching: find.byType(IconButton),
            ),
          )) {
            expect(button.constraints?.minWidth, greaterThanOrEqualTo(48));
            expect(button.constraints?.minHeight, greaterThanOrEqualTo(48));
          }

          final bool narrow = size.width < 360;
          final Finder more = find.byTooltip('More');
          // A narrow screen hides tools behind More instead of clipping them.
          expect(more, narrow ? findsOneWidget : findsNothing);
          if (!narrow) {
            expect(find.byTooltip('Fit'), findsOneWidget);
            expect(find.byTooltip('Servers'), findsOneWidget);
          }
        });
      }
    }
  });

  testWidgets('the rail survives an unbounded Row width', (
    WidgetTester tester,
  ) async {
    // A Row measures its children with no width limit. The rail must not turn
    // that infinite width into a slot count.
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                PlayerToolRail(
                  tools: _tools,
                  moreTooltip: 'More',
                  onMore: _noop,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(IconButton), findsNWidgets(_tools.length));
  });

  testWidgets('the panel is a bottom sheet in portrait', (
    WidgetTester tester,
  ) async {
    const Size size = Size(400, 800);
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_panel(size: size));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('اختر سيرفر'), findsOneWidget);
    final Rect title = tester.getRect(find.text('اختر سيرفر'));
    // Bottom sheet: the header sits in the lower half of the screen.
    expect(title.center.dy, greaterThan(size.height * 0.15));
  });

  testWidgets('the panel is a side sheet in landscape', (
    WidgetTester tester,
  ) async {
    const Size size = Size(900, 420);
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_panel(size: size));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('اختر سيرفر'), findsOneWidget);
    final Rect title = tester.getRect(find.text('اختر سيرفر'));
    // Side panel: the header sits on the right-hand third.
    expect(title.center.dx, greaterThan(size.width * 0.6));
  });
}

Widget _panel({required Size size}) {
  return MaterialApp(
    theme: AppTheme.dark,
    home: MediaQuery(
      data: MediaQueryData(size: size),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            const ColoredBox(color: Color(0xFF202020)),
            PlayerPanelHost(
              title: 'اختر سيرفر',
              onClose: () {},
              children: <Widget>[
                for (int index = 1; index <= 8; index++)
                  PlayerPanelOption(
                    label: 'سيرفر $index',
                    selected: index == 1,
                    onTap: () {},
                  ),
                const SizedBox(height: 8),
                AppButton(label: 'تطبيق', onPressed: () {}),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
