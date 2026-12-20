import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/support/arabic_text.dart';
import 'package:flutter/foundation.dart';

/// Which filters a source applies itself, without client-side work.
@immutable
class FilterCapabilities {
  const FilterCapabilities({
    this.genres = false,
    this.status = false,
    this.type = false,
    this.years = false,
    this.sort = false,
  });

  /// A source that only returns pages and applies nothing itself.
  const FilterCapabilities.none()
    : genres = false,
      status = false,
      type = false,
      years = false,
      sort = false;

  final bool genres;
  final bool status;
  final bool type;
  final bool years;
  final bool sort;
}

/// The filters one query carries.
@immutable
class AnimeFilters {
  const AnimeFilters({
    this.genres = const <String>[],
    this.status,
    this.type,
    this.yearFrom,
    this.yearTo,
    this.sort = AnimeSort.newest,
  });

  final List<String> genres;
  final AnimeStatus? status;
  final AnimeType? type;
  final int? yearFrom;
  final int? yearTo;
  final AnimeSort sort;

  /// Whether the filters narrow anything at all.
  bool get isActive =>
      genres.isNotEmpty ||
      status != null ||
      type != null ||
      yearFrom != null ||
      yearTo != null;

  AnimeFilters copyWith({
    List<String>? genres,
    AnimeStatus? status,
    AnimeType? type,
    int? yearFrom,
    int? yearTo,
    AnimeSort? sort,
    bool clearStatus = false,
    bool clearType = false,
    bool clearYears = false,
  }) {
    return AnimeFilters(
      genres: genres ?? this.genres,
      status: clearStatus ? null : (status ?? this.status),
      type: clearType ? null : (type ?? this.type),
      yearFrom: clearYears ? null : (yearFrom ?? this.yearFrom),
      yearTo: clearYears ? null : (yearTo ?? this.yearTo),
      sort: sort ?? this.sort,
    );
  }

  /// Whether [anime] passes the filters that [source] does not apply itself.
  bool matches(AnimeSummary anime, FilterCapabilities source) {
    if (genres.isNotEmpty && !source.genres) {
      final wanted = genres.map(normalizeArabicText).toSet();
      final found = anime.genres.map(normalizeArabicText).toSet();
      if (wanted.intersection(found).isEmpty) return false;
    }
    if (status != null && !source.status && anime.status != status) {
      return false;
    }
    if (type != null && !source.type && anime.type != type) {
      return false;
    }
    final year = anime.year;
    if (!source.years && (yearFrom != null || yearTo != null)) {
      if (year == null) return false;
      if (yearFrom != null && year < yearFrom!) return false;
      if (yearTo != null && year > yearTo!) return false;
    }
    return true;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'genres': genres,
    'status': status?.toJson(),
    'type': type?.toJson(),
    'yearFrom': yearFrom,
    'yearTo': yearTo,
    'sort': sort.name,
  };

  static AnimeFilters fromJson(Map<String, Object?> json) => AnimeFilters(
    genres: <String>[
      for (final genre in (json['genres'] as List? ?? const <Object?>[]))
        if (genre != null) genre.toString(),
    ],
    status: json['status'] == null
        ? null
        : AnimeStatus.fromJson(json['status']),
    type: json['type'] == null ? null : AnimeType.fromJson(json['type']),
    yearFrom: (json['yearFrom'] as num?)?.toInt(),
    yearTo: (json['yearTo'] as num?)?.toInt(),
    sort: AnimeSort.values.firstWhere(
      (sort) => sort.name == json['sort'],
      orElse: () => AnimeSort.newest,
    ),
  );

  @override
  bool operator ==(Object other) =>
      other is AnimeFilters &&
      listEquals(other.genres, genres) &&
      other.status == status &&
      other.type == type &&
      other.yearFrom == yearFrom &&
      other.yearTo == yearTo &&
      other.sort == sort;

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(genres), status, type, yearFrom, yearTo, sort);
}
