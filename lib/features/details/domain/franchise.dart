import 'package:flutter/foundation.dart';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/title_affinity.dart';

/// One work of a franchise, with the season it stands for.
@immutable
class FranchiseEntry {
  const FranchiseEntry({required this.anime, required this.season});

  final AnimeSummary anime;

  /// 1 for the first season or a title that names none.
  final int season;

  /// Movies and specials are not seasons: they are ordered after them.
  bool get isSeason =>
      anime.type == AnimeType.tv || anime.type == AnimeType.unknown ||
      anime.type == AnimeType.ona;

  int get order => isSeason ? season : 1000 + (anime.year ?? 0);
}

/// The seasons and side works of [subject]'s franchise, from [related].
///
/// Two titles belong together when they share their stem — the name without
/// its season markers — so «ون بيس» and «ون بيس الموسم الثاني» are one
/// franchise. The list is ordered by season, then by year, and the first
/// entry is always the subject itself when it is a season.
List<FranchiseEntry> franchiseOf(
  AnimeSummary subject,
  Iterable<AnimeSummary> related,
) {
  final String stem = TitleAffinity.franchiseStem(subject.title);
  if (stem.isEmpty) return const <FranchiseEntry>[];
  final Map<String, AnimeSummary> byTitle = <String, AnimeSummary>{};
  void add(AnimeSummary item) {
    if (TitleAffinity.franchiseStem(item.title) != stem) return;
    byTitle.putIfAbsent(item.ref.opaque, () => item);
  }

  add(subject);
  related.forEach(add);
  if (byTitle.length < 2) return const <FranchiseEntry>[];

  final List<FranchiseEntry> entries = <FranchiseEntry>[
    for (final AnimeSummary item in byTitle.values)
      FranchiseEntry(anime: item, season: TitleAffinity.season(item.title)),
  ];
  entries.sort((FranchiseEntry a, FranchiseEntry b) {
    final int byOrder = a.order.compareTo(b.order);
    if (byOrder != 0) return byOrder;
    final int byYear = (a.anime.year ?? 9999).compareTo(b.anime.year ?? 9999);
    if (byYear != 0) return byYear;
    return a.anime.title.compareTo(b.anime.title);
  });
  return entries;
}

/// The entry that is being looked at.
FranchiseEntry? selectedEntry(List<FranchiseEntry> entries, AnimeRef ref) {
  for (final FranchiseEntry entry in entries) {
    if (entry.anime.ref == ref) return entry;
  }
  return null;
}
