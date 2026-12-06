import 'dart:collection';

import 'package:material_ui/material_ui.dart';

/// A multi-line title whose width is the narrowest one that keeps the same
/// line count: the lines come out balanced, with no lonely orphan word.
///
/// Single-line titles and titles that already fit skip all measurement. The
/// result is memoized in a small LRU keyed by text, style, width, locale and
/// line limit, so a list rebuild never pays for it twice.
class BalancedText extends StatelessWidget {
  const BalancedText(
    this.text, {
    this.style,
    this.maxLines = 2,
    this.overflow = TextOverflow.ellipsis,
    this.textAlign = TextAlign.start,
    this.textDirection,
    this.semanticsLabel,
    super.key,
  });

  final String text;
  final TextStyle? style;
  final int maxLines;
  final TextOverflow overflow;
  final TextAlign textAlign;
  final TextDirection? textDirection;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    if (maxLines <= 1) {
      return Text(
        text,
        style: style,
        maxLines: maxLines,
        overflow: overflow,
        textAlign: textAlign,
        semanticsLabel: semanticsLabel,
      );
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double maxWidth = constraints.maxWidth;
        if (!maxWidth.isFinite || maxWidth <= 0) {
          return _text(maxWidth);
        }
        final TextDirection direction =
            textDirection ?? Directionality.of(context);
        final double width = balancedWidth(
          text: text,
          style: style ?? DefaultTextStyle.of(context).style,
          maxWidth: maxWidth,
          maxLines: maxLines,
          textDirection: direction,
          locale: Localizations.maybeLocaleOf(context),
        );
        return SizedBox(width: width, child: _text(width));
      },
    );
  }

  Widget _text(double width) => Text(
    text,
    style: style,
    maxLines: maxLines,
    overflow: overflow,
    textAlign: textAlign,
    textDirection: textDirection,
    semanticsLabel: semanticsLabel,
  );
}

final LinkedHashMap<String, double> _cache = LinkedHashMap<String, double>();
const int _cacheLimit = 128;

/// Measures the narrowest width in `[0.35 × maxWidth, maxWidth]` that yields the
/// same number of lines as [maxWidth]. Pure and testable.
double balancedWidth({
  required String text,
  required TextStyle style,
  required double maxWidth,
  int maxLines = 2,
  TextDirection textDirection = TextDirection.ltr,
  Locale? locale,
}) {
  if (text.trim().isEmpty || maxWidth <= 0) return maxWidth;
  final String key =
      '$text\u0000${style.hashCode}\u0000${maxWidth.round()}\u0000'
      '$maxLines\u0000${textDirection.name}\u0000${locale?.toLanguageTag()}';
  final double? cached = _cache.remove(key);
  if (cached != null) {
    _cache[key] = cached;
    return cached;
  }

  // Measure the natural wrap: a maxLines cap would make every narrow width
  // look like it fits, defeating the search.
  int lineCount(double width) {
    final TextPainter painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: textDirection,
      locale: locale,
    )..layout(maxWidth: width);
    final int count = painter.computeLineMetrics().length;
    painter.dispose();
    return count;
  }

  final int target = lineCount(maxWidth);
  if (target <= 1 || target > maxLines) {
    _store(key, maxWidth);
    return maxWidth;
  }

  double low = maxWidth * 0.35;
  double high = maxWidth;
  for (int step = 0; step < 6; step++) {
    final double mid = (low + high) / 2;
    if (lineCount(mid) <= target) {
      high = mid;
    } else {
      low = mid;
    }
  }
  // A hair of slack avoids a reflow caused by sub-pixel rounding.
  final double result = (high + 0.5).clamp(0.0, maxWidth);
  _store(key, result);
  return result;
}

void _store(String key, double value) {
  _cache[key] = value;
  while (_cache.length > _cacheLimit) {
    _cache.remove(_cache.keys.first);
  }
}

/// Visible for tests: how many balances are currently remembered.
@visibleForTesting
int debugBalancedTextCacheSize() => _cache.length;

@visibleForTesting
void debugClearBalancedTextCache() => _cache.clear();
