import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/features/library/domain/library_section.dart';
import 'package:flutter/foundation.dart';

Map<String, Object?> _asMap(Object? value) => value is Map
    ? value.map<String, Object?>(
        (Object? key, Object? value) =>
            MapEntry<String, Object?>(key.toString(), value),
      )
    : const <String, Object?>{};

DateTime? _parseDate(Object? value) {
  if (value is String) return DateTime.tryParse(value);
  if (value == null) return null;
  // Firestore Timestamp (or anything exposing toDate()).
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

/// One title saved in the library: a full snapshot, so the shelf keeps
/// working without a network request.
@immutable
class LibraryEntry {
  const LibraryEntry({
    required this.animeRef,
    required this.snapshot,
    required this.section,
    required this.addedAt,
    required this.updatedAt,
  });

  final AnimeRef animeRef;
  final AnimeSummary snapshot;
  final LibrarySection section;
  final DateTime addedAt;
  final DateTime updatedAt;

  LibraryEntry copyWith({
    AnimeSummary? snapshot,
    LibrarySection? section,
    DateTime? updatedAt,
  }) {
    return LibraryEntry(
      animeRef: animeRef,
      snapshot: snapshot ?? this.snapshot,
      section: section ?? this.section,
      addedAt: addedAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'animeRef': animeRef.toJson(),
    'snapshot': snapshot.toJson(),
    'section': section.name,
    'addedAt': addedAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  static LibraryEntry fromJson(Map<String, Object?> json) => LibraryEntry(
    animeRef: AnimeRef.fromJson(_asMap(json['animeRef'])),
    snapshot: AnimeSummary.fromJson(_asMap(json['snapshot'])),
    section: LibrarySection.values.firstWhere(
      (LibrarySection section) => section.name == json['section'],
      orElse: () => LibrarySection.later,
    ),
    addedAt: _parseDate(json['addedAt']) ?? DateTime.now(),
    updatedAt: _parseDate(json['updatedAt']) ?? DateTime.now(),
  );

  @override
  bool operator ==(Object other) =>
      other is LibraryEntry &&
      other.animeRef == animeRef &&
      other.snapshot == snapshot &&
      other.section == section &&
      other.addedAt == addedAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode =>
      Object.hash(animeRef, snapshot, section, addedAt, updatedAt);
}
