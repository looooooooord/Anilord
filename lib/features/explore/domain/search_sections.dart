import 'package:flutter/foundation.dart';

import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';

/// The four shelves a search answer is grouped into.
enum SearchSection { series, movies, specials, dubbed }

/// The catalogue that publishes dubbed work.
const String kDubbedSourceId = 'cartoon-sp';

/// The shelf a result belongs to.
///
/// A dubbed title stays in «المدبلج» whatever its type, so a dubbed film is
/// never shown twice. Everything else follows its own type only: an unknown
/// type is a series, never a guess from an episode count.
SearchSection searchSectionOf(AnimeSummary item) {
  if (item.ref.sourceId == kDubbedSourceId) return SearchSection.dubbed;
  return switch (item.type) {
    AnimeType.movie => SearchSection.movies,
    AnimeType.ova || AnimeType.special => SearchSection.specials,
    AnimeType.tv || AnimeType.ona || AnimeType.unknown => SearchSection.series,
  };
}

/// One shelf of results, in the order it is shown.
@immutable
class SearchSectionResult {
  const SearchSectionResult({required this.section, required this.items});

  final SearchSection section;
  final List<AnimeSummary> items;

  bool get isEmpty => items.isEmpty;
}

/// Groups [ordered] without reordering anything inside a shelf.
///
/// The shelf order is fixed: series, movies, specials/OVA, then dubbed. An
/// empty shelf is absent, and the shelves keep the rank of the first answer,
/// so a late catalogue can never move a card the reader already sees.
List<SearchSectionResult> groupSearchResults(
  Iterable<AnimeSummary> ordered, {
  SearchSection? only,
}) {
  final Map<SearchSection, List<AnimeSummary>> buckets =
      <SearchSection, List<AnimeSummary>>{
        for (final SearchSection section in SearchSection.values)
          section: <AnimeSummary>[],
      };
  for (final AnimeSummary item in ordered) {
    buckets[searchSectionOf(item)]!.add(item);
  }
  return <SearchSectionResult>[
    for (final SearchSection section in SearchSection.values)
      if (only == null || only == section)
        if (buckets[section]!.isNotEmpty)
          SearchSectionResult(
            section: section,
            items: List<AnimeSummary>.unmodifiable(buckets[section]!),
          ),
  ];
}

/// Appends items that are not in [current], keeping the existing order.
///
/// A progressive answer adds cards at the end of its own shelf; nothing that
/// is already on screen changes place.
List<AnimeSummary> appendNewResults(
  Iterable<AnimeSummary> current,
  Iterable<AnimeSummary> incoming,
) {
  final Set<String> seen = <String>{
    for (final AnimeSummary item in current) item.ref.opaque,
  };
  return <AnimeSummary>[
    ...current,
    for (final AnimeSummary item in incoming)
      if (seen.add(item.ref.opaque)) item,
  ];
}
