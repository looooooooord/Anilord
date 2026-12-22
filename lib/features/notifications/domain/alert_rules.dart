import 'package:flutter/foundation.dart';

/// One episode that the background check found in the Latest feed.
@immutable
class EpisodeAlert {
  const EpisodeAlert({
    required this.workId,
    required this.episodeId,
    required this.title,
    required this.episodeNumber,
    this.coverUrl = '',
    this.isMovie = false,
  });

  final String workId;
  final String episodeId;
  final String title;
  final int episodeNumber;
  final String coverUrl;
  final bool isMovie;

  /// The stable key that stops the same episode from notifying twice, even
  /// after a restart, a source flap or a cleared cache.
  String get key => '$workId|$episodeId';

  Map<String, Object?> toJson() => <String, Object?>{
    'workId': workId,
    'episodeId': episodeId,
    'title': title,
    'episodeNumber': episodeNumber,
    'coverUrl': coverUrl,
    'isMovie': isMovie,
  };

  static EpisodeAlert fromJson(Map<String, Object?> json) => EpisodeAlert(
    workId: json['workId']?.toString() ?? '',
    episodeId: json['episodeId']?.toString() ?? '',
    title: json['title']?.toString() ?? '',
    episodeNumber: (json['episodeNumber'] as num?)?.toInt() ?? 0,
    coverUrl: json['coverUrl']?.toString() ?? '',
    isMovie: json['isMovie'] == true,
  );
}

/// What one check is allowed to show.
@immutable
class AlertPlan {
  const AlertPlan({required this.individual, required this.digest});

  /// Shown one by one, at most [kMaxIndividualAlerts].
  final List<EpisodeAlert> individual;

  /// Collapsed into one grouped summary notification.
  final List<EpisodeAlert> digest;

  bool get isEmpty => individual.isEmpty && digest.isEmpty;
}

/// The most individual notifications one check may raise.
const int kMaxIndividualAlerts = 3;

/// The episodes that appeared after the baseline.
///
/// On the first run (or after a long gap) nothing is announced: the current
/// feed only becomes the baseline, so installing the app never floods the user
/// with old episodes.
List<EpisodeAlert> freshAfterBaseline({
  required List<EpisodeAlert> feed,
  required Set<String> seen,
  required bool primed,
}) {
  if (!primed) return const <EpisodeAlert>[];
  final Set<String> known = <String>{...seen};
  final List<EpisodeAlert> fresh = <EpisodeAlert>[];
  for (final EpisodeAlert item in feed) {
    if (known.add(item.key)) fresh.add(item);
  }
  return fresh;
}

/// Applies the switches, the de-duplication and the per-check cap.
///
/// Library titles follow [libraryAlerts]; everything else follows
/// [newEpisodes]. The first [cap] fresh episodes become individual
/// notifications and the rest collapse into one summary.
AlertPlan planEpisodeAlerts({
  required List<EpisodeAlert> candidates,
  required Set<String> notifiedKeys,
  required Set<String> libraryWorkIds,
  required bool newEpisodes,
  required bool libraryAlerts,
  int cap = kMaxIndividualAlerts,
}) {
  final int safeCap = cap < 0 ? 0 : cap;
  final Set<String> taken = <String>{...notifiedKeys};
  final List<EpisodeAlert> allowed = <EpisodeAlert>[];
  for (final EpisodeAlert item in candidates) {
    final bool inLibrary = libraryWorkIds.contains(item.workId);
    if (inLibrary ? !libraryAlerts : !newEpisodes) continue;
    if (!taken.add(item.key)) continue;
    allowed.add(item);
  }
  if (allowed.length <= safeCap) {
    return AlertPlan(individual: allowed, digest: const <EpisodeAlert>[]);
  }
  return AlertPlan(
    individual: allowed.sublist(0, safeCap),
    digest: allowed.sublist(safeCap),
  );
}

/// The keys that are now announced and must be remembered.
List<String> keysToRemember(Iterable<EpisodeAlert> alerts) =>
    <String>[for (final EpisodeAlert alert in alerts) alert.key];

/// Keeps the remembered keys bounded: the newest [limit] survive.
List<String> pruneKeys(Iterable<String> keys, {int limit = 600}) {
  final List<String> list = <String>[...keys];
  if (list.length <= limit) return list;
  return list.sublist(list.length - limit);
}

/// How many more times a «ذكّرني» alert may repeat after the first one.
///
/// The first notification is sent once; the repeats are capped so the alert
/// stops on its own even when the user never opens it.
int reminderRepeatsLeft({required int delivered, int cap = 3}) {
  final int left = cap - delivered;
  return left < 0 ? 0 : left;
}

/// The delay before repeat number [index] (1-based) of a reminder.
Duration reminderRepeatDelay(int index) {
  switch (index) {
    case 1:
      return const Duration(minutes: 30);
    case 2:
      return const Duration(hours: 2);
    default:
      return const Duration(hours: 6);
  }
}

/// Whether a work may raise a notification under the content gate: a hidden
/// +18 title never notifies.
bool mayNotifyWork({required bool hiddenByGate}) => !hiddenByGate;
