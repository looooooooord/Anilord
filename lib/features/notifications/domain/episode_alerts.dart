import 'package:flutter/foundation.dart';

import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/features/notifications/domain/notification_preferences.dart';

/// How many single cards one check posts before the rest is folded into the
/// summary. Android refuses more than about fifty cards a second, and a shade
/// of twenty rows is noise, not news.
const int kMaxEpisodeAlerts = 4;

/// Keeps at most this many episode handles; the feed only shows the newest.
const int kMaxSeenEpisodes = 600;

/// One episode the check wants to announce.
@immutable
class EpisodeAlert {
  const EpisodeAlert({required this.episode, required this.inLibrary});

  final LatestEpisode episode;

  /// True when the title sits in any library section and library alerts are
  /// on. These are posted first, on their own channel.
  final bool inLibrary;

  /// A stable handle for dedup and for the notification id.
  String get key => episode.episodeRef.opaque;
}

/// What one check decided, before anything is shown.
@immutable
class AlertPlan {
  const AlertPlan({
    required this.baselineOnly,
    required this.alerts,
    required this.nextSeen,
    required this.freshCount,
  });

  /// The first run only records the current feed: no flood of old episodes.
  final bool baselineOnly;

  /// Everything that passed the settings, library first, in feed order.
  final List<EpisodeAlert> alerts;

  /// The handles to store so none of these is announced again.
  final List<String> nextSeen;

  /// How many episodes were new this time, including the silently dropped one
  /// when the matching alert switch is off.
  final int freshCount;

  bool get isEmpty => alerts.isEmpty;
}

/// A stable, positive 31-bit id for one episode.
///
/// Dart's `String.hashCode` is seeded per isolate and per process, so the
/// background check and the app could compute two different ids for the same
/// episode and show it twice. This FNV-1a value never changes.
int stableAlertId(String key) {
  var hash = 0x811c9dc5;
  for (final int unit in key.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  // The high nibble keeps episode cards clear of download ids.
  return 0x20000000 | (hash & 0x0FFFFFFF);
}

int episodeAlertId(EpisodeAlert alert) => stableAlertId(alert.key);

/// Decide which episodes in [items] to announce.
///
/// The rules, in order:
/// - an episode already in [seen] is never announced again;
/// - the first run ([primed] false) saves a baseline and posts nothing;
/// - a title in [library] uses the library switch; every other title uses the
///   new-episodes switch, so one turned-off switch never blocks the other;
/// - library episodes come first, then the rest in feed order.
AlertPlan planEpisodeAlerts({
  required List<LatestEpisode> items,
  required Set<String> seen,
  required bool primed,
  required NotificationPreferences settings,
  required Set<String> library,
}) {
  final List<EpisodeAlert> fresh = <EpisodeAlert>[];
  final Set<String> known = <String>{...seen};
  for (final LatestEpisode item in items) {
    final String key = item.episodeRef.opaque;
    if (!known.add(key)) continue;
    final bool inLibrary = library.contains(item.animeRef.opaque);
    final bool allowed = inLibrary
        ? settings.libraryAlerts
        : settings.newEpisodes;
    if (allowed) {
      fresh.add(EpisodeAlert(episode: item, inLibrary: inLibrary));
    }
  }

  // The newest handles come first, so a bounded history forgets the oldest
  // episode, never the one that just arrived.
  final Set<String> itemKeys = <String>{
    for (final LatestEpisode item in items) item.episodeRef.opaque,
  };
  final List<String> nextSeen = <String>[
    ...itemKeys,
    for (final String key in seen)
      if (!itemKeys.contains(key)) key,
  ];
  final List<String> bounded = nextSeen.length > kMaxSeenEpisodes
      ? nextSeen.sublist(0, kMaxSeenEpisodes)
      : nextSeen;

  if (!primed) {
    return AlertPlan(
      baselineOnly: true,
      alerts: const <EpisodeAlert>[],
      nextSeen: bounded,
      freshCount: 0,
    );
  }

  final List<EpisodeAlert> ordered = <EpisodeAlert>[
    for (final EpisodeAlert alert in fresh)
      if (alert.inLibrary) alert,
    for (final EpisodeAlert alert in fresh)
      if (!alert.inLibrary) alert,
  ];
  return AlertPlan(
    baselineOnly: false,
    alerts: List<EpisodeAlert>.unmodifiable(ordered),
    nextSeen: bounded,
    freshCount: fresh.length,
  );
}
