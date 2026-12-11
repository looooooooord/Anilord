import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';

Widget _host({
  required ThemeData theme,
  required TextDirection direction,
  required double scale,
}) {
  return MaterialApp(
    theme: theme,
    home: Directionality(
      textDirection: direction,
      child: Scaffold(
        body: ListView(
          children: <Widget>[
            SettingsSection(
              title: direction == TextDirection.rtl ? 'المشاهدة' : 'Watching',
              children: <Widget>[
                SettingsRow(
                  icon: PhosphorIconsRegular.television,
                  title: direction == TextDirection.rtl
                      ? 'المشغل'
                      : 'Player settings',
                  value: '720p',
                  onTap: () {},
                ),
                SettingsRow(
                  icon: PhosphorIconsRegular.funnel,
                  title: direction == TextDirection.rtl
                      ? 'المحتوى المعروض'
                      : 'Shown content',
                  value: direction == TextDirection.rtl
                      ? 'كل الأعمار'
                      : 'All ages',
                  onTap: () {},
                ),
                SettingsRow(
                  icon: PhosphorIconsRegular.downloadSimple,
                  title: direction == TextDirection.rtl
                      ? 'التنزيل والتخزين'
                      : 'Downloads and storage',
                  onTap: () {},
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

void main() {
  for (final ThemeData theme in <ThemeData>[
    AppTheme.light,
    AppTheme.dark,
    AppTheme.black,
  ]) {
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
        for (final TextDirection direction in TextDirection.values) {
          testWidgets(
            'rows hold at ${size.width}x${size.height}, ${scale}x, '
            '${direction.name}, brightness ${theme.brightness.name}',
            (WidgetTester tester) async {
              tester.view.physicalSize = size;
              tester.view.devicePixelRatio = 1;
              addTearDown(tester.view.reset);

              await tester.pumpWidget(
                MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: _host(
                    theme: theme,
                    direction: direction,
                    scale: scale,
                  ),
                ),
              );
              await tester.pump();

              expect(tester.takeException(), isNull);
              // Two hairlines for three rows, and every row is a full target.
              expect(find.byType(SettingsDivider), findsNWidgets(2));
              for (final Element element in find
                  .byType(SettingsRow)
                  .evaluate()) {
                final Size row = tester.getSize(find.byWidget(element.widget));
                expect(row.height, greaterThanOrEqualTo(56));
              }
              expect(find.byType(SettingsChevron), findsNWidgets(3));
            },
          );
        }
      }
    }
  }

  testWidgets('a value never pushes the chevron out of the row', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 640),
          textScaler: TextScaler.linear(1.3),
        ),
        child: _host(
          theme: AppTheme.dark,
          direction: TextDirection.rtl,
          scale: 1.3,
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    final double rowWidth = tester.getSize(find.byType(SettingsRow).first).width;
    final double chevronX = tester
        .getCenter(find.byType(SettingsChevron).first)
        .dx;
    // In RTL the chevron sits at the left edge, inside the row.
    expect(chevronX, greaterThan(0));
    expect(chevronX, lessThan(rowWidth));
  });
}
