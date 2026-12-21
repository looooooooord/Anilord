import 'dart:convert';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/player/domain/player_preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The player choices remembered for one anime: speed, picture fit and the
/// subtitle track the viewer picked.
@immutable
class PlayerAnimeOptions {
  const PlayerAnimeOptions({
    this.speed,
    this.fit,
    this.subtitleLanguage,
  });

  final double? speed;
  final PlayerFit? fit;
  final String? subtitleLanguage;

  PlayerAnimeOptions copyWith({
    double? speed,
    PlayerFit? fit,
    String? subtitleLanguage,
    bool clearSubtitle = false,
  }) => PlayerAnimeOptions(
    speed: speed ?? this.speed,
    fit: fit ?? this.fit,
    subtitleLanguage: clearSubtitle
        ? null
        : (subtitleLanguage ?? this.subtitleLanguage),
  );

  Map<String, Object?> toJson() => <String, Object?>{
    if (speed != null) 'speed': speed,
    if (fit != null) 'fit': fit!.name,
    if (subtitleLanguage != null) 'subtitle': subtitleLanguage,
  };

  static PlayerAnimeOptions fromJson(Map<String, Object?> json) {
    final Object? fitName = json['fit'];
    PlayerFit? fit;
    if (fitName is String) {
      for (final PlayerFit item in PlayerFit.values) {
        if (item.name == fitName) fit = item;
      }
    }
    return PlayerAnimeOptions(
      speed: (json['speed'] as num?)?.toDouble(),
      fit: fit,
      subtitleLanguage: json['subtitle'] as String?,
    );
  }
}

class PlayerAnimeOptionsController
    extends Notifier<Map<String, PlayerAnimeOptions>> {
  @override
  Map<String, PlayerAnimeOptions> build() {
    try {
      final String? raw = ref
          .read(sharedPreferencesProvider)
          .getString(StorageKeys.playerAnimeOptions);
      if (raw == null) return <String, PlayerAnimeOptions>{};
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map) {
        final Map<String, PlayerAnimeOptions> parsed =
            <String, PlayerAnimeOptions>{};
        for (final MapEntry<Object?, Object?> entry in decoded.entries) {
          if (entry.value is Map) {
            parsed[entry.key.toString()] = PlayerAnimeOptions.fromJson(
              (entry.value as Map).cast<String, Object?>(),
            );
          }
        }
        return parsed;
      }
    } on Object {
      // Old or broken options fall back to the defaults.
    }
    return <String, PlayerAnimeOptions>{};
  }

  PlayerAnimeOptions optionsFor(AnimeRef anime) =>
      state[anime.opaque] ?? const PlayerAnimeOptions();

  Future<void> save(AnimeRef anime, PlayerAnimeOptions options) async {
    final Map<String, PlayerAnimeOptions> next =
        Map<String, PlayerAnimeOptions>.from(state)..[anime.opaque] = options;
    state = next;
    try {
      await ref
          .read(sharedPreferencesProvider)
          .setString(
            StorageKeys.playerAnimeOptions,
            jsonEncode(<String, Object?>{
              for (final MapEntry<String, PlayerAnimeOptions> entry
                  in next.entries)
                entry.key: entry.value.toJson(),
            }),
          );
    } on Object {
      // The session keeps the choice in memory.
    }
  }
}

final playerAnimeOptionsProvider =
    NotifierProvider<
      PlayerAnimeOptionsController,
      Map<String, PlayerAnimeOptions>
    >(PlayerAnimeOptionsController.new);
