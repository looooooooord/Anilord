import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:flutter/foundation.dart';

/// One episode of a title.
@immutable
class Episode {
  const Episode({
    required this.ref,
    required this.number,
    this.title,
    this.thumbnailUrl,
    this.duration,
    this.releasedAt,
    this.introStartSeconds,
    this.introEndSeconds,
  });

  final EpisodeRef ref;
  final int number;
  final String? title;
  final String? thumbnailUrl;
  final Duration? duration;
  final DateTime? releasedAt;

  /// Opening window published by the source, when it knows it.
  final int? introStartSeconds;
  final int? introEndSeconds;

  Episode copyWith({
    EpisodeRef? ref,
    int? number,
    String? title,
    String? thumbnailUrl,
    Duration? duration,
    DateTime? releasedAt,
    int? introStartSeconds,
    int? introEndSeconds,
  }) {
    return Episode(
      ref: ref ?? this.ref,
      number: number ?? this.number,
      title: title ?? this.title,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      duration: duration ?? this.duration,
      releasedAt: releasedAt ?? this.releasedAt,
      introStartSeconds: introStartSeconds ?? this.introStartSeconds,
      introEndSeconds: introEndSeconds ?? this.introEndSeconds,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'ref': ref.toJson(),
    'number': number,
    'title': title,
    'thumbnailUrl': thumbnailUrl,
    'durationSeconds': duration?.inSeconds,
    'releasedAt': releasedAt?.toIso8601String(),
    if (introStartSeconds != null) 'introStartSeconds': introStartSeconds,
    if (introEndSeconds != null) 'introEndSeconds': introEndSeconds,
  };

  static Episode fromJson(Map<String, Object?> json) => Episode(
    ref: EpisodeRef.fromJson(
      (json['ref'] as Map? ?? const <String, Object?>{})
          .cast<String, Object?>(),
    ),
    number: (json['number'] as num?)?.toInt() ?? 0,
    title: json['title'] as String?,
    thumbnailUrl: json['thumbnailUrl'] as String?,
    duration: json['durationSeconds'] is num
        ? Duration(seconds: (json['durationSeconds'] as num).toInt())
        : null,
    releasedAt: DateTime.tryParse(json['releasedAt'] as String? ?? ''),
    introStartSeconds: (json['introStartSeconds'] as num?)?.toInt(),
    introEndSeconds: (json['introEndSeconds'] as num?)?.toInt(),
  );

  /// Stands in for a title the source owns, for handle comparison only.
  AnimeRef get anime => ref.anime;

  @override
  bool operator ==(Object other) =>
      other is Episode &&
      other.ref == ref &&
      other.number == number &&
      other.title == title &&
      other.thumbnailUrl == thumbnailUrl &&
      other.duration == duration &&
      other.releasedAt == releasedAt &&
      other.introStartSeconds == introStartSeconds &&
      other.introEndSeconds == introEndSeconds;

  @override
  int get hashCode => Object.hash(
    ref,
    number,
    title,
    thumbnailUrl,
    duration,
    releasedAt,
    introStartSeconds,
    introEndSeconds,
  );
}
