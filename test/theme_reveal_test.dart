import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/theme/theme_reveal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The appearance change opens as a circle over the old canvas instead of a
/// crossfade, and it leaves nothing behind when it is done.
void main() {
  testWidgets('the new appearance spreads from the centre of the screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const _Host());
    expect(find.byType(ClipPath), findsNothing);

    await tester.tap(find.text('toggle'));
    await tester.pump();

    expect(find.byType(ClipPath), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Mid-reveal the old canvas is still drawn under the opening circle.
    await tester.pump(const Duration(milliseconds: 160));
    expect(find.byType(ClipPath), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ClipPath), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion shows the new appearance at once', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const _Host(reduceMotion: true));
    await tester.tap(find.text('toggle'));
    await tester.pump();

    expect(find.byType(ClipPath), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

class _Host extends StatefulWidget {
  const _Host({this.reduceMotion = false});

  final bool reduceMotion;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  ThemeMode _mode = ThemeMode.light;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: _mode,
      themeAnimationDuration: Duration.zero,
      builder: (BuildContext context, Widget? child) {
        final Widget reveal = ThemeReveal(
          child: child ?? const SizedBox.shrink(),
        );
        if (!widget.reduceMotion) return reveal;
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: reveal,
        );
      },
      home: Center(
        child: TextButton(
          onPressed: () => setState(
            () => _mode = _mode == ThemeMode.light
                ? ThemeMode.dark
                : ThemeMode.light,
          ),
          child: const Text('toggle'),
        ),
      ),
    );
  }
}
