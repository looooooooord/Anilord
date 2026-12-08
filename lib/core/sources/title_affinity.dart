/// How two titles read as one name.
///
/// The season and part markers are dropped before comparing, so «الجزء الثاني»
/// and «Season 2» of one work meet; everything else is compared word by word.
abstract final class TitleAffinity {
  static const Set<String> seasonMarkers = <String>{
    'season',
    'seasons',
    'part',
    'parts',
    'cour',
    'final',
    'الموسم',
    'موسم',
    'الجزء',
    'جزء',
    'الاول',
    'الاولي',
    'الثاني',
    'الثانيه',
    'الثالث',
    'الثالثه',
    'الرابع',
    'الرابعه',
    'الخامس',
    'الخامسه',
    'السادس',
    'السابع',
    'السابعه',
    'الثامن',
    'التاسع',
    'العاشر',
    'الاخير',
    'الاخيره',
    'النهائي',
    'النهائيه',
  };

  /// The words that name the shape of a work rather than its name, dropped
  /// when two titles are matched as one franchise.
  static const Set<String> formMarkers = <String>{
    'فيلم',
    'الفيلم',
    'movie',
    'film',
    'ova',
    'oad',
    'special',
    'specials',
    'خاصه',
    'خاص',
  };

  /// Names that mark a dubbed or otherwise alternate version of a work.
  static const Set<String> versionMarkers = <String>{
    'مدبلج',
    'مدبلجه',
    'مدبلجة',
    'دبلجه',
    'دبلجة',
    'dubbed',
    'dub',
  };

  /// Orders results so one franchise reads in order: seasons 1, 2, 3…, then
  /// its movies/OVAs/specials, then a dubbed or alternate version of the same
  /// name. Titles of different works keep the order they were found in.
  static List<T> orderFranchise<T>(
    Iterable<T> items,
    String Function(T item) titleOf,
  ) {
    final Map<String, List<T>> groups = <String, List<T>>{};
    final List<String> order = <String>[];
    for (final T item in items) {
      final String key = franchiseStem(titleOf(item));
      final List<T>? group = groups[key];
      if (group == null) {
        groups[key] = <T>[item];
        order.add(key);
      } else {
        group.add(item);
      }
    }
    final List<T> result = <T>[];
    for (final String key in order) {
      final List<T> group = groups[key]!;
      if (group.length == 1) {
        result.add(group.first);
        continue;
      }
      final List<({int position, int sort, int season, T item})> rows =
          <({int position, int sort, int season, T item})>[
        for (var i = 0; i < group.length; i++)
          (
            position: i,
            sort: _formRank(titleOf(group[i])),
            season: season(titleOf(group[i])),
            item: group[i],
          ),
      ]..sort((
          ({int position, int sort, int season, T item}) a,
          ({int position, int sort, int season, T item}) b,
        ) {
          final int byClass = a.sort.compareTo(b.sort);
          if (byClass != 0) return byClass;
          final int bySeason = a.season.compareTo(b.season);
          if (bySeason != 0) return bySeason;
          return a.position.compareTo(b.position);
        });
      result.addAll(rows.map((row) => row.item));
    }
    return result;
  }

  /// 0 for a season, 1 for a movie/OVA/special, 2 for a dubbed version.
  static int _formRank(String title) {
    final Set<String> words = normalizeWords(title).toSet();
    if (words.any(versionMarkers.contains)) return 2;
    if (words.any(formMarkers.contains)) return 1;
    return 0;
  }

  /// The ordinals that name a season without a digit.
  static const Map<String, int> ordinals = <String, int>{
    'الاول': 1,
    'الاولي': 1,
    'الثاني': 2,
    'الثانيه': 2,
    'الثالث': 3,
    'الثالثه': 3,
    'الرابع': 4,
    'الرابعه': 4,
    'الخامس': 5,
    'الخامسه': 5,
    'السادس': 6,
    'السابع': 7,
    'السابعه': 7,
    'الثامن': 8,
    'التاسع': 9,
    'العاشر': 10,
  };

  static final RegExp _split = RegExp(
    r'[^a-z0-9\u0621-\u064A\u0660-\u0669]+',
  );

  static final RegExp _digits = RegExp(r'^[0-9]+$');

  static List<String> normalizeWords(String raw) {
    final List<String> words = <String>[];
    for (final String part in raw.toLowerCase().split(_split)) {
      final String word = _normalize(part);
      if (word.isNotEmpty) words.add(word);
    }
    return words;
  }

  /// The words of [title] without its season or part markers.
  static Set<String> words(String title) => <String>{
    for (final String word in normalizeWords(title))
      if (!seasonMarkers.contains(word) && !_digits.hasMatch(word)) word,
  };

  /// The title without its markers and in a fixed order, so two seasons of one
  /// work produce the same stem.
  static String stem(String title) {
    final List<String> parts = words(title).toList()..sort();
    return parts.join(' ');
  }

  /// The stem used to tie a franchise together: the name without its season
  /// or form markers, so «فيلم ون بيس» sits beside «ون بيس».
  static String franchiseStem(String title) {
    final List<String> parts = <String>[
      for (final String word in words(title))
        // A dub is the same work, read last: it belongs to the franchise but
        // must never push its seasons aside.
        if (!formMarkers.contains(word) && !versionMarkers.contains(word)) word,
    ]..sort();
    return parts.join(' ');
  }

  /// How much [a] and [b] read as one name, from 0 to 1.
  static double similarity(String a, String b) {
    if (_normalize(a) == _normalize(b)) return 1;
    final Set<String> left = words(a);
    final Set<String> right = words(b);
    if (left.isEmpty || right.isEmpty) return 0;
    final int shared = left.intersection(right).length;
    if (shared == 0) return 0;
    return shared / (left.length + right.length - shared);
  }

  /// The season number a title names, 1 when it names none.
  static int season(String title) {
    for (final String word in normalizeWords(title)) {
      if (_digits.hasMatch(word)) {
        final int? number = int.tryParse(word);
        if (number != null && number > 0 && number < 100) return number;
      }
      final int? ordinal = ordinals[word];
      if (ordinal != null) return ordinal;
    }
    return 1;
  }

  /// A quiet copy of [raw] with the Arabic letter variants folded, used only
  /// for comparing names.
  static String _normalize(String raw) {
    final StringBuffer out = StringBuffer();
    for (final int code in raw.toLowerCase().runes) {
      if (code >= 0x064B && code <= 0x0652) continue;
      switch (code) {
        case 0x0623:
        case 0x0625:
        case 0x0622:
          out.writeCharCode(0x0627);
        case 0x0649:
          out.writeCharCode(0x064A);
        case 0x0629:
          out.writeCharCode(0x0647);
        default:
          final bool isWord =
              (code >= 0x30 && code <= 0x39) ||
              (code >= 0x61 && code <= 0x7A) ||
              (code >= 0x0660 && code <= 0x0669) ||
              (code >= 0x0621 && code <= 0x064A);
          if (isWord) out.writeCharCode(code);
      }
    }
    return out.toString();
  }
}
