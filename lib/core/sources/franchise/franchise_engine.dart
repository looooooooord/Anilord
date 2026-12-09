import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';

/// One title, read as a work of a franchise rather than a bare string.
///
/// The parse drops the season, part, form and dub markers from the name and
/// keeps them as facts, so «هجوم العمالقة الموسم الثاني» and
/// «Attack on Titan Season 2» both become: base «…», season 2, series.
class ParsedTitle {
  const ParsedTitle({
    required this.base,
    required this.key,
    required this.tokens,
    this.season = 1,
    this.part = 1,
    this.type = AnimeType.unknown,
    this.dubbed = false,
    this.year,
  });

  /// The name without its markers, in the words the source published.
  final String base;

  /// The normalized, alias-folded name: two seasons of one work share it.
  final String key;

  /// Normalized words of the whole title.
  final List<String> tokens;

  /// 1 when the title names no season.
  final int season;

  /// 1 when the title names no part or cour.
  final int part;

  final AnimeType type;

  /// A dubbed (or otherwise alternate language) version of the work.
  final bool dubbed;

  final int? year;

  /// The order of the classes inside one franchise.
  int get classRank => switch (type) {
    AnimeType.movie => 1,
    AnimeType.ova || AnimeType.special => 2,
    _ => 0,
  };

  /// The full order inside a franchise: seasons, then films, then specials,
  /// then alternate versions; each by season, part and year.
  int get orderRank => (dubbed ? 3 : classRank) * 100000 + season * 100 + part;

  bool get isSeasonLike =>
      !dubbed && (type == AnimeType.tv || type == AnimeType.unknown);

  /// The same work, only another version: used to keep one copy per line-up.
  bool sameWorkAs(ParsedTitle other) => key == other.key && season == other.season;
}

/// Normalizes a name for matching. It is never used for display.
abstract final class TitleKey {
  static final RegExp _wordSplit = RegExp(r'[^a-z0-9\u0621-\u064A]+');

  /// The words of [raw], folded and lowercased, with the Arabic digits made
  /// plain and every punctuation mark gone.
  static List<String> words(String raw) {
    final StringBuffer out = StringBuffer();
    for (final int code in raw.trim().toLowerCase().runes) {
      // Harakat and tatweel carry no matching value.
      if (code >= 0x064B && code <= 0x0652) continue;
      if (code == 0x0640) continue;
      switch (code) {
        case 0x0623: // أ
        case 0x0625: // إ
        case 0x0622: // آ
          out.writeCharCode(0x0627);
        case 0x0649: // ى
          out.writeCharCode(0x064A);
        case 0x0629: // ة
          out.writeCharCode(0x0647);
        case 0x0624: // ؤ
          out.writeCharCode(0x0648);
        case 0x0626: // ئ
          out.writeCharCode(0x064A);
        default:
          if (code >= 0x0660 && code <= 0x0669) {
            out.writeCharCode(0x30 + (code - 0x0660));
          } else if (code >= 0x06F0 && code <= 0x06F9) {
            out.writeCharCode(0x30 + (code - 0x06F0));
          } else {
            out.writeCharCode(code);
          }
      }
    }
    return <String>[
      for (final String part in out.toString().split(_wordSplit))
        if (part.isNotEmpty) part,
    ];
  }

  /// The words joined in a fixed order, so word order never splits a name.
  static String of(Iterable<String> words) =>
      (words.toList()..sort()).join(' ');

  /// The key of a name as written.
  static String key(String raw) => of(words(raw));
}

/// The known names of the same franchise: romaji, English and Arabic.
class AliasBook {
  AliasBook([Map<String, List<String>>? seed]) {
    for (final MapEntry<String, List<String>> row in (seed ?? _seed).entries) {
      for (final String name in row.value) {
        _canonical[TitleKey.key(name)] = row.key;
        (_display[row.key] ??= <String>[]).add(name);
      }
    }
  }

  final Map<String, String> _canonical = <String, String>{};

  /// The names as published, for expanding a query the source understands.
  final Map<String, List<String>> _display = <String, List<String>>{};

  /// The canonical name this key belongs to, or the key itself.
  String resolve(String key) => _canonical[key] ?? key;

