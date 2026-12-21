import 'package:anilord/core/widgets/balanced_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

TextPainter _painter(String text, TextStyle style) => TextPainter(
  text: TextSpan(text: text, style: style),
  textDirection: TextDirection.ltr,
  maxLines: 2,
)..layout(maxWidth: 1000);

List<String> _lines(String text, TextStyle style, double width) {
  final TextPainter painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    maxLines: 2,
  )..layout(maxWidth: width);
  final List<String> lines = <String>[];
  final int count = painter.computeLineMetrics().length;
  int start = 0;
  for (int line = 0; line < count && start < text.length; line++) {
    final TextRange boundary = painter.getLineBoundary(
      TextPosition(offset: start),
    );
    final int end = boundary.end;
    lines.add(text.substring(start, end).trim());
    if (end <= start) break;
    start = end;
  }
  painter.dispose();
  return lines;
}

void main() {
  const TextStyle style = TextStyle(fontSize: 16, height: 1.4);

  setUp(debugClearBalancedTextCache);

  test('the balanced width is narrower and keeps the line count', () {
    const String title =
        'The Journey of a Very Determined Hero Through the Northern Lands';
    final double width = balancedWidth(
      text: title,
      style: style,
      maxWidth: 320,
      maxLines: 2,
    );
    expect(width, lessThanOrEqualTo(320));
    expect(width, greaterThan(100));

    final TextPainter original = _painter(title, style)..layout(maxWidth: 320);
    final TextPainter balanced = TextPainter(
      text: const TextSpan(text: title, style: style),
      maxLines: 2,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width);
    expect(
      balanced.computeLineMetrics().length,
      original.computeLineMetrics().length,
    );
    original.dispose();
    balanced.dispose();
  });

  test('long Arabic and English titles have no orphan line', () {
    const String english =
        'The Journey of a Very Determined Hero Through the Northern Lands';
    const String arabic =
        'رحلة بطل شديد العزيمة عبر الأراضي الشمالية البعيدة والقرى الصغيرة';
    for (final String title in <String>[english, arabic]) {
      final double width = balancedWidth(
        text: title,
        style: style,
        maxWidth: 300,
        maxLines: 2,
      );
      final List<String> lines = _lines(title, style, width);
      expect(lines.length, 2, reason: title);
      for (final String line in lines) {
        expect(
          line
              .split(RegExp(r'\s+'))
              .where((String word) => word.isNotEmpty)
              .length,
          greaterThanOrEqualTo(2),
          reason: '«$line» must not be a lonely word',
        );
      }
    }
  });

  test('a single-line title skips balancing', () {
    final double width = balancedWidth(
      text: 'Short',
      style: style,
      maxWidth: 300,
    );
    expect(width, 300);
  });

  test('results are memoized by text, style and width', () {
    debugClearBalancedTextCache();
    const String title = 'A title long enough to wrap over two balanced lines';
    final double first = balancedWidth(
      text: title,
      style: style,
      maxWidth: 260,
    );
    expect(debugBalancedTextCacheSize(), 1);
    final double second = balancedWidth(
      text: title,
      style: style,
      maxWidth: 260,
    );
    expect(second, first);
    expect(debugBalancedTextCacheSize(), 1);

    balancedWidth(text: title, style: style, maxWidth: 300);
    expect(debugBalancedTextCacheSize(), 2);
  });

  testWidgets('BalancedText lays out within the balanced width', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 280,
            child: BalancedText(
              'The Journey of a Very Determined Hero Through the Northern Lands',
              maxLines: 2,
              style: style,
            ),
          ),
        ),
      ),
    );
    final Size size = tester.getSize(find.byType(BalancedText));
    expect(size.width, lessThanOrEqualTo(280));
    expect(find.textContaining('Journey'), findsOneWidget);
  });
}
