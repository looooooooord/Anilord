import 'package:flutter/foundation.dart';

import 'package:anilord/core/sources/models/latest_episode.dart';

/// Which label a release day gets.
enum ReleaseDayBucket { today, yesterday, thisWeek, earlier }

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
/// An episode with no release moment yet (the enricher has not answered) is
/// grouped by the moment it first appears in the feed, which is what the card
/// itself shows as its fallback time.
List<EpisodeDayGroup> groupEpisodesByDay(
  Iterable<LatestEpisode> items, {
  required DateTime now,
}) {
  final Map<DateTime, List<LatestEpisode>> byDay =
      <DateTime, List<LatestEpisode>>{};
  for (final LatestEpisode item in items) {
    final DateTime at = item.releasedAt ?? now;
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
  ];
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
