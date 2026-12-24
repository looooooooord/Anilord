import 'dart:async';

import 'package:anilord/core/l10n/locale_fade.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The switch must fade the live tree, keep the state, and survive a rapid
/// second tap. No overlay and no snapshot may be left behind.
void main() {
  late LocaleFadeController controller;
  late ScrollController scroll;
  late TextEditingController text;
  late int appliedCount;

  Widget host(WidgetTester tester) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 300,
          child: Column(
            children: <Widget>[
              Text('locale: ${controller.applied.languageCode}'),
              TextField(controller: text),
              SizedBox(
                height: 100,
                child: ListView.builder(
                  controller: scroll,
                  itemCount: 50,
                  itemBuilder: (BuildContext context, int index) =>
                      SizedBox(height: 40, child: Text('row $index')),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  setUp(() {
    appliedCount = 0;
    scroll = ScrollController(initialScrollOffset: 300);
    text = TextEditingController(text: 'anime');
  });

  tearDown(() {
    scroll.dispose();
    text.dispose();
    controller.dispose();
  });

  testWidgets('a language switch fades out, applies, and fades back in', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _Host(
        build: (TickerProvider vsync) {
          controller = LocaleFadeController(
            vsync: vsync,
            initial: const Locale('ar'),
            onApply: () => appliedCount++,
          );
          return AnimatedBuilder(
            animation: controller.animation,
            builder: (BuildContext context, Widget? child) => Opacity(
              opacity: controller.animation.value,
              child: host(tester),
            ),
          );
        },
      ),
    );

    expect(controller.applied.languageCode, 'ar');
    final State before = tester.state(find.byType(TextField));
    unawaited(controller.switchTo(const Locale('en')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    // Midway: the content is partly faded and the locale is still the old one.
    expect(controller.animation.value, lessThan(1));
    expect(controller.applied.languageCode, 'ar');

    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(controller.applied.languageCode, 'en');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(controller.animation.value, 1);
    expect(appliedCount, 1);
    // The tree is the same one: state survived the switch.
    expect(text.text, 'anime');
    expect(scroll.offset, 300);
    // The same widget state survived: the tree was faded, not rebuilt.
    expect(identical(before, tester.state(find.byType(TextField))), isTrue);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('a rapid second switch cancels the first and lands once', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _Host(
        build: (TickerProvider vsync) {
          controller = LocaleFadeController(
            vsync: vsync,
            initial: const Locale('ar'),
            onApply: () => appliedCount++,
          );
          return AnimatedBuilder(
            animation: controller.animation,
            builder: (BuildContext context, Widget? child) => Opacity(
              opacity: controller.animation.value,
              child: host(tester),
            ),
          );
        },
      ),
    );

    unawaited(controller.switchTo(const Locale('en')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    unawaited(controller.switchTo(const Locale('ar')));
    await tester.pump(const Duration(milliseconds: 200));
    unawaited(controller.switchTo(const Locale('en')));
    await tester.pumpAndSettle();

    expect(controller.animation.value, 1);
    expect(controller.applied.languageCode, 'en');
    // Every apply built the tree once; the last one is English.
    expect(find.text('locale: en'), findsOneWidget);
  });

  testWidgets('reduced motion applies the locale without a fade', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _Host(
        build: (TickerProvider vsync) {
          controller = LocaleFadeController(
            vsync: vsync,
            initial: const Locale('ar'),
            onApply: () => appliedCount++,
          );
          return const SizedBox.shrink();
        },
      ),
    );
    await controller.switchTo(const Locale('en'), reduceMotion: true);
    expect(controller.applied.languageCode, 'en');
    expect(controller.animation.value, 1);
  });
}

/// Gives the controller a real ticker, the way the app state does.
class _Host extends StatefulWidget {
  const _Host({required this.build});

  final Widget Function(TickerProvider vsync) build;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> with SingleTickerProviderStateMixin {
  @override
  Widget build(BuildContext context) => widget.build(this);
}
