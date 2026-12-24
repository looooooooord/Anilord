import 'dart:convert';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/sources/config/source_config.dart';
import 'package:anilord/core/sources/config/source_config_provider.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the reader chose to watch. Each choice is backed by one catalogue;
/// the mapping never leaves this file.
enum ContentKind {
  anime(sourceId: 'catalogue'),
  dubbed(sourceId: 'cartoon-sp');

  const ContentKind({required this.sourceId});

  final String sourceId;
}

/// The catalogue ids the app still ships. Records saved with any other id
/// stay in the user's data, but are shown as no longer available.
const Set<String> kAvailableSourceIds = <String>{'catalogue', 'cartoon-sp'};

bool isAvailableSourceId(String? sourceId) =>
    sourceId != null && kAvailableSourceIds.contains(sourceId);

/// The chosen content kinds, at least one.
@immutable
class ContentPreferences {
  const ContentPreferences({required this.kinds});

  const ContentPreferences.all()
    : kinds = const <ContentKind>{ContentKind.anime, ContentKind.dubbed};

  final Set<ContentKind> kinds;

  Set<String> get sourceIds => <String>{
    for (final ContentKind kind in kinds) kind.sourceId,
  };

  bool get isEmpty => kinds.isEmpty;

  ContentPreferences copyWith({Set<ContentKind>? kinds}) =>
      ContentPreferences(kinds: kinds ?? this.kinds);

  List<String> toJson() => <String>[
    for (final ContentKind kind in kinds) kind.name,
  ];

  /// Reads the stored content choice; a missing, corrupt or legacy value
  /// (including a removed option or a future unknown option) means «الكل».
  static ContentPreferences fromStored(String? raw) {
    if (raw == null || raw.isEmpty) return const ContentPreferences.all();
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is List) return ContentPreferences.fromJson(decoded);
    } on Object {
      // The default keeps every available catalogue on.
    }
    return const ContentPreferences.all();
  }

  /// Valid names keep their choice. Any empty, removed or unknown value maps
  /// safely to «الكل» instead of crashing or showing an empty app.
  static ContentPreferences fromJson(List<Object?> names) {
    if (names.isEmpty) return const ContentPreferences.all();
    final Set<ContentKind> kinds = <ContentKind>{};
    for (final Object? name in names) {
      ContentKind? match;
      if (name is String) {
        for (final ContentKind kind in ContentKind.values) {
          if (kind.name == name) {
            match = kind;
            break;
          }
        }
      }
      if (match == null) return const ContentPreferences.all();
      kinds.add(match);
    }
    return kinds.isEmpty
        ? const ContentPreferences.all()
        : ContentPreferences(kinds: kinds);
  }
}

final contentPreferencesProvider =
    NotifierProvider<ContentPreferencesController, ContentPreferences>(
      ContentPreferencesController.new,
    );

class ContentPreferencesController extends Notifier<ContentPreferences> {
  @override
  ContentPreferences build() {
    final SharedPreferences preferences = ref.read(sharedPreferencesProvider);
    return ContentPreferences.fromStored(
      preferences.getString(StorageKeys.contentKinds),
    );
  }

  Future<void> toggle(ContentKind kind) async {
    final Set<ContentKind> next = <ContentKind>{...state.kinds};
    if (!next.remove(kind)) next.add(kind);
    await select(next);
  }

  Future<void> select(Set<ContentKind> kinds) async {
    if (kinds.isEmpty) return;
    state = state.copyWith(kinds: kinds);
    await ref
        .read(sharedPreferencesProvider)
        .setString(StorageKeys.contentKinds, jsonEncode(state.toJson()));
  }
}

/// The remote configuration narrowed by the content choice: an excluded
/// catalogue is disabled, so it is never constructed and never requested.
final effectiveSourceConfigProvider = Provider<SourceConfig>((ref) {
  final SourceConfig config = ref.watch(sourceConfigProvider);
  final ContentPreferences preferences = ref.watch(contentPreferencesProvider);
  return applyContentPreferences(config, preferences);
});

/// Narrows [config] to the catalogues allowed by [preferences]. A catalogue
/// outside the choice is disabled, so it is never built and never called.
/// Shared with the background notification check so it obeys the same choice.
SourceConfig applyContentPreferences(
  SourceConfig config,
  ContentPreferences preferences,
) {
  final Set<String> allowed = preferences.sourceIds;
  return SourceConfig(
    version: config.version,
    minAppVersion: config.minAppVersion,
    latestAppVersion: config.latestAppVersion,
    releaseUrl: config.releaseUrl,
    sources: <String, SourceOverride>{
      for (final MapEntry<String, SourceOverride> entry
          in config.sources.entries)
        entry.key: allowed.contains(entry.key)
            ? entry.value
            : SourceOverride(
                enabled: false,
                baseUrl: entry.value.baseUrl,
                mirrors: entry.value.mirrors,
                headers: entry.value.headers,
                userAgent: entry.value.userAgent,
              ),
    },
  );
}

/// The catalogue ids content from the library or history may come from.
final visibleSourceIdsProvider = Provider<Set<String>>(
  (ref) => ref.watch(contentPreferencesProvider).sourceIds,
);