  /// Records that two names are the same franchise, and keeps it for the
  /// session. Learned links only ever join names, never split them.
  void learn(String a, String b) {
    final String left = TitleKey.key(a);
    final String right = TitleKey.key(b);
    if (left.isEmpty || right.isEmpty || left == right) return;
    final String canonical = _canonical[left] ?? _canonical[right] ?? left;
    _canonical[left] = canonical;
    _canonical[right] = canonical;
    final List<String> names = _display[canonical] ??= <String>[];
    if (!names.contains(a)) names.add(a);
    if (!names.contains(b)) names.add(b);
  }

  /// The names already known for [key], for expanding a query.
  List<String> namesOf(String key) => <String>[
    for (final MapEntry<String, String> row in _canonical.entries)
      if (row.value == key) row.key,
  ];

  /// The names as they are written, for a query the source can match.
  List<String> displayNamesOf(String key) {
    final String canonical = resolve(TitleKey.key(key));
    return List<String>.unmodifiable(_display[canonical] ?? const <String>[]);
  }

  Map<String, String> toJson() => Map<String, String>.of(_canonical);

  void load(Map<String, String> saved) {
    for (final MapEntry<String, String> row in saved.entries) {
      if (row.key.isEmpty || row.value.isEmpty) continue;
      _canonical.putIfAbsent(row.key, () => row.value);
    }
  }

  static const Map<String, List<String>> _seed = <String, List<String>>{
    'attack on titan': <String>[
      'Attack on Titan',
      'Shingeki no Kyojin',
      'هجوم العمالقة',
      'الهجوم على العمالقة',
      'هجوم على العمالقة',
    ],
    'detective conan': <String>[
      'Detective Conan',
      'Meitantei Conan',
      'Case Closed',
      'المحقق كونان',
      'كونان',
    ],
    'one piece': <String>['One Piece', 'ون بيس', 'ون بيس'],
    'naruto': <String>['Naruto', 'ناروتو'],
    'demon slayer': <String>[
      'Demon Slayer',
      'Kimetsu no Yaiba',
      'قاتل الشياطين',
      'مبيد الشياطين',
    ],
    'jujutsu kaisen': <String>['Jujutsu Kaisen', 'جوجوتسو كايسن', 'جوجيتسو كايسن'],
    'my hero academia': <String>[
      'My Hero Academia',
      'Boku no Hero Academia',
      'أكاديمية بطلي',
      'اكاديمية بطلي',
    ],
    'death note': <String>['Death Note', 'مذكرة الموت'],
    'fullmetal alchemist': <String>[
      'Fullmetal Alchemist',
      'Fullmetal Alchemist Brotherhood',
      'الخيميائي المعدني الكامل',
    ],
    'dragon ball': <String>['Dragon Ball', 'دراغون بول', 'دراجون بول'],
    'tokyo ghoul': <String>['Tokyo Ghoul', 'طوكيو غول'],
    'sword art online': <String>['Sword Art Online', 'فن السيف أونلاين', 'فن السيف اونلاين'],
    'hunter x hunter': <String>['Hunter x Hunter', 'هنتر اكس هنتر', 'هنتر'],
    'bleach': <String>['Bleach', 'بليتش'],
    'black clover': <String>['Black Clover', 'البرسيم الأسود', 'البرسيم الاسود'],
    'spy x family': <String>['Spy x Family', 'سباي فاميلي', 'سباي اكس فاميلي'],
    'chainsaw man': <String>['Chainsaw Man', 'رجل المنشار'],
    'one punch man': <String>['One Punch Man', 'ون بنش مان', 'ون بانش مان'],
    'haikyuu': <String>['Haikyuu', 'Haikyuu!!', 'هايكيو'],
    'slam dunk': <String>['Slam Dunk', 'سلام دانك'],
    'pokemon': <String>['Pokemon', 'Pokémon', 'بوكيمون'],
    'doraemon': <String>['Doraemon', 'دورايمون', 'دوريimon'],
  };
}

/// A franchise, split into the groups the interface labels.
class FranchiseGroup {
  FranchiseGroup({
    required this.key,
    required this.title,
    required this.tier,
    required this.score,
    required this.position,
  });

  final String key;

  /// The name of the whole group, from its first main work.
  String title;
  final int tier;
  final double score;

