/// Helpers that recognise season/part markers in catalogue titles.
///
/// Sources publish every season as its own entry («كابتن ماجد - الجزء الأول»,
/// «كابتن ماجد الجزء الثاني» …). Results stay separate works, but they are
/// ordered so all seasons of one title sit next to each other.
library;

const Map<String, int> _ordinals = <String, int>{
  'حادي عشر': 11,
  'ثاني عشر': 12,
  'اول': 1,
  'ثاني': 2,
  'ثالث': 3,
  'رابع': 4,
  'خامس': 5,
  'سادس': 6,
  'سابع': 7,
  'ثامن': 8,
  'تاسع': 9,
  'عاشر': 10,
};

const String _ordinalWords =
    'حادي عشر|ثاني عشر|اول|أول|ثاني|ثالث|رابع|خامس|سادس|سابع|ثامن|تاسع|عاشر';

final RegExp _marker = RegExp(
  '(?:^|[\\s–—_/(])(?:ال)?(?:جزء|موسم|بارت|season|part)\\s*[:#-]?\\s*'
  '(?:ال)?($_ordinalWords|[0-9]{1,2})(?![0-9])',
  caseSensitive: false,
);

final RegExp _diacritics = RegExp('[\u064B-\u0652\u0670\u06D6-\u06ED]');
final RegExp _spaces = RegExp(r'\s+');

/// Punctuation that carries no meaning when two titles are compared.
const String _punctuation = '.,،؛:!?()[]{}«»"\'`~*_-–—/\\|+';

String _stripPunctuation(String value) {
  final buffer = StringBuffer();
  for (final rune in value.runes) {
    final char = String.fromCharCode(rune);
    if (!_punctuation.contains(char)) buffer.write(char);
  }
  return buffer.toString();
}

/// Folds Arabic letters, diacritics and case so titles compare reliably.
String normalizeArabicText(String value) => value
    .replaceAll(_diacritics, '')
    .replaceAll('أ', 'ا')
    .replaceAll('إ', 'ا')
    .replaceAll('آ', 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .toLowerCase();

/// The season/part number carried by a title, when it has one.
int? seasonNumberFromTitle(String title) {
  int? number;
  for (final match in _marker.allMatches(title)) {
    final raw = match.group(1);
    if (raw == null) continue;
    var normalized = normalizeArabicText(raw).trim();
    if (normalized.startsWith('ال')) normalized = normalized.substring(2);
    final parsed = int.tryParse(normalized) ?? _ordinals[normalized];
    if (parsed == null) continue;
    if (number == null || parsed < number) number = parsed;
  }
  return number;
}

/// The season/part label carried by a title, e.g. «الجزء الثاني».
String? seasonLabelFromTitle(String title) {
  final match = _marker.firstMatch(title);
  if (match == null) return null;
  final label = title.substring(match.start, match.end).trim();
  return label.isEmpty ? null : label;
}

/// Normalised base title used to compare seasons of the same work.
String seriesGroupKey(String title) {
  final stripped = title.replaceAll(_marker, ' ');
  final normalized = _stripPunctuation(normalizeArabicText(stripped));
  return normalized.replaceAll(_spaces, ' ').trim();
}

/// Groups items so seasons of one work are adjacent and in season order.
///
/// Items keep their own identity: nothing is merged. Only the ordering
/// changes, and groups keep the order in which they first appear.
List<T> groupTitlesBySeason<T>(
  Iterable<T> items,
  String Function(T item) titleOf,
) {
  final groups = <String, List<T>>{};
  final order = <String>[];
  for (final item in items) {
    final key = seriesGroupKey(titleOf(item));
    final group = groups[key];
    if (group == null) {
      groups[key] = <T>[item];
      order.add(key);
    } else {
      group.add(item);
    }
  }

  final result = <T>[];
  for (final key in order) {
    final group = groups[key]!;
    if (group.length == 1) {
      result.add(group.first);
      continue;
    }
    final indexed =
        <({int index, int season, T item})>[
          for (var i = 0; i < group.length; i++)
            (
              index: i,
              season: seasonNumberFromTitle(titleOf(group[i])) ?? i + 1,
              item: group[i],
            ),
        ]..sort((a, b) {
          final bySeason = a.season.compareTo(b.season);
          if (bySeason != 0) return bySeason;
          return a.index.compareTo(b.index);
        });
    result.addAll(indexed.map((entry) => entry.item));
  }
  return result;
}
