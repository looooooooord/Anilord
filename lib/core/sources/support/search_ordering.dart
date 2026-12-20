/// Deterministic search result ordering.
///
/// Groups stay logical: exact and closest title matches first; seasons of one
/// work stay together in season order; then movies, OVA/ONA, special episodes,
/// dubbed versions, upcoming titles and finally other related works.
library;

import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/support/search_match.dart';
import 'package:anilord/core/sources/support/title_normalization.dart';

class _Entry {
  _Entry(this.anime, this.index);

  final AnimeSummary anime;
  final int index;
}

int _matchTier(String query, AnimeSummary anime) {
  final String needle = foldTitle(query);
  if (needle.isEmpty) return 0;
  final List<String> candidates = <String>[
    foldTitle(anime.title),
    if (anime.alternativeTitle != null) foldTitle(anime.alternativeTitle!),
    parseTitle(anime.title).baseKey,
    if (anime.alternativeTitle != null)
      parseTitle(anime.alternativeTitle!).baseKey,
  ]..removeWhere((String value) => value.isEmpty);
  if (candidates.isEmpty) return 5;
  if (candidates.any((String value) => value == needle)) return 0;
  if (candidates.any(
    (String value) =>
        parseTitle(value).baseKey == needle ||
        parseTitle(needle).baseKey == parseTitle(value).baseKey,
  )) {
    return 1;
  }
  if (candidates.any((String value) => value.startsWith(needle))) return 2;
  if (candidates.any((String value) => value.contains(needle))) return 3;
  if (matchesSearch(
    <String>[
      anime.title,
      if (anime.alternativeTitle != null) anime.alternativeTitle!,
    ].join(' '),
    query,
  )) {
    return 4;
  }
  return 5;
}

String _groupKey(AnimeSummary anime) {
  final TitleInfo info = parseTitle(anime.title);
  if (info.baseKey.isNotEmpty) return info.baseKey;
  return foldTitle(anime.title);
}

/// Category inside one franchise group:
/// 0 seasons, 1 movie, 2 OVA/ONA, 3 special, 4 dubbed, 5 upcoming.
int searchCategoryRank(AnimeSummary anime) {
  final TitleInfo info = parseTitle(anime.title);
  if (isUpcoming(status: anime.status, title: anime.title)) return 5;
  if (anime.dubbed || info.dub) return 4;
  switch (detectAnimeType(sourceType: anime.type, title: anime.title)) {
    case AnimeType.movie:
      return 1;
    case AnimeType.ova:
      return 2;
    case AnimeType.ona:
      return 2;
    case AnimeType.special:
      return 3;
    case AnimeType.tv:
      return 0;
    case AnimeType.unknown:
      return 0;
  }
}

int searchSeasonNumber(AnimeSummary anime) =>
    parseTitle(anime.title).seasonNumber ?? 1;

bool _isSeason(AnimeSummary anime) => searchCategoryRank(anime) == 0;

int _compareInsideGroup(_Entry a, _Entry b) {
  final int category = searchCategoryRank(a.anime).compareTo(
    searchCategoryRank(b.anime),
  );
  if (category != 0) return category;
  if (_isSeason(a.anime) && _isSeason(b.anime)) {
    final int season = searchSeasonNumber(a.anime).compareTo(
      searchSeasonNumber(b.anime),
    );
    if (season != 0) return season;
  }
  final int year = (a.anime.year ?? 9999).compareTo(b.anime.year ?? 9999);
  if (year != 0) return year;
  final int rating = (b.anime.rating ?? 0).compareTo(a.anime.rating ?? 0);
  if (rating != 0) return rating;
  return a.index.compareTo(b.index);
}

/// Orders and deduplicates [items] for [query].
List<AnimeSummary> orderSearchResults(
  String query,
  Iterable<AnimeSummary> items,
) {
  final Set<String> seen = <String>{};
  final List<_Entry> entries = <_Entry>[];
  int index = 0;
  for (final AnimeSummary item in items) {
    if (!seen.add(item.ref.opaque)) continue;
    entries.add(_Entry(item, index++));
  }
  if (entries.isEmpty) return const <AnimeSummary>[];

  final Map<String, List<_Entry>> groups = <String, List<_Entry>>{};
  final Map<String, int> bestTier = <String, int>{};
  final Map<String, int> firstIndex = <String, int>{};
  for (final _Entry entry in entries) {
    final String key = _groupKey(entry.anime);
    groups.putIfAbsent(key, () => <_Entry>[]).add(entry);
    final int tier = _matchTier(query, entry.anime);
    final int? current = bestTier[key];
    if (current == null || tier < current) bestTier[key] = tier;
    final int? first = firstIndex[key];
    if (first == null || entry.index < first) firstIndex[key] = entry.index;
  }

  final List<String> keys = groups.keys.toList();
  keys.sort((String a, String b) {
    final int tier = bestTier[a]!.compareTo(bestTier[b]!);
    if (tier != 0) return tier;
    final int first = firstIndex[a]!.compareTo(firstIndex[b]!);
    if (first != 0) return first;
    return a.compareTo(b);
  });

  final List<AnimeSummary> ordered = <AnimeSummary>[];
  for (final String key in keys) {
    final List<_Entry> group = groups[key]!..sort(_compareInsideGroup);
    for (final _Entry entry in group) {
      ordered.add(entry.anime);
    }
  }
  return ordered;
}

/// Merges an older visible list with a new batch, keeping the final order
/// deterministic. [orderSearchResults] carries the complete merged list.
List<AnimeSummary> mergeSearchResults(
  String query,
  Iterable<AnimeSummary> existing,
  Iterable<AnimeSummary> incoming,
) => orderSearchResults(query, <AnimeSummary>[...existing, ...incoming]);
