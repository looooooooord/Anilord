import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:flutter/foundation.dart';

DateTime? _parseWatchDate(Object? value) {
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

/// Per-anime watch time snapshot kept inside a daily record.
@immutable
class AnimeWatchTime {
  const AnimeWatchTime({
    required this.animeRef,
    required this.title,
    required this.coverUrl,
    this.seconds = 0,
  });

  final AnimeRef animeRef;
  final String title;
  final String coverUrl;
  final int seconds;

  AnimeWatchTime copyWith({int? seconds, String? title, String? coverUrl}) {
    return AnimeWatchTime(
      animeRef: animeRef,
      title: title ?? this.title,
      coverUrl: coverUrl ?? this.coverUrl,
      seconds: seconds ?? this.seconds,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'animeRef': animeRef.toJson(),
    'title': title,
    'coverUrl': coverUrl,
    'seconds': seconds,
  };

  static AnimeWatchTime fromJson(Map<String, Object?> json) {
    return AnimeWatchTime(
      animeRef: AnimeRef.fromJson(
        (json['animeRef'] as Map?)?.cast<String, Object?>() ??
            const <String, Object?>{},
      ),
      title: json['title'] as String? ?? '',
      coverUrl: json['coverUrl'] as String? ?? '',
      seconds: (json['seconds'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AnimeWatchTime &&
      other.animeRef == animeRef &&
      other.title == title &&
      other.coverUrl == coverUrl &&
      other.seconds == seconds;

  @override
  int get hashCode => Object.hash(animeRef, title, coverUrl, seconds);
}

/// One local calendar day of watch activity.
@immutable
class DailyWatchStats {
  const DailyWatchStats({
    required this.date,
    this.watchedSeconds = 0,
    this.episodes = 0,
    this.animeSeconds = const <String, AnimeWatchTime>{},
    this.genreSeconds = const <String, int>{},
    this.hourSeconds = const <int>[],
  });

  /// Midnight in the local time zone.
  final DateTime date;
  final int watchedSeconds;
  final int episodes;
  final Map<String, AnimeWatchTime> animeSeconds;
  final Map<String, int> genreSeconds;
  final List<int> hourSeconds;

  DailyWatchStats copyWith({
    int? watchedSeconds,
    int? episodes,
    Map<String, AnimeWatchTime>? animeSeconds,
    Map<String, int>? genreSeconds,
    List<int>? hourSeconds,
  }) {
    return DailyWatchStats(
      date: date,
      watchedSeconds: watchedSeconds ?? this.watchedSeconds,
      episodes: episodes ?? this.episodes,
      animeSeconds: animeSeconds ?? this.animeSeconds,
      genreSeconds: genreSeconds ?? this.genreSeconds,
      hourSeconds: hourSeconds ?? this.hourSeconds,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'date': date.toIso8601String(),
    'watchedSeconds': watchedSeconds,
    'episodes': episodes,
    'animeSeconds': <String, Object?>{
      for (final MapEntry<String, AnimeWatchTime> entry in animeSeconds.entries)
        entry.key: entry.value.toJson(),
    },
    'genreSeconds': genreSeconds,
    'hourSeconds': hourSeconds,
  };

  static DailyWatchStats fromJson(Map<String, Object?> json) {
    final List<int> hours = <int>[
      for (int i = 0; i < 24; i++)
        ((json['hourSeconds'] as List?)?.elementAtOrNull(i) as num?)?.toInt() ??
            0,
    ];
    final Map<String, AnimeWatchTime> anime = <String, AnimeWatchTime>{};
    final Object? rawAnime = json['animeSeconds'];
    if (rawAnime is Map) {
      for (final MapEntry<Object?, Object?> entry in rawAnime.entries) {
        if (entry.value is Map) {
          final AnimeWatchTime value = AnimeWatchTime.fromJson(
            (entry.value as Map).cast<String, Object?>(),
          );
          anime[entry.key.toString()] = value;
        }
      }
    }
    final Map<String, int> genres = <String, int>{};
    final Object? rawGenres = json['genreSeconds'];
    if (rawGenres is Map) {
      for (final MapEntry<Object?, Object?> entry in rawGenres.entries) {
        genres[entry.key.toString()] = (entry.value as num?)?.toInt() ?? 0;
      }
    }
    return DailyWatchStats(
      date: _parseWatchDate(json['date']) ?? DateTime.now(),
      watchedSeconds: (json['watchedSeconds'] as num?)?.toInt() ?? 0,
      episodes: (json['episodes'] as num?)?.toInt() ?? 0,
      animeSeconds: anime,
      genreSeconds: genres,
      hourSeconds: hours,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DailyWatchStats &&
      other.date == date &&
      other.watchedSeconds == watchedSeconds &&
      other.episodes == episodes;

  @override
  int get hashCode => Object.hash(date, watchedSeconds, episodes);
}

/// All-time totals and streak state.
@immutable
class WatchStatsTotals {
  const WatchStatsTotals({
    this.totalWatchedSeconds = 0,
    this.uniqueEpisodes = 0,
    this.longestStreak = 0,
    this.currentStreak = 0,
    this.lastWatchDay,
    this.animeSeconds = const <String, AnimeWatchTime>{},
    this.genreSeconds = const <String, int>{},
    this.hourSeconds = const <int>[],
    this.backfilled = false,
  });

  final int totalWatchedSeconds;
  final int uniqueEpisodes;
  final int longestStreak;
  final int currentStreak;
  final DateTime? lastWatchDay;
  final Map<String, AnimeWatchTime> animeSeconds;
  final Map<String, int> genreSeconds;
  final List<int> hourSeconds;
  final bool backfilled;

  WatchStatsTotals copyWith({
    int? totalWatchedSeconds,
    int? uniqueEpisodes,
    int? longestStreak,
    int? currentStreak,
    DateTime? lastWatchDay,
    Map<String, AnimeWatchTime>? animeSeconds,
    Map<String, int>? genreSeconds,
    List<int>? hourSeconds,
    bool? backfilled,
  }) {
    return WatchStatsTotals(
      totalWatchedSeconds: totalWatchedSeconds ?? this.totalWatchedSeconds,
      uniqueEpisodes: uniqueEpisodes ?? this.uniqueEpisodes,
      longestStreak: longestStreak ?? this.longestStreak,
      currentStreak: currentStreak ?? this.currentStreak,
      lastWatchDay: lastWatchDay ?? this.lastWatchDay,
      animeSeconds: animeSeconds ?? this.animeSeconds,
      genreSeconds: genreSeconds ?? this.genreSeconds,
      hourSeconds: hourSeconds ?? this.hourSeconds,
      backfilled: backfilled ?? this.backfilled,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'totalWatchedSeconds': totalWatchedSeconds,
    'uniqueEpisodes': uniqueEpisodes,
    'longestStreak': longestStreak,
    'currentStreak': currentStreak,
    if (lastWatchDay != null) 'lastWatchDay': lastWatchDay!.toIso8601String(),
    'animeSeconds': <String, Object?>{
      for (final MapEntry<String, AnimeWatchTime> entry in animeSeconds.entries)
        entry.key: entry.value.toJson(),
    },
    'genreSeconds': genreSeconds,
    'hourSeconds': hourSeconds,
    'backfilled': backfilled,
  };

  static WatchStatsTotals fromJson(Map<String, Object?> json) {
    final Map<String, AnimeWatchTime> anime = <String, AnimeWatchTime>{};
    final Object? rawAnime = json['animeSeconds'];
    if (rawAnime is Map) {
      for (final MapEntry<Object?, Object?> entry in rawAnime.entries) {
        if (entry.value is Map) {
          anime[entry.key.toString()] = AnimeWatchTime.fromJson(
            (entry.value as Map).cast<String, Object?>(),
          );
        }
      }
    }
    final Map<String, int> genres = <String, int>{};
    final Object? rawGenres = json['genreSeconds'];
    if (rawGenres is Map) {
      for (final MapEntry<Object?, Object?> entry in rawGenres.entries) {
        genres[entry.key.toString()] = (entry.value as num?)?.toInt() ?? 0;
      }
    }
    final List<int> hours = <int>[
      for (int i = 0; i < 24; i++)
        ((json['hourSeconds'] as List?)?.elementAtOrNull(i) as num?)?.toInt() ??
            0,
    ];
    return WatchStatsTotals(
      totalWatchedSeconds: (json['totalWatchedSeconds'] as num?)?.toInt() ?? 0,
      uniqueEpisodes: (json['uniqueEpisodes'] as num?)?.toInt() ?? 0,
      longestStreak: (json['longestStreak'] as num?)?.toInt() ?? 0,
      currentStreak: (json['currentStreak'] as num?)?.toInt() ?? 0,
      lastWatchDay: json['lastWatchDay'] is String
          ? DateTime.tryParse(json['lastWatchDay'] as String)
          : null,
      animeSeconds: anime,
      genreSeconds: genres,
      hourSeconds: hours,
      backfilled: json['backfilled'] == true,
    );
  }
}

extension _ListExt<T> on List<T> {
  T? elementAtOrNull(int index) {
    if (index < 0 || index >= length) return null;
    return this[index];
  }
}
