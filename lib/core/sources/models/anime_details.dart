import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:flutter/foundation.dart';

/// Everything the details screen shows about one title.
@immutable
class AnimeDetails {
  const AnimeDetails({
    required this.summary,
    this.synopsis,
    this.studio,
    this.season,
    this.episodeDuration,
    this.totalEpisodes,
    this.related = const <AnimeSummary>[],
  });

  final AnimeSummary summary;
  final String? synopsis;
  final String? studio;

  /// Season label, e.g. «الجزء الثاني».
  final String? season;
  final Duration? episodeDuration;
  final int? totalEpisodes;

  /// Other titles the source pairs with this one.
  final List<AnimeSummary> related;

  AnimeSummary get anime => summary;

  AnimeDetails copyWith({
    AnimeSummary? summary,
    String? synopsis,
    String? studio,
    String? season,
    Duration? episodeDuration,
    int? totalEpisodes,
    List<AnimeSummary>? related,
  }) {
    return AnimeDetails(
      summary: summary ?? this.summary,
      synopsis: synopsis ?? this.synopsis,
      studio: studio ?? this.studio,
      season: season ?? this.season,
      episodeDuration: episodeDuration ?? this.episodeDuration,
      totalEpisodes: totalEpisodes ?? this.totalEpisodes,
      related: related ?? this.related,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'summary': summary.toJson(),
    'synopsis': synopsis,
    'studio': studio,
    'season': season,
    'episodeDurationSeconds': episodeDuration?.inSeconds,
    'totalEpisodes': totalEpisodes,
    'related': [for (final item in related) item.toJson()],
  };

  static AnimeDetails fromJson(Map<String, Object?> json) => AnimeDetails(
    summary: AnimeSummary.fromJson(
      (json['summary'] as Map? ?? const <String, Object?>{})
          .cast<String, Object?>(),
    ),
    synopsis: json['synopsis'] as String?,
    studio: json['studio'] as String?,
    season: json['season'] as String?,
    episodeDuration: json['episodeDurationSeconds'] is num
        ? Duration(seconds: (json['episodeDurationSeconds'] as num).toInt())
        : null,
    totalEpisodes: (json['totalEpisodes'] as num?)?.toInt(),
    related: <AnimeSummary>[
      for (final item in (json['related'] as List? ?? const <Object?>[]))
        if (item is Map) AnimeSummary.fromJson(item.cast<String, Object?>()),
    ],
  );

  @override
  bool operator ==(Object other) =>
      other is AnimeDetails &&
      other.summary == summary &&
      other.synopsis == synopsis &&
      other.studio == studio &&
      other.season == season &&
      other.episodeDuration == episodeDuration &&
      other.totalEpisodes == totalEpisodes &&
      listEquals(other.related, related);

  @override
  int get hashCode => Object.hash(
    summary,
    synopsis,
    studio,
    season,
    episodeDuration,
    totalEpisodes,
    Object.hashAll(related),
  );
}
