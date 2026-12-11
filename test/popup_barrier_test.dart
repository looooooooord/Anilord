import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';

/// A page with one button that opens the shared popup.
Widget _app(ThemeData theme) {
  return MaterialApp(
    theme: theme,
    home: Builder(
      builder: (BuildContext context) => Scaffold(
        body: Center(
          child: Column(
            key: const ValueKey<String>('page-body'),
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Text('page text'),
              TextButton(
                onPressed: () => unawaited(
                  AppSheets.show<void>(
                    context,
                    title: 'popup title',
                    children: const <Widget>[Text('first choice')],
                  ),
                ),
                child: const Text('open'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The colour the popup route actually paints behind its card.
Iterable<ModalBarrier> _colouredBarriers(WidgetTester tester) {
  return tester
      .widgetList<ModalBarrier>(find.byType(ModalBarrier))
      .where((ModalBarrier barrier) => barrier.color != null);
}

void main() {
  testWidgets('a popup dims the page without hiding it', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app(AppTheme.light));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // The popup opened on the shared floating surface.
    expect(find.byKey(sheetSurfaceKey), findsOneWidget);
    // The page underneath is still built and still fully opaque.
    expect(find.byKey(const ValueKey<String>('page-body')), findsOneWidget);
    expect(find.text('page text'), findsOneWidget);
    for (final FadeTransition fade in tester.widgetList<FadeTransition>(
      find.ancestor(
        of: find.byKey(const ValueKey<String>('page-body')),
        matching: find.byType(FadeTransition),
      ),
    )) {
      expect(fade.opacity.value, 1.0);
    }

    // The barrier is the soft light-mode veil, never an opaque black screen.
    final Iterable<ModalBarrier> barriers = _colouredBarriers(tester);
    expect(barriers, isNotEmpty);
    for (final ModalBarrier barrier in barriers) {
      expect(barrier.color!.a, lessThan(1.0));
      expect(
        barrier.color!.a,
        closeTo(AppMotion.sheetBarrierAlphaLight, 0.01),
      );
    }
  });

  testWidgets('dark and AMOLED dim to 60 per cent, never to black', (
    WidgetTester tester,
  ) async {
    for (final ThemeData theme in <ThemeData>[AppTheme.dark, AppTheme.black]) {
      await tester.pumpWidget(_app(theme));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byKey(sheetSurfaceKey), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('page-body')), findsOneWidget);

      final Iterable<ModalBarrier> barriers = _colouredBarriers(tester);
      expect(barriers, isNotEmpty);
      for (final ModalBarrier barrier in barriers) {
        expect(barrier.color!.a, lessThan(1.0));
        expect(
          barrier.color!.a,
          closeTo(AppMotion.sheetBarrierAlphaDark, 0.01),
        );
      }

      // Close the popup again for the next appearance.
      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();
      expect(find.byKey(sheetSurfaceKey), findsNothing);
    }
  });

  testWidgets('tapping outside closes the popup', (WidgetTester tester) async {
    await tester.pumpWidget(_app(AppTheme.light));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byKey(sheetSurfaceKey), findsOneWidget);

    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();

    expect(find.byKey(sheetSurfaceKey), findsNothing);
    expect(find.byKey(const ValueKey<String>('page-body')), findsOneWidget);
  });
}