  /// The order the group was first found in; it keeps the list stable.
  final int position;

  final List<AnimeSummary> seasons = <AnimeSummary>[];
  final List<AnimeSummary> movies = <AnimeSummary>[];
  final List<AnimeSummary> specials = <AnimeSummary>[];
  final List<AnimeSummary> dubbed = <AnimeSummary>[];

  bool get isEmpty =>
      seasons.isEmpty && movies.isEmpty && specials.isEmpty && dubbed.isEmpty;

  List<AnimeSummary> get all => <AnimeSummary>[
    ...seasons,
    ...movies,
    ...specials,
    ...dubbed,
  ];

  void add(AnimeSummary item, ParsedTitle parsed) {
    final List<AnimeSummary> target = parsed.dubbed
        ? dubbed
        : switch (parsed.classRank) {
            1 => movies,
            2 => specials,
            _ => seasons,
          };
    target.add(item);
    if (seasons.isNotEmpty) title = seasons.first.title;
  }
}

/// The plan of one search answer: which franchise comes first, and how each
/// franchise reads inside.
class SearchRanking {
  const SearchRanking(this.groups);

  final List<FranchiseGroup> groups;

  List<AnimeSummary> get flat => <AnimeSummary>[
    for (final FranchiseGroup group in groups) ...group.all,
  ];

  bool get isEmpty => groups.every((FranchiseGroup group) => group.isEmpty);
}

/// The one place where titles are read, grouped and ordered.
///
/// Search and «قد يعجبك» both use it, so a season reads the same in both. It
/// is pure Dart: no widgets, no storage, no network.
class FranchiseEngine {
  FranchiseEngine({AliasBook? aliases}) : aliases = aliases ?? AliasBook();

  final AliasBook aliases;

  static const int _finalSeason = 99;

  static const Set<String> _dubWords = <String>{
    'مدبلج',
    'مدبلجه',
    'مدبلجة',
    'دبلجة',
    'دبلجه',
    'dubbed',
    'dub',
  };

  static const Set<String> _seasonWords = <String>{
    'season',
    'seasons',
    'موسم',
    'الموسم',
    'part',
    'parts',
    'partie',
    'cour',
    'كور',
    'جزء',
    'الجزء',
  };

  static const Set<String> _partWords = <String>{
    'part',
    'parts',
    'partie',
    'cour',
    'كور',
    'جزء',
    'الجزء',
  };

  static const Set<String> _finalWords = <String>{
    'final',
    'الاخير',
    'الاخيره',
    'النهائي',
    'النهائيه',
  };

  static const Map<String, int> _ordinals = <String, int>{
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
    'الاول': 1,
    'الاولي': 1,
    'الاولى': 1,
    'الثاني': 2,
    'الثانيه': 2,
    'الثانية': 2,
    'الثالث': 3,
    'الثالثه': 3,
    'الثالثة': 3,
    'الرابع': 4,
    'الرابعه': 4,
    'الرابعة': 4,
    'الخامس': 5,
    'الخامسه': 5,
    'الخامسة': 5,
    'السادس': 6,
    'السابع': 7,
    'السابعه': 7,
    'السابعة': 7,
    'الثامن': 8,
    'التاسع': 9,
    'العاشر': 10,
  };

  static const Map<String, int> _roman = <String, int>{
    'ii': 2,
    'iii': 3,
    'iv': 4,
    'v': 5,
    'vi': 6,
    'vii': 7,
    'viii': 8,
    'ix': 9,
    'x': 10,
  };

  /// Words that join a name without naming anything.
  static const Set<String> _stopWords = <String>{
    'the',
    'a',
    'an',
    'and',
    'of',
  };

  static const Set<String> _formWords = <String>{
    'فيلم',
    'الفيلم',
    'movie',
    'film',
    'أوفا',
    'اوفا',
    'ova',
    'oad',
    'أونا',
    'اونا',
    'ona',
    'special',
    'specials',
    'خاصة',
    'خاصه',
    'خاص',
  };

  static final RegExp _sNumber = RegExp(r'^s([0-9]{1,2})$');
  static final RegExp _number = RegExp(r'^[0-9]{1,3}$');
  static final RegExp _ordinalSuffix = RegExp(r'^([0-9]{1,2})(st|nd|rd|th)$');

