/// Accurate title normalization shared by recommendations and search.
///
/// The rules are deliberately strict: titles are compared after folding
/// Arabic, case, diacritics and punctuation, and after removing season/part
/// markers, type words and dub words. A franchise key is the remaining base
/// title; the removed markers are kept beside it so seasons and versions can
/// be ordered and grouped without guessing.
library;

import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/support/arabic_text.dart';

const Map<String, int> _ordinals = <String, int>{
  'اول': 1,
  'اولي': 1,
  'حادي عشر': 11,
  'ثاني عشر': 12,
  'ثاني': 2,
  'ثانيه': 2,
  'ثالث': 3,
  'ثالثه': 3,
  'رابع': 4,
  'رابعه': 4,
  'خامس': 5,
  'خامسه': 5,
  'سادس': 6,
  'سادسه': 6,
  'سابع': 7,
  'سابعه': 7,
  'ثامن': 8,
  'ثامنه': 8,
  'تاسع': 9,
  'تاسعه': 9,
  'عاشر': 10,
  'عاشره': 10,
  'first': 1,
  'second': 2,
  'third': 3,
  'fourth': 4,
  'fifth': 5,
  'sixth': 6,
  'seventh': 7,
  'eighth': 8,
  'ninth': 9,
  'tenth': 10,
};

const Map<String, int> _roman = <String, int>{
  'i': 1,
  'ii': 2,
  'iii': 3,
  'iv': 4,
  'v': 5,
  'vi': 6,
  'vii': 7,
  'viii': 8,
  'ix': 9,
  'x': 10,
  'xi': 11,
  'xii': 12,
};

final RegExp _diacritics = RegExp('[\u064B-\u0652\u0670\u0640\u06D6-\u06ED]');
final RegExp _spaces = RegExp(r'\s+');

String _asciiDigits(String value) {
  final StringBuffer out = StringBuffer();
  for (final int rune in value.runes) {
    if (rune >= 0x0660 && rune <= 0x0669) {
      out.write(rune - 0x0660);
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      out.write(rune - 0x06F0);
    } else {
      out.writeCharCode(rune);
    }
  }
  return out.toString();
}

/// Folds Arabic letters, case, diacritics and digits, and turns punctuation
/// into spaces. The result has single spaces and no leading/trailing spaces.
String foldTitle(String input) {
  final String value = _asciiDigits(normalizeArabicText(input))
      .replaceAll(_diacritics, '')
      .replaceAll('ـ', ' ');
  final StringBuffer out = StringBuffer();
  for (final int rune in value.runes) {
    final String char = String.fromCharCode(rune);
    final bool word =
        (rune >= 0x30 && rune <= 0x39) ||
        (rune >= 0x61 && rune <= 0x7A) ||
        (rune >= 0x0621 && rune <= 0x064A);
    out.write(word ? char : ' ');
  }
  return out.toString().replaceAll(_spaces, ' ').trim();
}

const String _ordinalPattern =
    r'حادي\s+عشر|ثاني\s+عشر|اول[يي]?|ثاني[هي]?|ثالث[هي]?|رابع[هي]?|خامس[هي]?|'
    r'سادس[هي]?|سابع[هي]?|ثامن[هي]?|تاسع[هي]?|عاشر[هي]?|'
    'first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth';

final RegExp _arabicMarker = RegExp(
  '${r'(?:^|\s)(?:ال)?(?:موسم|جزء|بارت)\s*[:#\-]?\s*(?:ال)?('}'
  '$_ordinalPattern'
  '${r'|[0-9]{1,2})(?![0-9])'}',
  caseSensitive: false,
);

final RegExp _englishMarker = RegExp(
  '${r'(?:^|\s)(?:season|part)\s*[:#\-]?\s*('}'
  '$_ordinalPattern'
  '${r'|[0-9]{1,2}|xii|xi|x|ix|viii|vii|vi|iv|v|iii|ii|i)\b'}',
  caseSensitive: false,
);

final RegExp _numberedSeason = RegExp(
  r'(?:^|\s)([0-9]{1,2})(?:st|nd|rd|th)\s+season\b',
  caseSensitive: false,
);

final RegExp _typeTail = RegExp(
  r'(?:^|\s)(?:the\s+)?(?:movie|film|ova|oav|ona|special|specials|'
  r'فيلم|الفيلم|اوفا|أوفا|اونا|أونا|حلقه\s+خاصه|خاصه|خاص)\s*(?=\s|$)',
  caseSensitive: false,
);

final RegExp _dubTail = RegExp(
  r'(?:^|\s)(?:مدبلج\s+عربي|النسخه\s+المدبلجه|مدبلج[هة]?|دبلج[هة]?|'
  r'dubbed|dub|مترجم[هة]?|subbed|sub)\s*(?=\s|$)',
  caseSensitive: false,
);

