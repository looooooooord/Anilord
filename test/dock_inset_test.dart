import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/dock_inset.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('padding follows the dock visibility and collapses to safe inset', () {
    const double safe = 24;
    final double hidden = DockInsetScope.paddingFor(
      visibility: 0,
      safeBottom: safe,
      extra: 16,
    );
    final double half = DockInsetScope.paddingFor(
      visibility: 0.5,
      safeBottom: safe,
      extra: 16,
    );
    final double visible = DockInsetScope.paddingFor(
      visibility: 1,
      safeBottom: safe,
      extra: 16,
    );
    expect(hidden, safe + 16);
    expect(visible, safe + AppNavBar.height + AppSpacing.sm * 2 + 16);
    expect(half, greaterThan(hidden));
    expect(half, lessThan(visible));
  });

  testWidgets(
    'list padding matches dock state and scrolls to the bottom edge',
    (WidgetTester tester) async {
      final AnimationController controller = AnimationController(
        vsync: const TestVSync(),
        value: 1,
      );
      addTearDown(controller.dispose);
      final ScrollController scroll = ScrollController();
      addTearDown(scroll.dispose);

      Widget build() => MaterialApp(
        home: Scaffold(
          body: DockInsetScope(
            visibility: controller,
            safeBottom: 24,
            child: DockInsetBuilder(
              extra: 16,
              builder: (BuildContext context, double bottom) =>
                  ListView.builder(
                    controller: scroll,
                    padding: EdgeInsets.only(bottom: bottom),
                    itemCount: 30,
                    itemBuilder: (BuildContext context, int index) =>
                        SizedBox(height: 80, child: Text('row $index')),
                  ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(build());
      ListView list = tester.widget<ListView>(find.byType(ListView));
      expect(
        (list.padding! as EdgeInsets).bottom,
        24 + AppNavBar.height + AppSpacing.sm * 2 + 16,
      );
      expect(tester.getSize(find.byType(ListView)).height, 600);

      controller.value = 0;
      await tester.pump();
      list = tester.widget<ListView>(find.byType(ListView));
      expect((list.padding! as EdgeInsets).bottom, 24 + 16);

      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pump();
      final Rect lastRow = tester.getRect(find.text('row 29'));
      expect(lastRow.bottom, lessThanOrEqualTo(600));
      // Only the safe area sits below the last row when the dock is hidden.
      expect(600 - lastRow.bottom, lessThanOrEqualTo(24 + 16 + 1));

      // No opaque block is drawn behind the list.
      expect(
        find.descendant(
          of: find.byType(DockInsetScope),
          matching: find.byType(ColoredBox),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('pages without the dock ignore the dock visibility', (
    WidgetTester tester,
  ) async {
    final AnimationController controller = AnimationController(
      vsync: const TestVSync(),
      value: 1,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(viewPadding: EdgeInsets.only(bottom: 30)),
          child: DockInsetScope(
            visibility: controller,
            safeBottom: 30,
            child: DockInsetBuilder(
              outside: true,
              extra: 10,
              builder: (BuildContext context, double bottom) => Text('$bottom'),
            ),
          ),
        ),
      ),
    );
    expect(find.text('40.0'), findsOneWidget);
  });
}
