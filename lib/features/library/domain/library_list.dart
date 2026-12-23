/// A user-created collection of works. A work keeps its status section and
/// can belong to several lists.
class LibraryList {
  const LibraryList({
    required this.id,
    required this.name,
    required this.animeRefs,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final List<String> animeRefs;
  final DateTime updatedAt;

  LibraryList copyWith({
    String? name,
    List<String>? animeRefs,
    DateTime? updatedAt,
  }) =>
      LibraryList(
        id: id,
        name: name ?? this.name,
        animeRefs: animeRefs ?? this.animeRefs,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'items': animeRefs,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  static LibraryList fromJson(Map<String, Object?> json) {
    final List<String> items = <String>[
      for (final Object? item in (json['items'] as List? ?? const <Object?>[]))
        if (item is String) item,
    ];
    return LibraryList(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      animeRefs: items,
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '')?.toUtc() ??
              DateTime.now().toUtc(),
    );
  }
}

/// Named limits kept in one place for later feature gating.
class LibraryListLimits {
  const LibraryListLimits();

  static const int maxLists = 20;
  static const int maxWorksPerList = 500;
  static const int maxNameLength = 40;
}
