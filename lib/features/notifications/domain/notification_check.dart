import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/features/notifications/domain/alert_rules.dart';
import 'package:flutter/foundation.dart';

/// After this gap the current feed becomes the baseline again, so a device
/// that was offline for a long time never floods the user on its first check.
const Duration kNotificationBaselineGap = Duration(days: 7);

/// What one check found in the Latest feed, before the switches and the cap.
@immutable
class FreshEpisodes {
  const FreshEpisodes({
    this.fresh = const <EpisodeAlert>[],
    this.baselineKeys,
    this.skippedAsBaseline = 0,
    this.filteredAdult = 0,
    this.filteredIncognito = 0,
    this.filteredAlreadyNotified = 0,
  });

  /// The episodes that are new since the last check.
  final List<EpisodeAlert> fresh;

  /// Set when this run only records a new baseline: the keys to remember.
  final List<String>? baselineKeys;

  final int skippedAsBaseline;
  final int filteredAdult;
  final int filteredIncognito;
  final int filteredAlreadyNotified;

  bool get isBaseline => baselineKeys != null;
  bool get isEmpty => fresh.isEmpty;
}

/// Applies the baseline, the +18 gate, the incognito mode and de-duplication.
///
/// The first run, and the first run after [baselineGap], announces nothing:
/// the current feed becomes the baseline. The keys in [seen] are the episodes
/// that were already announced (or part of an older baseline).
FreshEpisodes selectFreshEpisodes({
  required List<LatestEpisode> items,
  required Set<String> seen,
  required bool primed,
  required DateTime? lastRunAt,
  required DateTime now,
  required ContentGate gate,
  bool incognito = false,
  Duration baselineGap = kNotificationBaselineGap,
}) {
  final DateTime? last = lastRunAt;
  final bool longGap =
      last != null && now.difference(last) > baselineGap;
  if (!primed || longGap) {
    return FreshEpisodes(
      baselineKeys: <String>[
        for (final LatestEpisode item in items) item.episodeRef.opaque,
      ],
      skippedAsBaseline: items.length,
    );
  }
  if (incognito) {
    return FreshEpisodes(filteredIncognito: items.length);
  }
  final Set<String> taken = <String>{...seen};
  final List<EpisodeAlert> fresh = <EpisodeAlert>[];
  var filteredAdult = 0;
  var filteredAlreadyNotified = 0;
  for (final LatestEpisode item in items) {
    if (!gate.allows(genres: item.genres, title: item.animeTitle)) {
      filteredAdult++;
      continue;
    }
    final String key = item.episodeRef.opaque;
    if (!taken.add(key)) {
      filteredAlreadyNotified++;
      continue;
    }
    fresh.add(
      EpisodeAlert(
        workId: item.animeRef.opaque,
        episodeId: key,
        title: item.animeTitle,
        episodeNumber: item.episodeNumber,
        coverUrl: item.coverUrl,
        isMovie: item.isMovie,
      ),
    );
  }
  return FreshEpisodes(
    fresh: fresh,
    filteredAdult: filteredAdult,
    filteredAlreadyNotified: filteredAlreadyNotified,
  );
}