final RegExp _upcomingWord = RegExp(
  r'(?:^|\s)(?:قريبا|قادم|upcoming|coming\s+soon)\s*(?=\s|$)',
  caseSensitive: false,
);

int? _ordinalValue(String raw) {
  final String cleaned = foldTitle(raw).trim();
  if (cleaned.isEmpty) return null;
  final int? number = int.tryParse(cleaned);
  if (number != null) return number;
  return _ordinals[cleaned] ?? _roman[cleaned];
}

final RegExp _romanToken = RegExp(
  r'\b(xii|xi|x|ix|viii|vii|vi|iv|v|iii|ii|i)\b',
);

int? _firstMarkerNumber(String raw, {required RegExp pattern}) {
  for (final RegExpMatch match in pattern.allMatches(raw)) {
    final String? token = match.group(1);
    final int? value = token == null ? null : _ordinalValue(token);
    if (value != null) return value;
  }
  return null;
}

/// What a title says about the work after the noise is removed.
class TitleInfo {
  const TitleInfo({
    required this.raw,
    required this.baseKey,
    required this.queryTitle,
    required this.seasonNumber,
    this.typeHint,
    this.dub = false,
    this.upcoming = false,
  });

  final String raw;

  /// Normalized base title without markers, type words or dub words.
  final String baseKey;

  /// Readable base title used to ask a source for its relatives.
  final String queryTitle;

  final int? seasonNumber;
  final AnimeType? typeHint;
  final bool dub;
  final bool upcoming;
}

TitleInfo parseTitle(String raw) {
  final String original = raw.trim();
  final String folded = foldTitle(original);

  final bool dub = _dubTail.hasMatch(folded);
  final bool upcoming = _upcomingWord.hasMatch(folded);

  AnimeType? typeHint;
  if (RegExp(r'(?:^|\s)(?:the\s+)?(?:movie|film|فيلم|الفيلم)(?=\s|$)')
      .hasMatch(folded)) {
    typeHint = AnimeType.movie;
  } else if (RegExp(r'(?:^|\s)(?:ova|oav|اوفا|أوفا)(?=\s|$)')
      .hasMatch(folded)) {
    typeHint = AnimeType.ova;
  } else if (RegExp(r'(?:^|\s)(?:ona|اونا|أونا)(?=\s|$)').hasMatch(folded)) {
    typeHint = AnimeType.ona;
  } else if (RegExp(
    r'(?:^|\s)(?:special|specials|حلقه\s+خاصه|خاصه|خاص)(?=\s|$)',
  ).hasMatch(folded)) {
    typeHint = AnimeType.special;
  }

  int? season =
      _firstMarkerNumber(folded, pattern: _arabicMarker) ??
      _firstMarkerNumber(folded, pattern: _englishMarker) ??
      _firstMarkerNumber(folded, pattern: _numberedSeason);
  if (season == null) {
    // A bare trailing roman numeral is a season marker: «Naruto II».
    final Iterable<RegExpMatch> matches = _romanToken.allMatches(folded);
    if (matches.isNotEmpty) {
      final RegExpMatch last = matches.last;
      if (last.end == folded.length) {
        season = _roman[last.group(1)];
      }
    }
  }

  String stripped = folded
      .replaceAll(_arabicMarker, ' ')
      .replaceAll(_englishMarker, ' ')
      .replaceAll(_numberedSeason, ' ')
      .replaceAll(_typeTail, ' ')
      .replaceAll(_dubTail, ' ')
      .replaceAll(_upcomingWord, ' ')
      .replaceAll(_spaces, ' ')
      .trim();

  // Strip a leftover roman numeral only when it is the last token.
  stripped = stripped
      .replaceFirst(
        RegExp(r'\s*\b(xii|xi|x|ix|viii|vii|vi|iv|v|iii|ii|i)\b\s*$'),
        '',
      )
      .trim();

  final String queryTitle = original
      .replaceAll(
        RegExp(
          r'\b(?:season|part)\s*[:#-]?\s*(?:the\s+)?(?:[0-9]{1,2}|first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|xii|xi|x|ix|viii|vii|vi|iv|v|iii|ii|i)\b',
          caseSensitive: false,
        ),
        ' ',
      )
      .replaceAll(
        RegExp(r'\b[0-9]{1,2}(?:st|nd|rd|th)\s+season\b', caseSensitive: false),
        ' ',
      )
      .replaceAll(
        RegExp(
          r'(?:^|\s)(?:ال)?(?:موسم|جزء|بارت)\s*[:#-]?\s*(?:ال)?(?:' +
              _ordinalPattern +
              r'|[0-9]{1,2})(?![0-9])',
          caseSensitive: false,
        ),
        ' ',
      )
      .replaceAll(
        RegExp(
          r'(?:^|\s)(?:the\s+)?(?:movie|film|ova|oav|ona|special|specials|فيلم|الفيلم|اوفا|أوفا|اونا|أونا|حلقه\s+خاصه|خاصه|خاص)(?=\s|$)',
          caseSensitive: false,
        ),
        ' ',
      )
      .replaceAll(
        RegExp(
          r'(?:^|\s)(?:مدبلج[هة]?|دبلج[هة]?|dubbed|dub|مترجم[هة]?|subbed)(?=\s|$)',
          caseSensitive: false,
        ),
        ' ',
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s\-–—:.,/]+|[\s\-–—:.,/]+$'), '')
      .trim();

  return TitleInfo(
    raw: original,
    baseKey: stripped.isEmpty ? folded : stripped,
    queryTitle: queryTitle.isEmpty ? original : queryTitle,
    seasonNumber: season,
    typeHint: typeHint,
    dub: dub,
    upcoming: upcoming,
  );
}

