import 'package:anilord/features/auth/presentation/profile_completion_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('UI-02 completion step slide direction', () {
    test('pure offset is mirrored for RTL', () {
      expect(
        completionStepSlideBegin(
          forward: true,
          incoming: true,
          direction: TextDirection.ltr,
        ),
        const Offset(0.08, 0),
      );
      expect(
        completionStepSlideBegin(
          forward: true,
          incoming: true,
          direction: TextDirection.rtl,
        ),
        const Offset(-0.08, 0),
      );
      expect(
        completionStepSlideBegin(
          forward: false,
          incoming: true,
          direction: TextDirection.rtl,
        ),
        const Offset(0.08, 0),
      );
    });

    Future<double> incomingDx(
      WidgetTester tester, {
      required TextDirection direction,
    }) async {
      Widget probe(int step) => Directionality(
        textDirection: direction,
        child: AnimatedSwitcher(
          duration: const Duration(seconds: 1),
          transitionBuilder: (Widget child, Animation<double> animation) =>
              CompletionSlideTransition(
                forward: true,
                step: step,
                animation: animation,
                child: child,
              ),
          child: SizedBox(key: ValueKey<int>(step)),
        ),
      );
      await tester.pumpWidget(probe(0));
      await tester.pumpWidget(probe(1));
      await tester.pump(const Duration(milliseconds: 10));
      final Finder slide = find.ancestor(
        of: find.byKey(const ValueKey<int>(1)),
        matching: find.byType(SlideTransition),
      );
      expect(slide, findsOneWidget);
      return tester.widget<SlideTransition>(slide).position.value.dx;
    }

    testWidgets('LTR forward step enters from the right', (tester) async {
      final double dx = await incomingDx(tester, direction: TextDirection.ltr);
      expect(dx, greaterThan(0));
    });

    testWidgets('RTL forward step enters from the left', (tester) async {
      final double dx = await incomingDx(tester, direction: TextDirection.rtl);
      expect(dx, lessThan(0));
    });
  });
}
