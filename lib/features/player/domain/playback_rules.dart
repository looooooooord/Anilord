import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:flutter/foundation.dart';

/// What went wrong, in the few kinds the player can explain to the user.
enum PlaybackErrorKind { offline, noLinks, geoBlocked, linkExpired, decode, serverFailed }

/// Maps a raw player or resolver message to one generic kind.
///
/// The message never reaches the interface; only this kind does. Source names
/// and hosts are never read from it.
PlaybackErrorKind classifyPlaybackError({
  required bool online,
  String? message,
  bool allServersFailed = false,
  int? statusCode,
}) {
  if (!online) return PlaybackErrorKind.offline;
  final String text = (message ?? '').toLowerCase();
  final int? code =
      statusCode ??
      int.tryParse(RegExp(r'\b(?:http\s*(?:error)?\s*)?([45]\d\d)\b').firstMatch(text)?.group(1) ?? '');
  if (code == 404 || code == 410 || code == 401) {
    return PlaybackErrorKind.linkExpired;
  }
  if (code == 403) return PlaybackErrorKind.geoBlocked;
  if (code == 451) return PlaybackErrorKind.geoBlocked;
  if (text.contains('geo') ||
      text.contains('region') ||
      text.contains('country') ||
      text.contains('blocked') ||
      text.contains('forbidden')) {
    return PlaybackErrorKind.geoBlocked;
  }
  if (text.contains('decode') ||
      text.contains('codec') ||
      text.contains('could not open') ||
      text.contains('failed to open') ||
      text.contains('invalid data')) {
    return PlaybackErrorKind.decode;
  }
  if (text.contains('expired') || text.contains('410')) {
    return PlaybackErrorKind.linkExpired;
  }
  return PlaybackErrorKind.serverFailed;
}

/// The episode number the player shows: the catalogue's episode first, then
/// the number the card passed, then the saved progress. An opaque source key
/// is never read as a number.
int playerEpisodeNumber({int? fromEpisode, int? fromLaunch, int? fromSaved}) {
  if (fromEpisode != null && fromEpisode > 0) return fromEpisode;
  if (fromLaunch != null && fromLaunch > 0) return fromLaunch;
  if (fromSaved != null && fromSaved > 0) return fromSaved;
  return 0;
}

/// The next step of the failure fallback sequence.
enum FallbackStep { nextServer, refreshLinks, softwareDecode, giveUp }

FallbackStep nextFallbackStep({
  required bool hasNextCandidate,
  required bool refreshed,
  required bool softwareTried,
}) {
  if (hasNextCandidate) return FallbackStep.nextServer;
  if (!refreshed) return FallbackStep.refreshLinks;
  if (!softwareTried) return FallbackStep.softwareDecode;
  return FallbackStep.giveUp;
}

/// A known opening sequence inside the episode.
@immutable
class IntroWindow {
  const IntroWindow({required this.start, required this.end});

  final Duration start;
  final Duration end;

  bool contains(Duration position) => position >= start && position < end;

