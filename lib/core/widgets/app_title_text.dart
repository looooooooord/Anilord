import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

/// Titles mix Arabic and Latin freely («Re:Zero», «ون بيس 1000»,
/// «Dr. Stone: Ryuusui»). This widget picks the dominant direction, aligns the
/// line to the start of that direction, and isolates the string so trailing
/// numbers, colons and slashes never jump to the wrong side.
class AppTitleText extends StatelessWidget {
  const AppTitleText(
    this.text, {
    this.style,
    this.maxLines,
    this.overflow = TextOverflow.ellipsis,
    this.textAlign,
    this.semanticsLabel,
    super.key,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow overflow;
  final TextAlign? textAlign;
  final String? semanticsLabel;

  /// Isolates a title only where it matters: a title that mixes scripts, or
  /// Arabic beside digits/punctuation. A pure title is left exactly as it is,
  /// so copy, search and plain text finders keep seeing the same string.
  static String isolate(String value) {
    if (!needsIsolation(value)) return value;
    return '\u2068$value\u2069';
  }

  static final RegExp _rtl = RegExp(r'[\u0590-\u08FF]');
  static final RegExp _ltr = RegExp(r'[A-Za-z]');
  static const String _neutral = '0123456789:!?.,/()[]«»"\'+-';

  static bool needsIsolation(String value) {
    final bool rtl = _rtl.hasMatch(value);
    if (!rtl) return false;
    if (_ltr.hasMatch(value)) return true;
    for (final int rune in value.runes) {
      if (_neutral.contains(String.fromCharCode(rune))) return true;
    }
    return false;
  }

  /// The direction of the dominant script in [value].
  static TextDirection directionOf(String value) =>
      Bidi.detectRtlDirectionality(value)
          ? TextDirection.rtl
          : TextDirection.ltr;

  @override
  Widget build(BuildContext context) {
    final TextDirection direction = directionOf(text);
    return Text(
      isolate(text),
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign ?? TextAlign.start,
      textDirection: direction,
      semanticsLabel: semanticsLabel ?? text,
    );
  }
}

/// Applies the same isolation to a title that is not displayed by
/// [AppTitleText], such as a share text or a notification body.
String isolatedTitle(String title) => AppTitleText.isolate(title);
