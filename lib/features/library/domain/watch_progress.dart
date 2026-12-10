import 'package:flutter/foundation.dart';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/enums.dart';

Map<String, Object?> _asMap(Object? value) => value is Map
    ? value.map<String, Object?>(
        (Object? key, Object? value) => MapEntry<String, Object?>(key.toString(), value),
      )
    : const <String, Object?>{};

DateTime? _parseDate(Object? value) {
  if (value is String) return DateTime.tryParse(value);
  if (value == null) return null;
  try {
    final dynamic v = value;
    final Object? r = v.toDate();
    if (r is DateTime) return r;
  } catch (_) {}
  if (value is Map) {
    final int? seconds = (value['seconds'] as num?)?.toInt();
    if (seconds != null) {
      return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    }
  }
  return null;
}

/// The watch progress of one episode.
@immutable
class WatchProgress {
  const WatchProgress({
    required this.animeRef,
    required this.episodeRef,
    required this.episodeNumber,
    required this.positionMs,
    required this.durationMs,
    required this.isWatched,
    required this.updatedAt,
    this.animeTitle = '',
    this.coverUrl = '',
    this.nextEpisodeRef,
    this.nextEpisodeNumber,
    this.animeType = AnimeType.unknown,
  });

  final AnimeRef animeRef;
  final EpisodeRef episodeRef;
  final int episodeNumber;
  final int positionMs;
  final int durationMs;
  final bool isWatched;
  final DateTime updatedAt;

  /// Snapshot of the title, so «تابع المشاهدة» never needs a network call to
  /// label an entry or to hand the player its first frame.
  final String animeTitle;
  final String coverUrl;

  /// The work's own type, so «تابع المشاهدة» says «فيلم» for a film.
  final AnimeType animeType;

  /// The episode after [episodeRef], recorded while the player had the full
  /// list in memory, so a finished episode can offer the next one.
  final EpisodeRef? nextEpisodeRef;
  final int? nextEpisodeNumber;

  bool get isFinished => isWatched || fraction >= 0.5;

  /// The share of the episode still ahead, in whole minutes.
  int get remainingMinutes {
    if (durationMs <= 0) return 0;
    final int left = durationMs - positionMs;
    return (left / 60000).ceil().clamp(0, 10000);
  }

  /// The watched share of the episode, `0` when the duration is unknown.
  double get fraction {
    if (durationMs <= 0) return 0;
    return (positionMs / durationMs).clamp(0.0, 1.0);
  }

  WatchProgress copyWith({
    int? positionMs,
    int? durationMs,
    bool? isWatched,
    DateTime? updatedAt,
  }) {
    return WatchProgress(
      animeRef: animeRef,
      episodeRef: episodeRef,
      episodeNumber: episodeNumber,
      positionMs: positionMs ?? this.positionMs,
      durationMs: durationMs ?? this.durationMs,
      isWatched: isWatched ?? this.isWatched,
      updatedAt: updatedAt ?? this.updatedAt,
      animeTitle: animeTitle,
      coverUrl: coverUrl,
      nextEpisodeRef: nextEpisodeRef,
      nextEpisodeNumber: nextEpisodeNumber,
      animeType: animeType,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'animeRef': animeRef.toJson(),
    'episodeRef': episodeRef.toJson(),
    'episodeNumber': episodeNumber,
    'positionMs': positionMs,
    'durationMs': durationMs,
    'isWatched': isWatched,
    'updatedAt': updatedAt.toIso8601String(),
    'animeTitle': animeTitle,
    'coverUrl': coverUrl,
    'animeType': animeType.name,
    if (nextEpisodeRef != null) 'nextEpisodeRef': nextEpisodeRef!.toJson(),
    if (nextEpisodeNumber != null) 'nextEpisodeNumber': nextEpisodeNumber,
  };

  static WatchProgress fromJson(Map<String, Object?> json) => WatchProgress(
    animeRef: AnimeRef.fromJson(_asMap(json['animeRef'])),
    episodeRef: EpisodeRef.fromJson(_asMap(json['episodeRef'])),
    episodeNumber: (json['episodeNumber'] as num?)?.toInt() ?? 0,
    positionMs: (json['positionMs'] as num?)?.toInt() ?? 0,
    durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
    isWatched: json['isWatched'] == true,
    updatedAt: _parseDate(json['updatedAt']) ?? DateTime.now(),
    animeTitle: json['animeTitle'] as String? ?? '',
    coverUrl: json['coverUrl'] as String? ?? '',
    animeType: AnimeType.fromRaw(json['animeType']?.toString()),
    nextEpisodeRef: json['nextEpisodeRef'] is Map
        ? EpisodeRef.fromJson(_asMap(json['nextEpisodeRef']))
        : null,
    nextEpisodeNumber: (json['nextEpisodeNumber'] as num?)?.toInt(),
  );

  @override
  bool operator ==(Object other) =>
      other is WatchProgress &&
      other.episodeRef == episodeRef &&
      other.episodeNumber == episodeNumber &&
      other.positionMs == positionMs &&
      other.durationMs == durationMs &&
      other.isWatched == isWatched &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    episodeRef,
    episodeNumber,
    positionMs,
    durationMs,
    isWatched,
    updatedAt,
  );
}