  @override
  bool operator ==(Object other) =>
      other is IntroWindow && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// The fallback intro window when the source publishes none: the opening
/// seconds only.
const Duration skipIntroWindow = Duration(seconds: 10);

/// The fallback outro window when the source publishes no credits data.
const Duration skipOutroWindow = Duration(seconds: 30);

/// The window in which the next-episode card may appear: the last two minutes.
const Duration nextEpisodeWindow = Duration(minutes: 2);

/// Whether the skip-intro pill belongs on screen right now.
///
/// With a known intro window it shows only inside that window. Without one it
/// shows only during [skipIntroWindow] (the first ten seconds), never all the
/// time and never after it was used for this episode.
bool shouldOfferSkipIntro({
  required bool enabled,
  required bool isMovie,
  required bool used,
  required Duration position,
  IntroWindow? window,
}) {
  if (!enabled || isMovie || used) return false;
  if (window != null) return window.contains(position);
  return position >= Duration.zero && position < skipIntroWindow;
}

/// Where «تخطّي المقدمة» jumps: the end of the known intro, or the fallback
/// mark, never past the episode duration.
Duration skipIntroTarget({Duration? duration, IntroWindow? window}) {
  const Duration fallback = Duration(seconds: 85);
  final Duration target = window?.end ?? fallback;
  if (duration != null && duration > Duration.zero && target > duration) {
    return duration;
  }
  return target;
}

/// Whether the skip-outro pill belongs on screen right now.
bool shouldOfferSkipOutro({
  required bool enabled,
  required bool isMovie,
  required bool used,
  required Duration position,
  required Duration duration,
  IntroWindow? window,
}) {
  if (!enabled || isMovie || used || duration <= Duration.zero) return false;
  if (window != null) return window.contains(position);
  final Duration remaining = duration - position;
  return remaining > Duration.zero && remaining <= skipOutroWindow;
}

/// Whether the next-episode card belongs on screen: only in the last two
/// minutes or once the known credits start, never at the beginning.
bool shouldShowNextCard({
  required Duration position,
  required Duration duration,
  required bool hasNext,
  required bool dismissed,
  Duration? creditsStart,
}) {
  if (!hasNext || dismissed || duration <= Duration.zero) return false;
  final Duration remaining = duration - position;
  if (remaining <= Duration.zero) return true;
  if (creditsStart != null && position >= creditsStart) return true;
  return remaining <= nextEpisodeWindow;
}

/// Seconds left on the next-episode countdown, inside the last-two-minutes
/// window.
int nextEpisodeCountdown({
  required Duration position,
  required Duration duration,
}) {
  final int remaining = (duration - position).inSeconds;
  if (remaining < 0) return 0;
  return remaining > nextEpisodeWindow.inSeconds
      ? nextEpisodeWindow.inSeconds
      : remaining;
}

/// An episode counts as watched once half of it was seen.
bool isWatchedAt({required Duration position, required Duration duration}) {
  if (duration <= Duration.zero) return false;
  return position.inMilliseconds >= duration.inMilliseconds / 2;
}

/// Where playback should resume, or `null` to start from the beginning.
///
/// Short saves and episodes that are nearly finished start over instead.
Duration? resumeTarget({
  required Duration? saved,
  required Duration duration,
  required bool enabled,
}) {
  if (!enabled || saved == null) return null;
  if (saved < const Duration(seconds: 10)) return null;
  if (duration > Duration.zero &&
      saved.inMilliseconds > duration.inMilliseconds * 0.9) {
    return null;
  }
  return saved;
}

/// Throttles progress saves to one per interval, except on pause, exit and
/// app background where the caller forces a save.
class ProgressThrottle {
  ProgressThrottle({this.interval = const Duration(seconds: 5)});

  final Duration interval;
  DateTime? _lastAt;
  Duration? _lastSaved;

  Duration? get lastSaved => _lastSaved;

  bool shouldSave({
    required Duration position,
    required DateTime now,
    bool force = false,
  }) {
    if (position < const Duration(seconds: 2)) return false;
    if (!force) {
      if (_lastAt != null && now.difference(_lastAt!) < interval) return false;
    }
    _lastAt = now;
    _lastSaved = position;
    return true;
  }