  /// Reads [item] into its facts. The source's own type and year win over a
  /// guess from the title; the title only fills the gaps.
  ParsedTitle parse(AnimeSummary item) => parseTitle(
    item.title,
    type: item.type,
    year: item.year,
    alternativeTitle: item.alternativeTitle,
  );

  ParsedTitle parseTitle(
    String title, {
    AnimeType type = AnimeType.unknown,
    int? year,
    String? alternativeTitle,
  }) {
    final List<String> rawWords = title.split(RegExp(r'\s+'));
    final List<String> baseWords = <String>[];
    final List<String> tokens = TitleKey.words(title);
    var season = 1;
    var part = 1;
    var dubbed = false;
    var parsedType = AnimeType.unknown;
    int? parsedYear;

    for (var index = 0; index < tokens.length; index++) {
      final String word = tokens[index];
      final String? next = index + 1 < tokens.length ? tokens[index + 1] : null;

      if (_dubWords.contains(word)) {
        dubbed = true;
        continue;
      }
      if (_stopWords.contains(word) && tokens.length > 1) continue;
      if (_formWords.contains(word)) {
        parsedType = _typeOfWord(word) ?? parsedType;
        continue;
      }
      if (_seasonWords.contains(word)) {
        final bool isPart = _partWords.contains(word);
        if (next != null && _number.hasMatch(next)) {
          final int? value = int.tryParse(next);
          if (value != null && value > 0 && value < 100) {
            if (isPart) {
              part = value;
            } else {
              season = value;
            }
          }
          index++;
          continue;
        }
        if (next != null && _ordinals.containsKey(next)) {
          season = _ordinals[next]!;
          index++;
          continue;
        }
        if (next != null && _finalWords.contains(next)) {
          season = _finalSeason;
          index++;
          continue;
        }
        continue;
      }
      if (_finalWords.contains(word)) {
        season = _finalSeason;
        continue;
      }
      final int? ordinal = _ordinals[word];
      if (ordinal != null &&
          (next == null || next == 'season' || next == 'موسم')) {
        season = ordinal;
        continue;
      }
      final String? spelled = _sNumber.firstMatch(word)?.group(1);
      if (spelled != null) {
        season = int.tryParse(spelled) ?? season;
        continue;
      }
      final RegExpMatch? suffixed = _ordinalSuffix.firstMatch(word);
      if (suffixed != null && next == 'season') {
        season = int.tryParse(suffixed.group(1)!) ?? season;
        index++;
        continue;
      }
      if (_number.hasMatch(word)) {
        final int value = int.tryParse(word) ?? 0;
        // A four-digit year is a year; any other number here belongs to the
        // name («Mob Psycho 100», «Kaiju No. 8») unless a marker asked for it.
        final bool asYear =
            value >= 1950 && value <= 2035 && (next == null || next == 'movie');
        if (asYear && parsedYear == null) {
          parsedYear = value;
          continue;
        }
        baseWords.add(word);
        continue;
      }
      // Roman numerals name a later season when they close the title and do
      // not belong to a named number («Kaiju No. 8» uses digits, not this).
      if (_roman.containsKey(word) && index == tokens.length - 1) {
        final String previous = index == 0 ? '' : tokens[index - 1];
        if (previous != 'no' &&
            previous != 'vol' &&
            previous != 'volume' &&
            baseWords.isNotEmpty) {
          season = _roman[word]!;
          continue;
        }
      }
      baseWords.add(word);
    }

    // Keep the source's own words for the base name when the normalized ones
    // line up; otherwise fall back to the normalized words.
    final String base = _displayBase(rawWords, baseWords);
    final String rawKey = TitleKey.of(baseWords);
    final String? aliasKey = alternativeTitle == null
        ? null
        : TitleKey.key(alternativeTitle);
    final String key = rawKey.isEmpty && aliasKey != null
        ? aliases.resolve(aliasKey)
        : rawKey;

    return ParsedTitle(
      base: base.isEmpty ? title : base,
      key: key,
      tokens: tokens,
      season: season,
      part: part,
      type: type == AnimeType.unknown ? parsedType : type,
      dubbed: dubbed,
      year: year ?? parsedYear,
    );
  }

