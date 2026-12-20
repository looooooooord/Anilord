import 'package:flutter/foundation.dart';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/enums.dart';

/// A title as shown in every list of the app.
@immutable
class AnimeSummary {
  const AnimeSummary({
    required this.ref,
    required this.title,
    required this.coverUrl,
    this.alternativeTitle,
    this.bannerUrl,
    this.genres = const <String>[],
    this.rating,
    this.status = AnimeStatus.unknown,
    this.type = AnimeType.unknown,
    this.year,
    this.totalEpisodes,
    this.dubbed = false,
  });

  final AnimeRef ref;
  final String title;
  final String? alternativeTitle;

  /// Poster for the title; empty when a source publishes no artwork.
  final String coverUrl;
  final String? bannerUrl;
  final List<String> genres;
  final double? rating;
  final AnimeStatus status;
  final AnimeType type;
  final int? year;

  /// Episode count when the source publishes one.
  final int? totalEpisodes;

  /// True when the source marks this entry as a dubbed version.
  final bool dubbed;

  AnimeSummary copyWith({
    AnimeRef? ref,
    String? title,
    String? alternativeTitle,
    String? coverUrl,
    String? bannerUrl,
    List<String>? genres,
    double? rating,
    AnimeStatus? status,
    AnimeType? type,
    int? year,
    int? totalEpisodes,
    bool? dubbed,
  }) {
    return AnimeSummary(
      ref: ref ?? this.ref,
      title: title ?? this.title,
      alternativeTitle: alternativeTitle ?? this.alternativeTitle,
      coverUrl: coverUrl ?? this.coverUrl,
      bannerUrl: bannerUrl ?? this.bannerUrl,
      genres: genres ?? this.genres,
      rating: rating ?? this.rating,
      status: status ?? this.status,
      type: type ?? this.type,
      year: year ?? this.year,
      totalEpisodes: totalEpisodes ?? this.totalEpisodes,
      dubbed: dubbed ?? this.dubbed,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'ref': ref.toJson(),
    'title': title,
    'alternativeTitle': alternativeTitle,
    'coverUrl': coverUrl,
    'bannerUrl': bannerUrl,
    'genres': genres,
    'rating': rating,
    'status': status.toJson(),
    'type': type.toJson(),
    'year': year,
    'totalEpisodes': totalEpisodes,
    'dubbed': dubbed,
  };

  static AnimeSummary fromJson(Map<String, Object?> json) => AnimeSummary(
    ref: AnimeRef.fromJson(
      (json['ref'] as Map? ?? const <String, Object?>{})
          .cast<String, Object?>(),
    ),
    title: json['title'] as String? ?? '',
    alternativeTitle: json['alternativeTitle'] as String?,
    coverUrl: json['coverUrl'] as String? ?? '',
    bannerUrl: json['bannerUrl'] as String?,
    genres: <String>[
      for (final genre in (json['genres'] as List? ?? const <Object?>[]))
        if (genre != null) genre.toString(),
    ],
    rating: (json['rating'] as num?)?.toDouble(),
    status: AnimeStatus.fromJson(json['status']),
    type: AnimeType.fromJson(json['type']),
    year: (json['year'] as num?)?.toInt(),
    totalEpisodes: (json['totalEpisodes'] as num?)?.toInt(),
    dubbed: json['dubbed'] == true,
  );

  @override
  bool operator ==(Object other) =>
      other is AnimeSummary &&
      other.ref == ref &&
      other.title == title &&
      other.alternativeTitle == alternativeTitle &&
      other.coverUrl == coverUrl &&
      other.bannerUrl == bannerUrl &&
      listEquals(other.genres, genres) &&
      other.rating == rating &&
      other.status == status &&
      other.type == type &&
      other.year == year &&
      other.totalEpisodes == totalEpisodes &&
      other.dubbed == dubbed;

  @override
  int get hashCode => Object.hash(
    ref,
    title,
    alternativeTitle,
    coverUrl,
    bannerUrl,
    Object.hashAll(genres),
    rating,
    status,
    type,
    year,
    totalEpisodes,
    dubbed,
  );
}
