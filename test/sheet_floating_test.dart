import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';

void main() {
  testWidgets('a sheet floats clear of all four screen edges', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => unawaited(
                  AppSheets.show<void>(
                    context,
                    title: 'تنزيل الحلقة',
                    children: const <Widget>[Text('خيار')],
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final Rect sheet = tester.getRect(find.byKey(sheetSurfaceKey));
    final Size screen = tester.view.physicalSize / tester.view.devicePixelRatio;

    expect(sheet.left, AppMotion.sheetMargin);
    expect(sheet.right, screen.width - AppMotion.sheetMargin);
    expect(sheet.top, greaterThan(0));
    // The card stops one margin plus the safe area above the bottom edge.
    expect(
      sheet.bottom,
      lessThanOrEqualTo(screen.height - AppMotion.sheetMargin),
    );
  });
}