  static AnimeType? _typeOfWord(String word) => switch (word) {
    'فيلم' || 'الفيلم' || 'movie' || 'film' => AnimeType.movie,
    'أوفا' || 'اوفا' || 'ova' || 'oad' => AnimeType.ova,
    'أونا' || 'اونا' || 'ona' => AnimeType.ona,
    'special' || 'specials' || 'خاصة' || 'خاصه' || 'خاص' => AnimeType.special,
    _ => null,
  };

  static String _displayBase(List<String> rawWords, List<String> baseWords) {
    if (baseWords.isEmpty) return '';
    final Set<String> wanted = baseWords.toSet();
    final List<String> kept = <String>[
      for (final String word in rawWords)
        if (wanted.contains(TitleKey.words(word).join())) word,
    ];
    return kept.isEmpty ? baseWords.join(' ') : kept.join(' ');
  }

  /// The franchise key of a title, with the known alias table applied.
  String franchiseKey(String title) {
    final ParsedTitle parsed = parseTitle(title);
    if (parsed.key.isEmpty) return '';
    return aliases.resolve(parsed.key);
  }

  /// Groups [items] by franchise and reads each franchise in order.
  ///
  /// Groups keep the order they were found in, so a list never jumps around
  /// when a later page arrives.
  List<FranchiseGroup> group(Iterable<AnimeSummary> items) {
    final Map<String, FranchiseGroup> byKey = <String, FranchiseGroup>{};
    final Map<String, ParsedTitle> parsedByRef = <String, ParsedTitle>{};
    final Set<String> seen = <String>{};
    var position = 0;
    for (final AnimeSummary item in items) {
      if (!seen.add(item.ref.opaque)) continue;
      final ParsedTitle parsed = parse(item);
      final String key = parsed.key.isEmpty
          ? 'ref:${item.ref.opaque}'
          : aliases.resolve(parsed.key);
      final FranchiseGroup? existing = byKey[key];
      if (existing == null) {
        final FranchiseGroup group = FranchiseGroup(
          key: key,
          title: parsed.base,
          tier: 0,
          score: 0,
          position: position++,
        );
        group.add(item, parsed);
        byKey[key] = group;
        parsedByRef[item.ref.opaque] = parsed;
        continue;
      }
      existing.add(item, parsed);
      parsedByRef[item.ref.opaque] = parsed;
    }
    for (final FranchiseGroup group in byKey.values) {
      _sortInside(group, parsedByRef);
    }
    return byKey.values.toList();
  }

  /// The franchise order without the query: used by «قد يعجبك».
  List<AnimeSummary> order(Iterable<AnimeSummary> items) => <AnimeSummary>[
    for (final FranchiseGroup group in group(items)) ...group.all,
  ];

  /// Ranks [items] for [query] in two levels: the franchise that matches the
  /// query first, then each franchise in its own order.
  SearchRanking rank(Iterable<AnimeSummary> items, String query) {
    final ParsedTitle asked = parseTitle(query);
    final List<String> askedWords = <String>[
      for (final String word in TitleKey.words(query))
        if (!_seasonWords.contains(word) && !_dubWords.contains(word)) word,
    ];
    final Set<String> aliasNames = <String>{
      if (asked.key.isNotEmpty) ...aliases.namesOf(aliases.resolve(asked.key)),
    };

    final List<FranchiseGroup> groups = group(items);
    for (var index = 0; index < groups.length; index++) {
      final FranchiseGroup group = groups[index];
      final ParsedTitle first = parse(group.all.first);
      final _Match match = _matchOf(first, asked, askedWords, aliasNames);
      groups[index] = FranchiseGroup(
        key: group.key,
        title: group.title,
        tier: match.tier,
        score: match.score,
        position: group.position,
      )
        ..seasons.addAll(group.seasons)
        ..movies.addAll(group.movies)
        ..specials.addAll(group.specials)
        ..dubbed.addAll(group.dubbed);
    }
    groups.sort((FranchiseGroup a, FranchiseGroup b) {
      final int byTier = a.tier.compareTo(b.tier);
      if (byTier != 0) return byTier;
      final int byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.position.compareTo(b.position);
    });
    return SearchRanking(groups);
  }