  void reset() {
    _lastAt = null;
    _lastSaved = null;
  }
}

// ---------------------------------------------------------------- qualities

/// Real qualities only, derived from each stream's own height, highest first.
///
/// Streams whose height is unknown are left out of the quality list unless no
/// stream publishes a height at all.
List<int> realQualityHeights(List<VideoStream> streams) {
  final Set<int> heights = <int>{};
  for (final VideoStream stream in streams) {
    final int rank = stream.qualityRank;
    if (rank > 0) heights.add(rank);
  }
  if (heights.isEmpty && streams.isNotEmpty) {
    return <int>[0];
  }
  final List<int> sorted = heights.toList()
    ..sort((int a, int b) => b.compareTo(a));
  return sorted;
}

String qualityLabel(int height) => height > 0 ? '${height}p' : '';

/// Target height for the smart auto quality, from the measured network rate.
int autoQualityHeight({required int measuredKbps, bool dataSaver = false}) {
  int target;
  if (measuredKbps >= 5000) {
    target = 1080;
  } else if (measuredKbps >= 2500) {
    target = 720;
  } else if (measuredKbps >= 1200) {
    target = 480;
  } else {
    target = 360;
  }
  if (dataSaver && target > 480) target = 480;
  return target;
}

/// Chooses one stream index from [streams] (sorted highest height first).
///
/// Order of trust: exact default height, exact fallback height, nearest lower
/// than the default, nearest above it, then the highest available. When smart
/// auto quality is on, the measured rate picks the target height instead.
int pickQualityIndex({
  required List<VideoStream> streams,
  String? preferredQuality,
  String? fallbackQuality,
  bool auto = false,
  int? measuredKbps,
  bool dataSaver = false,
}) {
  if (streams.isEmpty) return -1;
  int? target;
  if (auto && measuredKbps != null) {
    target = autoQualityHeight(
      measuredKbps: measuredKbps,
      dataSaver: dataSaver,
    );
    return _matchHeight(streams, target);
  }
  target = VideoStream.rankOf(preferredQuality ?? '');
  if (target <= 0) {
    // No default quality: the highest available (capped by data saver).
    if (dataSaver) return _matchHeight(streams, 480);
    return 0;
  }
  final int exact = _exactHeight(streams, target);
  if (exact >= 0) return exact;
  final int fallback = VideoStream.rankOf(fallbackQuality ?? '');
  if (fallback > 0) {
    final int fallbackExact = _exactHeight(streams, fallback);
    if (fallbackExact >= 0) return fallbackExact;
  }
  final int lower = _nearestBelow(streams, target);
  if (lower >= 0) return lower;
  final int above = _nearestAbove(streams, target);
  if (above >= 0) return above;
  return 0;
}

int _exactHeight(List<VideoStream> streams, int height) {
  for (int i = 0; i < streams.length; i++) {
    if (streams[i].qualityRank == height) return i;
  }
  return -1;
}

int _nearestBelow(List<VideoStream> streams, int target) {
  int best = -1;
  int bestRank = -1;
  for (int i = 0; i < streams.length; i++) {
    final int rank = streams[i].qualityRank;
    if (rank <= 0 || rank >= target) continue;
    if (rank > bestRank) {
      bestRank = rank;
      best = i;
    }
  }
  return best;
}

int _nearestAbove(List<VideoStream> streams, int target) {
  int best = -1;
  int bestRank = 1 << 30;
  for (int i = 0; i < streams.length; i++) {
    final int rank = streams[i].qualityRank;
    if (rank <= target) continue;
    if (rank < bestRank) {
      bestRank = rank;
      best = i;
    }
  }
  return best;
}

int _matchHeight(List<VideoStream> streams, int target) {
  final int exact = _exactHeight(streams, target);
  if (exact >= 0) return exact;
  final int lower = _nearestBelow(streams, target);
  if (lower >= 0) return lower;
  final int above = _nearestAbove(streams, target);
  if (above >= 0) return above;
  return 0;
}

/// The index in [streams] for a chosen real quality height; keeps the first
/// stream with that height.
int streamIndexForHeight(List<VideoStream> streams, int height) {
  if (height <= 0) return streams.isEmpty ? -1 : 0;
  final int exact = _exactHeight(streams, height);
  return exact >= 0 ? exact : pickQualityIndex(streams: streams, preferredQuality: '${height}p');
}

// ------------------------------------------------------------------ servers

/// When playback stops moving for this long it counts as a stall and the
/// player moves to the next server.
const Duration stallThreshold = Duration(seconds: 8);

/// Where a long-press boost settles after it is held: x2 first, then x3.
const double boostStepOne = 2;
const double boostStepTwo = 3;
const Duration boostSecondStepAfter = Duration(milliseconds: 900);

/// Whether the player controls belong on screen right now.
bool shouldShowControls({
  required bool overlay,
  required bool playing,
  required bool ready,
  required bool loading,
  required bool buffering,
  required bool error,
  required bool locked,
}) {
  if (locked) return false;
  return overlay || !playing || !ready || loading || buffering || error;
}

/// The position an automatic server switch keeps: the exact current position
/// when it is past the opening, otherwise none.
Duration? failoverKeep(Duration position) =>
    position > const Duration(seconds: 1) ? position : null;

double nextBoostRate(double heldForMs, {bool secondStep = true}) =>
    secondStep && heldForMs >= boostSecondStepAfter.inMilliseconds
    ? boostStepTwo
    : boostStepOne;
