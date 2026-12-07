import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/navigation/nav_bar_auto_hide.dart';
import 'package:anilord/core/navigation/nav_bar_state.dart';
import 'package:anilord/core/navigation/tab_scroll_hub.dart';
import 'package:anilord/core/utils/parallax.dart';
import 'package:anilord/core/widgets/back_to_top_button.dart';
import 'package:anilord/core/widgets/glass_top_bar.dart';
import 'package:anilord/core/widgets/nav_bar_bottom_inset.dart';
import 'package:anilord/core/widgets/skeleton_swap.dart';

void main() {
  test('the bar hides after a downward run and returns on the way up', () {
    final NavBarAutoHide hide = NavBarAutoHide();
    bool hidden = false;
    for (int i = 0; i < 3; i++) {
      hidden = hide.update(
        delta: 10,
        pixels: 120,
        extentAfter: 900,
        hidden: hidden,
      );
    }
    expect(hidden, isTrue);

    hidden = hide.update(
      delta: -10,
      pixels: 110,
      extentAfter: 900,
      hidden: hidden,
    );
    expect(hidden, isTrue);
    for (int i = 0; i < 3; i++) {
      hidden = hide.update(
        delta: -10,
        pixels: 100.0 - i,
        extentAfter: 900,
        hidden: hidden,
      );
    }
    expect(hidden, isFalse);
  });

  test('the bar never hides at the top or the end of a list', () {
    final NavBarAutoHide hide = NavBarAutoHide();
    expect(
      hide.update(delta: 400, pixels: 2, extentAfter: 2000, hidden: false),
      isFalse,
    );
    expect(
      hide.update(delta: 400, pixels: 1200, extentAfter: 0, hidden: false),
      isFalse,
    );
  });

  test('a direction change restarts the run', () {
    final NavBarAutoHide hide = NavBarAutoHide();
    hide.update(delta: 20, pixels: 300, extentAfter: 900, hidden: false);
    expect(
      hide.update(delta: -20, pixels: 280, extentAfter: 900, hidden: false),
      isFalse,
    );
    expect(
      hide.update(delta: 20, pixels: 300, extentAfter: 900, hidden: false),
      isFalse,
    );
  });

  test('the last tab is restored only at the shell root and once', () {
    expect(
      lastTabToRestore(saved: 2, restored: false, path: '/latest'),
      2,
    );
    expect(
      lastTabToRestore(saved: 2, restored: false, path: '/anime/x'),
      isNull,
    );
    expect(
      lastTabToRestore(saved: 2, restored: true, path: '/latest'),
      isNull,
    );
    expect(
      lastTabToRestore(saved: null, restored: false, path: '/latest'),
      isNull,
    );
  });

  test('parallax trails at 30% and stays within the artwork', () {
    expect(parallaxShift(100, 400), closeTo(-30, 0.001));
    expect(parallaxShift(0, 400), 0);
    expect(parallaxShift(10000, 400), closeTo(-140, 0.001));
  });

  testWidgets('skeleton and content cross-fade', (WidgetTester tester) async {
    Widget app(bool loading) => MaterialApp(
      home: Scaffold(
        body: SkeletonSwap(
          loading: loading,
          skeleton: const Text('skeleton'),
          child: const Text('content'),
        ),
      ),
    );
    await tester.pumpWidget(app(true));
    expect(find.text('skeleton'), findsOneWidget);

    await tester.pumpWidget(app(false));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('content'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('skeleton'), findsNothing);
  });

  testWidgets('the glass bar is invisible until asked to show', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Stack(
            children: <Widget>[
              GlassTopBar(title: 'أحدث الحلقات', visible: false),
            ],
          ),
        ),
      ),
    );
    final AnimatedOpacity fade = tester.widget<AnimatedOpacity>(
      find.byType(AnimatedOpacity).first,
    );
    expect(fade.opacity, 0);
  });

  testWidgets('back to top appears only when the tab is deep', (
    WidgetTester tester,
  ) async {
    final ScrollTopHub hub = ScrollTopHub();
    final ValueNotifier<bool> deep = ValueNotifier<bool>(false);
    int taps = 0;
    hub.register(
      AppTab.latest,
      ScrollTopHandle(
        scrollToTop: () async => taps++,
        deep: deep,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Center(child: BackToTopButton(hub: hub)),
        ),
      ),
    );
    final Finder pointer = find.descendant(
      of: find.byType(BackToTopButton),
      matching: find.byType(IgnorePointer),
    );
    expect(tester.widget<IgnorePointer>(pointer).ignoring, isTrue);

    deep.value = true;
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.widget<IgnorePointer>(pointer).ignoring, isFalse);
    await tester.tap(find.byIcon(PhosphorIconsRegular.arrowUp));
    expect(taps, 1);

    hub.dispose();
  });

  testWidgets('a hidden bar hands its room back to the page', (
    WidgetTester tester,
  ) async {
    addTearDown(() => navBarVisibleNotifier.value = true);
    navBarVisibleNotifier.value = true;
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: NavBarBottomInset(child: SizedBox.expand())),
      ),
    );
    double reserved() => tester
        .widget<Padding>(
          find.descendant(
            of: find.byType(NavBarBottomInset),
            matching: find.byType(Padding),
          ).first,
        )
        .padding
        .resolve(TextDirection.rtl)
        .bottom;

    final double shown = reserved();
    expect(shown, greaterThan(0));

    navBarVisibleNotifier.value = false;
    await tester.pump();
    expect(reserved(), lessThan(shown));
  });
}
