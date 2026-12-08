import 'package:flutter/foundation.dart';

import 'package:anilord/core/sources/models/latest_episode.dart';

/// Which label a release day gets.
///
/// [undated] is the trailer for episodes whose catalogue published no release
/// moment at all: they keep their own order under one quiet heading instead of
/// being given a date they do not have.
enum ReleaseDayBucket { today, yesterday, thisWeek, earlier, undated }

@immutable
class EpisodeDayGroup {
  const EpisodeDayGroup({
    required this.day,
    required this.bucket,
    required this.items,
  });

  /// Midnight of the release day, the stable key of the header.
  final DateTime day;
  final ReleaseDayBucket bucket;
  final List<LatestEpisode> items;
}

/// Groups episodes by their release day without re-sorting anything: the
/// groups follow the feed order, and each group keeps the order it arrived in,
/// so appending a page never moves a card that is already on screen.
///
/// Episodes whose catalogue published no release moment are collected in one
/// trailing [ReleaseDayBucket.undated] group: no date is invented for them and
/// their catalogue order is kept.
List<EpisodeDayGroup> groupEpisodesByDay(
  Iterable<LatestEpisode> items, {
  required DateTime now,
}) {
  final Map<DateTime, List<LatestEpisode>> byDay =
      <DateTime, List<LatestEpisode>>{};
  final List<LatestEpisode> undated = <LatestEpisode>[];
  for (final LatestEpisode item in items) {
    final DateTime? at = item.releasedAt;
    if (at == null) {
      undated.add(item);
      continue;
    }
    final DateTime day = DateTime(at.year, at.month, at.day);
    (byDay[day] ??= <LatestEpisode>[]).add(item);
  }

  final DateTime today = DateTime(now.year, now.month, now.day);
  return <EpisodeDayGroup>[
    for (final MapEntry<DateTime, List<LatestEpisode>> entry
        in byDay.entries)
      EpisodeDayGroup(
        day: entry.key,
        bucket: bucketFor(entry.key, today),
        items: List<LatestEpisode>.unmodifiable(entry.value),
      ),
    if (undated.isNotEmpty)
      EpisodeDayGroup(
        day: DateTime(today.year, today.month, today.day),
        bucket: ReleaseDayBucket.undated,
        items: List<LatestEpisode>.unmodifiable(undated),
      ),
  ];
}

/// Newest first by real release moment; an episode with no date keeps its own
/// catalogue order after the dated ones. The sort is stable, so equal dates do
/// not reshuffle between two reads.
List<LatestEpisode> orderLatestEpisodes(Iterable<LatestEpisode> items) {
  final List<LatestEpisode> list = List<LatestEpisode>.of(items);
  final List<({int index, DateTime? date, LatestEpisode item})> entries =
      <({int index, DateTime? date, LatestEpisode item})>[
    for (var i = 0; i < list.length; i++)
      (index: i, date: list[i].releasedAt, item: list[i]),
  ];
  bool dated = false;
  for (final entry in entries) {
    if (entry.date != null) {
      dated = true;
      break;
    }
  }
  if (!dated) return list;
  entries.sort((
    ({int index, DateTime? date, LatestEpisode item}) a,
    ({int index, DateTime? date, LatestEpisode item}) b,
  ) {
    final DateTime? left = a.date;
    final DateTime? right = b.date;
    if (left == null && right == null) return a.index.compareTo(b.index);
    if (left == null) return 1;
    if (right == null) return -1;
    final int byDate = right.compareTo(left);
    return byDate != 0 ? byDate : a.index.compareTo(b.index);
  });
  return <LatestEpisode>[for (final entry in entries) entry.item];
}

ReleaseDayBucket bucketFor(DateTime day, DateTime today) {
  final int days = DateTime(
    today.year,
    today.month,
    today.day,
  ).difference(day).inDays;
  if (days <= 0) return ReleaseDayBucket.today;
  if (days == 1) return ReleaseDayBucket.yesterday;
  if (days < 7) return ReleaseDayBucket.thisWeek;
  return ReleaseDayBucket.earlier;
}
