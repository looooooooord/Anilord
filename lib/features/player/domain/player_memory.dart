import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/session/session_providers.dart';
import 'package:anilord/core/session/session_scope.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/utils/preferences.dart';

/// What one anime remembers about how it was last watched.
///
/// This lives on the device, belongs to the signed-in account and never
/// leaves it: a work opened again picks up its own frame, speed and subtitle
/// instead of the global defaults.
@immutable
class PlayerMemory {
  const PlayerMemory({
    this.fit,
    this.speed,
    this.subtitleLanguage,
    this.subtitleOff = false,
  });

  /// The frame the work was last watched in; null means it was never changed.
  final BoxFit? fit;

  /// The speed chosen for this work specifically.
  final double? speed;

  /// The subtitle language that was on, when one was.
  final String? subtitleLanguage;

  /// Whether the viewer turned subtitles off for this work.
  final bool subtitleOff;

  bool get isEmpty =>
      fit == null && speed == null && subtitleLanguage == null && !subtitleOff;

  /// Whether a subtitle choice was made here, on or off.
  bool get hasSubtitleChoice => subtitleOff || subtitleLanguage != null;

  Map<String, Object?> toJson() => <String, Object?>{
    'fit': fit?.name,
    'speed': speed,
    'subtitleLanguage': subtitleLanguage,
    'subtitleOff': subtitleOff,
  };

  static PlayerMemory fromJson(Map<String, Object?> json) {
    final Object? rawFit = json['fit'];
    BoxFit? fit;
    if (rawFit is String) {
      for (final BoxFit value in BoxFit.values) {
        if (value.name == rawFit) fit = value;
      }
    }
    return PlayerMemory(
      fit: fit,
      speed: (json['speed'] as num?)?.toDouble(),
      subtitleLanguage: json['subtitleLanguage'] as String?,
      subtitleOff: json['subtitleOff'] as bool? ?? false,
    );
  }

  PlayerMemory withFit(BoxFit value) => PlayerMemory(
    fit: value,
    speed: speed,
    subtitleLanguage: subtitleLanguage,
    subtitleOff: subtitleOff,
  );

  PlayerMemory withSpeed(double value) => PlayerMemory(
    fit: fit,
    speed: value,
    subtitleLanguage: subtitleLanguage,
    subtitleOff: subtitleOff,
  );

  PlayerMemory withSubtitle(String? language) => PlayerMemory(
    fit: fit,
    speed: speed,
    subtitleLanguage: language,
    subtitleOff: language == null,
  );
}

/// The per-anime memory of one account, stored in shared preferences so the
/// account purge wipes it with everything else the account left behind.
class PlayerMemoryRepository {
  PlayerMemoryRepository(this._preferences, this._scope);

  final SharedPreferences _preferences;
  final SessionScope _scope;

  String keyOf(AnimeRef ref) =>
      '${StorageKeys.playerMemory}.${_scope.id}.${ref.opaque}';

  PlayerMemory read(AnimeRef ref) {
    final String? raw = _preferences.getString(keyOf(ref));
    if (raw == null) return const PlayerMemory();
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map) {
        return PlayerMemory.fromJson(<String, Object?>{
          for (final MapEntry<Object?, Object?> entry in decoded.entries)
            entry.key.toString(): entry.value,
        });
      }
    } on Object {
      // A damaged record is the same as no record.
    }
    return const PlayerMemory();
  }

  Future<void> write(AnimeRef ref, PlayerMemory memory) async {
    final String key = keyOf(ref);
    if (memory.isEmpty) {
      await _preferences.remove(key);
      return;
    }
    await _preferences.setString(key, jsonEncode(memory.toJson()));
  }

  Future<void> clear(AnimeRef ref) => _preferences.remove(keyOf(ref));
}

final playerMemoryProvider = Provider<PlayerMemoryRepository>((Ref ref) {
  return PlayerMemoryRepository(
    ref.watch(sharedPreferencesProvider),
    ref.watch(sessionScopeProvider),
  );
});