/// Base keys of a title and its alternative title, used to compare works.
Set<String> franchiseKeysOf(String title, {String? alternativeTitle}) {
  final Set<String> keys = <String>{};
  final TitleInfo primary = parseTitle(title);
  if (primary.baseKey.isNotEmpty) keys.add(primary.baseKey);
  final String? alt = alternativeTitle?.trim();
  if (alt != null && alt.isNotEmpty) {
    final TitleInfo secondary = parseTitle(alt);
    if (secondary.baseKey.isNotEmpty) keys.add(secondary.baseKey);
  }
  return keys;
}

Set<String> franchiseKeysOfSummary(AnimeSummary anime) =>
    franchiseKeysOf(anime.title, alternativeTitle: anime.alternativeTitle);

/// The same title folded, without season/part/type/dub words. Kept as an alias
/// for callers that only need the normalized base.
String franchiseKey(String title) => parseTitle(title).baseKey;

/// Similarity of two base titles, 0..1, by shared words and edit distance.
double titleSimilarity(String a, String b) {
  final String left = foldTitle(a);
  final String right = foldTitle(b);
  if (left.isEmpty || right.isEmpty) return 0;
  if (left == right) return 1;
  final Set<String> leftWords = left.split(' ').toSet();
  final Set<String> rightWords = right.split(' ').toSet();
  final int shared = leftWords.intersection(rightWords).length;
  final int union = leftWords.union(rightWords).length;
  final double jaccard = union == 0 ? 0 : shared / union;
  final int distance = levenshtein(left, right);
  final int longest = left.length > right.length ? left.length : right.length;
  final double charScore = longest == 0 ? 0 : 1 - distance / longest;
  return jaccard >= charScore ? jaccard : charScore;
}

/// Levenshtein distance, capped for speed on long titles.
int levenshtein(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  List<int> previous = List<int>.generate(b.length + 1, (int i) => i);
  for (int i = 1; i <= a.length; i++) {
    final List<int> current = List<int>.filled(b.length + 1, 0);
    current[0] = i;
    final int ca = a.codeUnitAt(i - 1);
    for (int j = 1; j <= b.length; j++) {
      final int cost = ca == b.codeUnitAt(j - 1) ? 0 : 1;
      final int deletion = previous[j] + 1;
      final int insertion = current[j - 1] + 1;
      final int substitution = previous[j - 1] + cost;
      int best = deletion < insertion ? deletion : insertion;
      if (substitution < best) best = substitution;
      current[j] = best;
    }
    previous = current;
  }
  return previous[b.length];
}

/// Whether a title carries a dubbed-word marker.
bool isDubbedTitle(String title) => parseTitle(title).dub;

/// Effective type from source data plus title markers. Source data wins when
/// it is a concrete type, except that an explicit movie/OVA/special word in
/// the title overrides a generic "TV" label.
AnimeType detectAnimeType({AnimeType? sourceType, required String title}) {
  final AnimeType? hint = parseTitle(title).typeHint;
  final AnimeType raw = sourceType ?? AnimeType.unknown;
  if (hint != null) {
    if (raw == AnimeType.unknown || raw == AnimeType.tv) return hint;
  }
  if (raw != AnimeType.unknown) return raw;
  return AnimeType.unknown;
}

/// Whether the source's raw type or the title marks an upcoming work.
bool isUpcoming({AnimeStatus? status, required String title}) =>
    status == AnimeStatus.upcoming || parseTitle(title).upcoming;

/// Normalized genre/tag words used for overlap scoring.
Set<String> normalizedTags(Iterable<String> values) => <String>{
  for (final String value in values)
    if (normalizeArabicText(value)
        .replaceAll(_diacritics, '')
        .replaceAll(RegExp(r'[^a-z0-9\u0621-\u064A]'), '')
        .trim()
        .isNotEmpty)
      normalizeArabicText(value)
          .replaceAll(_diacritics, '')
          .replaceAll(RegExp(r'[^a-z0-9\u0621-\u064A]'), ''),
};
