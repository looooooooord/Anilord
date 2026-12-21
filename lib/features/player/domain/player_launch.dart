import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:flutter/foundation.dart';

/// What a card passes into the player, so the first frame already knows the
/// title, the episode number and the poster without waiting for a request.
@immutable
class PlayerLaunch {
  const PlayerLaunch({
    required this.anime,
    required this.episodeRef,
    this.episodeNumber,
    this.episodeTitle,
  });

  final AnimeSummary anime;
  final EpisodeRef episodeRef;
  final int? episodeNumber;
  final String? episodeTitle;
}
