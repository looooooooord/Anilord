import 'package:intl/intl.dart' show Bidi;
import 'package:material_ui/material_ui.dart';

/// A string folded for search, with a map from every folded character back to
/// its index in the original string.
@immutable
class NormalizedSearchText {
  const NormalizedSearchText({required this.text, required this.origin});

  final String text;

  /// For each UTF-16 unit of [text], the index of the rune it came from.
  final List<int> origin;
}

String? _foldRune(int rune) {
  // Arabic diacritics and tatweel carry no meaning for a match.
  if ((rune >= 0x064B && rune <= 0x0652) || rune == 0x0640) return null;
  switch (rune) {
    case 0x0623: // أ
    case 0x0625: // إ
    case 0x0622: // آ
      return String.fromCharCode(0x0627);
    case 0x0649: // ى
      return String.fromCharCode(0x064A);
    case 0x0629: // ة
      return String.fromCharCode(0x0647);
  }
  if (rune >= 0x41 && rune <= 0x5A) {
    return String.fromCharCode(rune + 32);
  }
  if (rune >= 0x0660 && rune <= 0x0669) {
    // Arabic-Indic digits fold to their Latin shape, so ١ and 1 match.
    return String.fromCharCode(rune - 0x0660 + 0x30);
  }
  return String.fromCharCode(rune);
}

/// Lowercases Latin, removes Arabic diacritics and folds the letters the
/// search treats as the same (أ/إ/آ → ا، ة → ه، ى → ي).
NormalizedSearchText normalizeForSearch(String input) {
  final StringBuffer out = StringBuffer();
  final List<int> origin = <int>[];
  for (int index = 0; index < input.length; ) {
    final int unit = input.codeUnitAt(index);
    final bool highSurrogate = unit >= 0xD800 && unit <= 0xDBFF;
    final bool pair = highSurrogate && index + 1 < input.length;
    final int rune = pair
        ? 0x10000 +
              ((unit - 0xD800) << 10) +
              (input.codeUnitAt(index + 1) - 0xDC00)
        : unit;
    final int size = pair ? 2 : 1;
    final String? folded = _foldRune(rune);
    if (folded != null) {
      out.write(folded);
      for (int unit = 0; unit < folded.length; unit++) {
        origin.add(index);
      }
    }
    index += size;
  }
  return NormalizedSearchText(text: out.toString(), origin: origin);
}

/// The [text] with every case/diacritic-insensitive match of [query] in a bold
/// span over a neutral highlight.
List<TextSpan> highlightMatches({
  required String text,
  required String query,
  TextStyle? style,
  required TextStyle highlightStyle,
}) {
  final String needle = normalizeForSearch(query.trim()).text;
  if (needle.isEmpty) {
    return <TextSpan>[TextSpan(text: text, style: style)];
  }
  final NormalizedSearchText haystack = normalizeForSearch(text);
  if (haystack.text.isEmpty) {
    return <TextSpan>[TextSpan(text: text, style: style)];
  }

  final List<TextSpan> spans = <TextSpan>[];
  int cursor = 0;
  int from = 0;
  while (from <= haystack.text.length - needle.length) {
    final int at = haystack.text.indexOf(needle, from);
    if (at < 0) break;
    final int start = haystack.origin[at];
    final int endAt = at + needle.length - 1;
    final int endUnit = haystack.origin[endAt];
    // The match may end on the first half of a surrogate pair.
    final bool surrogate = text.codeUnitAt(endUnit) > 0xDBFF;
    final int nextRune = endUnit + (surrogate ? 2 : 1);
    if (start > cursor) {
      spans.add(TextSpan(text: text.substring(cursor, start), style: style));
    }
    spans.add(
      TextSpan(
        text: text.substring(start, nextRune),
        style: style?.merge(highlightStyle) ?? highlightStyle,
      ),
    );
    cursor = nextRune;
    from = at + needle.length;
  }
  if (spans.isEmpty) {
    return <TextSpan>[TextSpan(text: text, style: style)];
  }
  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor), style: style));
  }
  return spans;
}

/// A search-result title with its matched part emphasized.
class SearchHighlightText extends StatelessWidget {
  const SearchHighlightText({
    required this.text,
    required this.query,
    required this.highlightStyle,
    this.style,
    this.maxLines = 2,
    this.overflow = TextOverflow.ellipsis,
    super.key,
  });

  final String text;
  final String query;
  final TextStyle? style;
  final TextStyle highlightStyle;
  final int maxLines;
  final TextOverflow overflow;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: highlightMatches(
          text: text,
          query: query,
          style: style,
          highlightStyle: highlightStyle,
        ),
      ),
      maxLines: maxLines,
      overflow: overflow,
      textAlign: TextAlign.start,
      textDirection: AppTitleTextDirection.of(text),
      semanticsLabel: text,
    );
  }
}

/// The direction helper, kept here so the highlight does not import the whole
/// title widget.
abstract final class AppTitleTextDirection {
  static TextDirection of(String value) =>
      Bidi.detectRtlDirectionality(value)
          ? TextDirection.rtl
          : TextDirection.ltr;
}