  _Match _matchOf(
    ParsedTitle parsed,
    ParsedTitle asked,
    List<String> askedWords,
    Set<String> aliasNames,
  ) {
    if (asked.key.isEmpty) return const _Match(0, 1);

    final String key = aliases.resolve(parsed.key);
    final String askedKey = aliases.resolve(asked.key);
    if (key == askedKey) return const _Match(0, 100);
    if (aliasNames.contains(parsed.key) || aliasNames.contains(key)) {
      return const _Match(0, 90);
    }

    final List<String> words = TitleKey.words(parsed.base);
    var weak = 0.0;
    if (askedWords.isNotEmpty && words.isNotEmpty) {
      final int shared = words
          .toSet()
          .intersection(askedWords.toSet())
          .length;
      final bool partial = askedWords.every(
        (String word) => words.any((String other) => other.startsWith(word)),
      );
      if (partial) return _Match(1, 60 + shared * 5);
      if (shared > 0) {
        // One shared word of a long name is a coincidence, not a match; a
        // typo can still make the name the right one, so the fuzzy test below
        // keeps its chance.
        final double ratio = shared / (words.length + askedWords.length - shared);
        if (ratio >= 0.5) return _Match(1, 40 + ratio * 20);
        weak = ratio;
      }
    }

    // A typo or a half-typed word.
    final int distance = _distance(key, askedKey, limit: 2);
    if (distance <= 2) return _Match(2, 30 - distance * 5);
    final double title = _similarity(parsed.base, asked.base);
    if (title >= 0.6) return _Match(2, title * 20);
    return _Match(3, weak * 10);
  }

  void _sortInside(
    FranchiseGroup group,
    Map<String, ParsedTitle> parsedByRef,
  ) {
    int compare(AnimeSummary a, AnimeSummary b) {
      final ParsedTitle left = parsedByRef[a.ref.opaque] ?? parse(a);
      final ParsedTitle right = parsedByRef[b.ref.opaque] ?? parse(b);
      final int byClass = left.classRank.compareTo(right.classRank);
      if (byClass != 0) return byClass;
      final int bySeason = left.season.compareTo(right.season);
      if (bySeason != 0) return bySeason;
      final int byPart = left.part.compareTo(right.part);
      if (byPart != 0) return byPart;
      final int byYear = (left.year ?? 9999).compareTo(right.year ?? 9999);
      if (byYear != 0) return byYear;
      return a.title.compareTo(b.title);
    }

    group.seasons.sort(compare);
    group.movies.sort(compare);
    group.specials.sort(compare);
    group.dubbed.sort(compare);
    if (group.seasons.isNotEmpty) group.title = group.seasons.first.title;
  }

  static double _similarity(String a, String b) {
    final String left = TitleKey.key(a);
    final String right = TitleKey.key(b);
    if (left.isEmpty || right.isEmpty) return 0;
    final int distance = _distance(left, right, limit: 6);
    final int longest = left.length > right.length ? left.length : right.length;
    if (longest == 0) return 0;
    final double score = 1 - distance / longest;
    return score < 0 ? 0 : score;
  }

  /// Levenshtein distance, stopped at [limit].
  static int _distance(String a, String b, {required int limit}) {
    if (a == b) return 0;
    if ((a.length - b.length).abs() > limit) return limit + 1;
    final List<int> previous = List<int>.generate(b.length + 1, (int i) => i);
    final List<int> current = List<int>.filled(b.length + 1, 0);
    for (var i = 0; i < a.length; i++) {
      current[0] = i + 1;
      var rowMin = current[0];
      for (var j = 0; j < b.length; j++) {
        final int cost = a.codeUnitAt(i) == b.codeUnitAt(j) ? 0 : 1;
        final int value = <int>[
          current[j] + 1,
          previous[j + 1] + 1,
          previous[j] + cost,
        ].reduce((int x, int y) => x < y ? x : y);
        current[j + 1] = value;
        if (value < rowMin) rowMin = value;
      }
      if (rowMin > limit) return limit + 1;
      previous.setAll(0, current);
    }
    return previous[b.length];
  }
}

class _Match {
  const _Match(this.tier, this.score);

  final int tier;
  final double score;
}
