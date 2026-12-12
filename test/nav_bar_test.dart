import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/widgets/floating_nav_bar.dart';

Widget _host({
  required List<String> labels,
  required int selected,
  required ValueChanged<int> onSelected,
  TextDirection direction = TextDirection.ltr,
}) {
  return MaterialApp(
    home: Directionality(
      textDirection: direction,
      child: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: NavBarContent(
            labels: labels,
            selectedIndex: selected,
            onSelected: onSelected,
          ),
        ),
      ),
    ),
  );
}

Finder _tab(String label) => find.byWidgetPredicate(
  (Widget widget) => widget is Tooltip && widget.message == label,
);

void main() {
  const List<String> labels = <String>[
    'الأحدث',
    'استكشاف',
    'مكتبتي',
    'الإعدادات',
  ];

  testWidgets('the dock is a small capsule, not the screen width', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(labels: labels, selected: 0, onSelected: (_) {}),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final Size dock = tester.getSize(find.byType(NavBarContent));
    expect(dock.height, MinimalDock.height);
    expect(dock.width, lessThan(320));
    expect(dock.width, greaterThan(240));
  });

  testWidgets('a tap reports its tab and the filled icon takes over', (
    WidgetTester tester,
  ) async {
    int selected = 0;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) => _host(
          labels: labels,
          selected: selected,
          onSelected: (int index) => setState(() => selected = index),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byIcon(PhosphorIconsFill.house), findsOneWidget);
    expect(find.byIcon(PhosphorIconsRegular.house), findsNothing);
    // No label is printed: the dock is icons only.
    expect(find.text('الأحدث'), findsNothing);

    await tester.tap(_tab('استكشاف'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(selected, 1);
    expect(find.byIcon(PhosphorIconsFill.compass), findsOneWidget);
    expect(find.byIcon(PhosphorIconsRegular.compass), findsNothing);
  });

  testWidgets('each tab keeps a 48 point target, a label and its meaning', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(labels: labels, selected: 2, onSelected: (_) {}),
    );
    await tester.pump(const Duration(milliseconds: 300));

    for (final String label in labels) {
      expect(_tab(label), findsOneWidget);
      expect(
        tester.getSize(
          find.ancestor(
            of: _tab(label),
            matching: find.byType(SizedBox),
          ).first,
        ).height,
        greaterThanOrEqualTo(48),
      );
    }
    expect(find.byType(InkResponse), findsNWidgets(4));
  });

  testWidgets('a stale keyboard inset never lifts the dock or reserves it', (
    WidgetTester tester,
  ) async {
    late double inset;
    late double reserved;
    await tester.pumpWidget(
      MaterialApp(
        // The height a keyboard leaves behind when the platform keeps it in
        // viewPadding after it closed. The dock must stay on the floor.
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            size: const Size(360, 780),
            viewPadding: const EdgeInsets.only(bottom: 335),
          ),
          child: child ?? const SizedBox.shrink(),
        ),
        home: Builder(
          builder: (BuildContext context) {
            inset = FloatingNavBar.bottomInset(context);
            reserved = FloatingNavBar.reservedHeight(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(inset, 0);
    expect(reserved, MinimalDock.height + 12);
  });

  testWidgets('the dock sits on the floor, not in the middle of the screen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Future<void> pump({double inset = 0}) async {
      await tester.pumpWidget(
        MaterialApp(
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: const Size(360, 780),
              viewPadding: EdgeInsets.only(bottom: inset),
            ),
            child: child ?? const SizedBox.shrink(),
          ),
          // The shell's own arrangement: the transparent page fills the screen
          // and the slot is aligned to its bottom centre.
          home: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Align(
                  alignment: Alignment.bottomCenter,
                  child: FloatingDockSlot(
                    child: NavBarContent(
                      labels: labels,
                      selectedIndex: 0,
                      onSelected: (_) {},
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }

    await pump();
    final Rect dock = tester.getRect(find.byType(NavBarContent));
    // The capsule is 56 tall and 12 above the floor; anything higher means the
    // slot took the whole page again.
    expect(dock.height, MinimalDock.height);
    expect(dock.bottom, moreOrLessEquals(768, epsilon: 0.5));
    expect(dock.top, greaterThan(700));

    await pump(inset: 24);
    final Rect lifted = tester.getRect(find.byType(NavBarContent));
    expect(lifted.bottom, moreOrLessEquals(744, epsilon: 0.5));
  });

  testWidgets('the order follows the language direction', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(labels: labels, selected: 0, onSelected: (_) {}),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final double ltr = tester.getCenter(_tab('الأحدث')).dx;

    await tester.pumpWidget(
      _host(
        labels: labels,
        selected: 0,
        onSelected: (_) {},
        direction: TextDirection.rtl,
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final double rtl = tester.getCenter(_tab('الأحدث')).dx;

    expect(tester.takeException(), isNull);
    expect(rtl, greaterThan(ltr));
  });
}
