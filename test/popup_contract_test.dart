import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/content_kind_chooser.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const Color _pageColor = Color(0xFF00C853);

Widget _app({
  required ThemeData theme,
  required Widget home,
  double textScale = 1.0,
}) {
  return MaterialApp(
    theme: theme,
    locale: const Locale('ar'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    builder: (BuildContext context, Widget? child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child ?? const SizedBox.shrink(),
    ),
    home: home,
  );
}

Widget _triggerPage(GlobalKey boundaryKey) {
  return RepaintBoundary(
    key: boundaryKey,
    child: Scaffold(
      backgroundColor: _pageColor,
      body: Builder(
        builder: (BuildContext context) => Center(
          child: TextButton(
            onPressed: () {
              // Each test opens one popup; the opener is chosen by the
              // surrounding test through a static callback.
              _open(context);
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
}

void Function(BuildContext context) _open = (_) {};

class _Pixel {
  const _Pixel(this.r, this.g, this.b);
  final int r;
  final int g;
  final int b;
}

Future<_Pixel> _sample(WidgetTester tester, GlobalKey key) async {
  final _Pixel? pixel = await tester.runAsync(() async {
    final RenderRepaintBoundary boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final ui.Image image = await boundary.toImage(pixelRatio: 1);
    final int width = image.width;
    final ByteData? bytes = await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    image.dispose();
    const int x = 4;
    const int y = 4;
    final int index = (y * width + x) * 4;
    return _Pixel(
      bytes!.getUint8(index),
      bytes.getUint8(index + 1),
      bytes.getUint8(index + 2),
    );
  });
  return pixel!;
}

void popupTest(String name, WidgetTesterCallback body) {
  testWidgets(name, (WidgetTester tester) async {
    // Runs inside the test zone so the queue future belongs to this test.
    AppSheets.debugResetQueue();
    try {
      await body(tester);
    } finally {
      // Tear the app down cleanly so no route state leaks to the next test.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      AppSheets.debugResetQueue();
    }
  });
}

void main() {
  final Map<String, void Function(BuildContext)> openers =
      <String, void Function(BuildContext)>{
        'sheet': (BuildContext c) {
          AppSheets.show<void>(
            c,
            title: 'عنوان',
            children: const <Widget>[Text('sheet-marker')],
          );
        },
        'raw': (BuildContext c) {
          AppSheets.raw<void>(
            c,
            builder: (_) => const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Text('raw-marker'),
            ),
          );
        },
        'centered': (BuildContext c) {
          AppSheets.centered<void>(
            c,
            builder: (_) => const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Text('centered-marker'),
            ),
          );
        },
        'dialog': (BuildContext c) {
          AppSheets.dialog<void>(
            c,
            title: 'تأكيد',
            message: 'dialog-marker',
            primaryLabel: 'موافق',
            secondaryLabel: 'إلغاء',
          );
        },
      };
  final Map<String, String> markers = <String, String>{
    'sheet': 'sheet-marker',
    'raw': 'raw-marker',
    'centered': 'centered-marker',
    'dialog': 'dialog-marker',
  };
  final Map<String, ThemeData> themes = <String, ThemeData>{
    'light': AppTheme.light,
    'dark': AppTheme.dark,
    'black': AppTheme.black,
  };

  for (final MapEntry<String, ThemeData> theme in themes.entries) {
    for (final MapEntry<String, void Function(BuildContext)> opener
        in openers.entries) {
      popupTest('${opener.key} keeps the page painted in ${theme.key}', (
        WidgetTester tester,
      ) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        _open = opener.value;
        final GlobalKey boundaryKey = GlobalKey();
        await tester.pumpWidget(
          _app(theme: theme.value, home: _triggerPage(boundaryKey)),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        final Finder marker = find.text(markers[opener.key]!);
        expect(marker, findsOneWidget);
        final ModalRoute<dynamic> route = ModalRoute.of(
          tester.element(marker),
        )!;
        expect(route.opaque, isFalse);
        expect(route.maintainState, isTrue);
        expect(find.byType(BackdropFilter), findsNothing);

        final _Pixel pixel = await _sample(tester, boundaryKey);
        expect(
          pixel.g,
          greaterThan(45),
          reason: 'page is still visible dimmed',
        );
        expect(pixel.g, greaterThan(pixel.r + 20));
        expect(pixel.g + pixel.r + pixel.b, greaterThan(45));

        // Close so the serialised popup queue starts clean for the next test.
        Navigator.of(tester.element(marker)).pop();
        await tester.pumpAndSettle();
      });
    }
  }

  popupTest('only one popup is shown at a time', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    _open = (BuildContext c) {
      AppSheets.show<void>(
        c,
        title: 'first',
        children: const <Widget>[Text('first body')],
      );
      AppSheets.show<void>(
        c,
        title: 'second',
        children: const <Widget>[Text('second body')],
      );
    };
    final GlobalKey boundaryKey = GlobalKey();
    await tester.pumpWidget(
      _app(theme: AppTheme.light, home: _triggerPage(boundaryKey)),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('first'), findsOneWidget);
    expect(find.text('second'), findsNothing);

    Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
    await tester.pumpAndSettle();
    expect(find.text('second'), findsOneWidget);
    expect(find.text('first'), findsNothing);
  });

  popupTest('popups do not overflow on small, large-font, landscape, tablet', (
    WidgetTester tester,
  ) async {
    final List<({String name, Size size, double scale})> cases =
        <({String name, Size size, double scale})>[
          (name: 'small phone 2x font', size: const Size(320, 568), scale: 2.0),
          (name: 'landscape', size: const Size(740, 360), scale: 1.0),
          (name: 'tablet', size: const Size(1024, 1366), scale: 1.0),
        ];
    for (final ({String name, Size size, double scale}) item in cases) {
      for (final String kind in <String>['sheet', 'dialog', 'centered']) {
        tester.view.physicalSize = item.size;
        tester.view.devicePixelRatio = 1;
        _open = switch (kind) {
          'sheet' => (BuildContext c) {
            AppSheets.show<void>(
              c,
              title: 'عنوان طويل جداً لاختبار عدم القص في النوافذ المنبثقة',
              children: <Widget>[
                Text('محتوى طويل ' * 12),
                const SizedBox(height: AppSpacing.md),
                const Text('سطر ثانوي'),
              ],
              footer: FilledButton(
                onPressed: () {},
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, AppPopupRules.buttonHeight),
                ),
                child: const Text('تطبيق'),
              ),
            );
          },
          'dialog' => (BuildContext c) {
            AppSheets.dialog<void>(
              c,
              title: 'عنوان طويل جداً للتأكيد',
              message: 'نص طويل ' * 20,
              primaryLabel: 'موافق على الإجراء',
              secondaryLabel: 'إلغاء',
            );
          },
          _ => (BuildContext c) {
            AppSheets.centered<void>(
              c,
              builder: (_) => const Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: Text('محتوى قصير'),
              ),
            );
          },
        };
        final GlobalKey boundaryKey = GlobalKey();
        await tester.pumpWidget(
          _app(
            theme: AppTheme.light,
            home: _triggerPage(boundaryKey),
            textScale: item.scale,
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '${item.name} overflow in $kind',
        );
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pumpAndSettle();
      }
    }
    tester.view.reset();
  });

  popupTest('content-type chooser has three clean one-line rows', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Set<ContentKind> selected = <ContentKind>{...ContentKind.values};
    await tester.pumpWidget(
      _app(
        theme: AppTheme.light,
        textScale: 1.5,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 280,
              child: StatefulBuilder(
                builder: (BuildContext context, StateSetter setState) {
                  return ContentKindChooser(
                    selected: selected,
                    onChanged: (Set<ContentKind> next) =>
                        setState(() => selected = next),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('الكل'), findsOneWidget);
    expect(find.text('أنمي'), findsOneWidget);
    expect(find.text('أنمي مدبلج'), findsOneWidget);
    for (final Element element in find.byType(Text).evaluate()) {
      final Text text = element.widget as Text;
      if (<String>['الكل', 'أنمي', 'أنمي مدبلج'].contains(text.data)) {
        expect(text.maxLines, 1);
        expect(text.overflow, TextOverflow.ellipsis);
      }
    }
    for (final String key in <String>[
      'content-kind-all',
      'content-kind-anime',
      'content-kind-dubbed',
    ]) {
      expect(
        tester.getSize(find.byKey(ValueKey<String>(key))).height,
        greaterThanOrEqualTo(AppPopupRules.rowMinHeight - 0.1),
      );
    }
    await tester.tap(find.byKey(const ValueKey<String>('content-kind-anime')));
    await tester.pump();
    expect(selected, <ContentKind>{ContentKind.anime});
    await tester.tap(find.byKey(const ValueKey<String>('content-kind-dubbed')));
    await tester.pump();
    expect(selected, <ContentKind>{ContentKind.anime, ContentKind.dubbed});
  });

  test('no popup is opened through a raw or opaque route in lib/', () {
    final List<String> forbidden = <String>[
      'showDialog(',
      'showModalBottomSheet(',
      'opaque: true',
      'opaque:true',
    ];
    final List<String> hits = <String>[];
    for (final FileSystemEntity entity in Directory(
      'lib',
    ).listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final String path = entity.path.replaceAll('\\', '/');
      if (path.endsWith('lib/core/widgets/app_sheet.dart')) continue;
      final String text = entity.readAsStringSync();
      for (final String token in forbidden) {
        if (text.contains(token)) hits.add('$path: $token');
      }
    }
    expect(hits, isEmpty);
  });
}
