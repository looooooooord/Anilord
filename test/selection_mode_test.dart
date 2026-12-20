import 'package:anilord/core/widgets/selection_mode.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

void main() {
  group('selection mode', () {
    test('the count never goes below zero and clears', () {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(selectionModeProvider), 0);

      container.read(selectionModeProvider.notifier).setCount(3);
      expect(container.read(selectionModeProvider), 3);

      container.read(selectionModeProvider.notifier).setCount(-2);
      expect(container.read(selectionModeProvider), 0);

      container.read(selectionModeProvider.notifier).setCount(1);
      container.read(selectionModeProvider.notifier).clear();
      expect(container.read(selectionModeProvider), 0);
    });

    testWidgets('the mark only shows while a selection is running', (
      WidgetTester tester,
    ) async {
      Widget wrap({required bool selecting, required bool selected}) {
        return MaterialApp(
          home: Scaffold(
            body: SelectableCard(
              selecting: selecting,
              selected: selected,
              child: const SizedBox(width: 120, height: 160),
            ),
          ),
        );
      }

      await tester.pumpWidget(wrap(selecting: false, selected: false));
      expect(find.byType(SelectionMark), findsNothing);

      await tester.pumpWidget(wrap(selecting: true, selected: false));
      await tester.pumpAndSettle();
      expect(find.byType(SelectionMark), findsOneWidget);
      expect(find.byIcon(PhosphorIconsFill.check), findsNothing);

      await tester.pumpWidget(wrap(selecting: true, selected: true));
      await tester.pumpAndSettle();
      expect(find.byIcon(PhosphorIconsFill.check), findsOneWidget);
    });

    testWidgets('the mark does not swallow taps meant for the card', (
      WidgetTester tester,
    ) async {
      int taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SelectableCard(
              selecting: true,
              selected: true,
              child: GestureDetector(
                onTap: () => taps++,
                child: const SizedBox(
                  key: ValueKey<String>('tile'),
                  width: 120,
                  height: 160,
                  child: ColoredBox(color: Color(0xFF222222)),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('tile')));
      expect(taps, 1);
    });
  });
}
