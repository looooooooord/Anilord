import 'package:flutter/foundation.dart';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';

/// One freshly released episode, with enough context to open its title.
@immutable
class LatestEpisode {
  const LatestEpisode({
    required this.animeRef,
    required this.animeTitle,
    required this.episodeRef,
    required this.episodeNumber,
    required this.coverUrl,
    this.genres = const <String>[],
    this.rating,
    this.releasedAt,
    this.type = AnimeType.unknown,
    this.status = AnimeStatus.unknown,
  });

  final AnimeRef animeRef;
  final String animeTitle;
  final EpisodeRef episodeRef;
  final int episodeNumber;

  /// Episode thumbnail when the source publishes one, otherwise the poster.
  final String coverUrl;
  final List<String> genres;
  final double? rating;
  final DateTime? releasedAt;

  /// The work's own type and status from its source, so a film is never
  /// labelled as an episode.
  final AnimeType type;
  final AnimeStatus status;

  bool get isMovie => type == AnimeType.movie;

  AnimeSummary get anime => AnimeSummary(
    ref: animeRef,
    title: animeTitle,
    coverUrl: coverUrl,
    genres: genres,
    rating: rating,
    type: type,
    status: status,
  );

  LatestEpisode copyWith({
    AnimeRef? animeRef,
    String? animeTitle,
    EpisodeRef? episodeRef,
    int? episodeNumber,
    String? coverUrl,
    List<String>? genres,
    double? rating,
    DateTime? releasedAt,
    AnimeType? type,
    AnimeStatus? status,
  }) {
    return LatestEpisode(
      animeRef: animeRef ?? this.animeRef,
      animeTitle: animeTitle ?? this.animeTitle,
      episodeRef: episodeRef ?? this.episodeRef,
      episodeNumber: episodeNumber ?? this.episodeNumber,
      coverUrl: coverUrl ?? this.coverUrl,
      genres: genres ?? this.genres,
      rating: rating ?? this.rating,
      releasedAt: releasedAt ?? this.releasedAt,
      type: type ?? this.type,
      status: status ?? this.status,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'animeRef': animeRef.toJson(),
    'animeTitle': animeTitle,
    'episodeRef': episodeRef.toJson(),
    'episodeNumber': episodeNumber,
    'coverUrl': coverUrl,
    'genres': genres,
    'rating': rating,
    'releasedAt': releasedAt?.toIso8601String(),
    'type': type.name,
    'status': status.name,
  };

  static LatestEpisode fromJson(Map<String, Object?> json) => LatestEpisode(
    animeRef: AnimeRef.fromJson(
      (json['animeRef'] as Map? ?? const <String, Object?>{})
          .cast<String, Object?>(),
    ),
    animeTitle: json['animeTitle'] as String? ?? '',
    episodeRef: EpisodeRef.fromJson(
      (json['episodeRef'] as Map? ?? const <String, Object?>{})
          .cast<String, Object?>(),
    ),
    episodeNumber: (json['episodeNumber'] as num?)?.toInt() ?? 0,
    coverUrl: json['coverUrl'] as String? ?? '',
    genres: <String>[
      for (final genre in (json['genres'] as List? ?? const <Object?>[]))
        if (genre != null) genre.toString(),
    ],
    rating: (json['rating'] as num?)?.toDouble(),
    releasedAt: DateTime.tryParse(json['releasedAt'] as String? ?? ''),
    type: AnimeType.fromRaw(json['type']?.toString()),
    status: AnimeStatus.fromRaw(json['status']?.toString()),
  );

  @override
  bool operator ==(Object other) =>
      other is LatestEpisode &&
      other.animeRef == animeRef &&
      other.animeTitle == animeTitle &&
      other.episodeRef == episodeRef &&
      other.episodeNumber == episodeNumber &&
      other.coverUrl == coverUrl &&
      listEquals(other.genres, genres) &&
      other.rating == rating &&
      other.releasedAt == releasedAt &&
      other.type == type &&
      other.status == status;

  @override
  int get hashCode => Object.hash(
    animeRef,
    animeTitle,
    episodeRef,
    episodeNumber,
    coverUrl,
    Object.hashAll(genres),
    rating,
    releasedAt,
    type,
    status,
  );
}
