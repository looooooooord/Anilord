import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/utils/preferences.dart';

/// Every setting the player reads, edited from the player's own panel and from
/// the settings screen.
@immutable
class PlayerPreferences {
  const PlayerPreferences({
    this.quality,
    this.speed = 1,
    this.seekSeconds = 10,
    this.autoPlayNext = true,
    this.skipIntro = true,
    this.resume = true,
    this.autoPip = true,
    this.subtitleSize = 1,
    this.subtitleColor = 0xFFFFFFFF,
    this.subtitleBackground = 1,
    this.gestures = true,
    this.titleCard = true,
    this.nightFilter = 0,
    this.smartServer = true,
    this.autoQuality = true,
  });

  /// Preferred quality, `null` for the highest available.
  final String? quality;
  final double speed;
  final int seekSeconds;
  final bool autoPlayNext;
  final bool skipIntro;
  final bool resume;
  final bool autoPip;

  /// Subtitle size step: 0 small, 1 medium, 2 large.
  final int subtitleSize;
  final int subtitleColor;

  /// Subtitle background: 0 none, 1 semi-transparent, 2 solid.
  final int subtitleBackground;
  final bool gestures;

  /// The episode title card at the start of an episode. Synced.
  final bool titleCard;

  /// The warm night filter strength, 0–100. Device-level, never synced.
  final int nightFilter;

  /// Rank the episode's servers by what this device learned about them.
  final bool smartServer;

  /// Pick and adapt the rendition from the measured throughput.
  final bool autoQuality;

  double get subtitleFontSize => switch (subtitleSize) {
    0 => 22,
    2 => 38,
    _ => 30,
  };

  double get subtitleBackdropAlpha => switch (subtitleBackground) {
    0 => 0,
    2 => 0.86,
    _ => 0.55,
  };

  PlayerPreferences copyWith({
    String? quality,
    double? speed,
    int? seekSeconds,
    bool? autoPlayNext,
    bool? skipIntro,
    bool? resume,
    bool? autoPip,
    int? subtitleSize,
    int? subtitleColor,
    int? subtitleBackground,
    bool? gestures,
    bool? titleCard,
    int? nightFilter,
    bool? smartServer,
    bool? autoQuality,
  }) {
    return PlayerPreferences(
      quality: quality ?? this.quality,
      speed: speed ?? this.speed,
      seekSeconds: seekSeconds ?? this.seekSeconds,
      autoPlayNext: autoPlayNext ?? this.autoPlayNext,
      skipIntro: skipIntro ?? this.skipIntro,
      resume: resume ?? this.resume,
      autoPip: autoPip ?? this.autoPip,
      subtitleSize: subtitleSize ?? this.subtitleSize,
      subtitleColor: subtitleColor ?? this.subtitleColor,
      subtitleBackground: subtitleBackground ?? this.subtitleBackground,
      gestures: gestures ?? this.gestures,
      titleCard: titleCard ?? this.titleCard,
      nightFilter: nightFilter ?? this.nightFilter,
      smartServer: smartServer ?? this.smartServer,
      autoQuality: autoQuality ?? this.autoQuality,
    );
  }

  /// Stores the highest available quality as no preference at all.
  PlayerPreferences withQuality(String? quality) => PlayerPreferences(
    quality: quality,
    speed: speed,
    seekSeconds: seekSeconds,
    autoPlayNext: autoPlayNext,
    skipIntro: skipIntro,
    resume: resume,
    autoPip: autoPip,
    subtitleSize: subtitleSize,
    subtitleColor: subtitleColor,
    subtitleBackground: subtitleBackground,
    gestures: gestures,
    titleCard: titleCard,
    nightFilter: nightFilter,
    smartServer: smartServer,
    autoQuality: autoQuality,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'quality': quality,
    'speed': speed,
    'seekSeconds': seekSeconds,
    'autoPlayNext': autoPlayNext,
    'skipIntro': skipIntro,
    'resume': resume,
    'autoPip': autoPip,
    'subtitleSize': subtitleSize,
    'subtitleColor': subtitleColor,
    'subtitleBackground': subtitleBackground,
    'gestures': gestures,
    'titleCard': titleCard,
    'nightFilter': nightFilter,
    'smartServer': smartServer,
    'autoQuality': autoQuality,
  };

  static PlayerPreferences fromJson(Map<String, Object?> json) {
    final Object? background = json['subtitleBackground'];
    return PlayerPreferences(
      quality: json['quality'] as String?,
      speed: (json['speed'] as num?)?.toDouble() ?? 1,
      seekSeconds: (json['seekSeconds'] as num?)?.toInt() ?? 10,
      autoPlayNext: json['autoPlayNext'] as bool? ?? true,
      skipIntro: json['skipIntro'] as bool? ?? true,
      resume: json['resume'] as bool? ?? true,
      autoPip: json['autoPip'] as bool? ?? true,
      subtitleSize: (json['subtitleSize'] as num?)?.toInt() ?? 1,
      subtitleColor: (json['subtitleColor'] as num?)?.toInt() ?? 0xFFFFFFFF,
      // Older sessions stored the background as a simple on/off switch.
      subtitleBackground: background is bool
          ? (background ? 1 : 0)
          : (background as num?)?.toInt() ?? 1,
      gestures: json['gestures'] as bool? ?? true,
      titleCard: json['titleCard'] as bool? ?? true,
      nightFilter: (json['nightFilter'] as num?)?.toInt() ?? 0,
      smartServer: json['smartServer'] as bool? ?? true,
      autoQuality: json['autoQuality'] as bool? ?? true,
    );
  }
}

class PlayerPreferencesController extends Notifier<PlayerPreferences> {
  @override
  PlayerPreferences build() {
    final String? raw = ref
        .read(sharedPreferencesProvider)
        .getString(StorageKeys.playerPreferences);
    if (raw == null) return const PlayerPreferences();
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map) {
        return PlayerPreferences.fromJson(<String, Object?>{
          for (final MapEntry<Object?, Object?> entry in decoded.entries)
            entry.key.toString(): entry.value,
        });
      }
    } on Object {
      // Fall back to the defaults.
    }
    return const PlayerPreferences();
  }

  Future<void> update(PlayerPreferences preferences) async {
    state = preferences;
    await ref
        .read(sharedPreferencesProvider)
        .setString(
          StorageKeys.playerPreferences,
          jsonEncode(preferences.toJson()),
        );
  }
}

final playerPreferencesProvider =
    NotifierProvider<PlayerPreferencesController, PlayerPreferences>(
      PlayerPreferencesController.new,
    );

/// The window after the episode starts in which the intro may be skipped.
const Duration skipIntroWindow = Duration(seconds: 10);

/// Whether the skip-intro pill belongs on screen right now.
///
/// It is an offer for the opening seconds only: a viewer who is a minute in is
/// watching the episode, not its intro, so the pill stays away even when the
/// setting is on.
bool shouldOfferSkipIntro({
  required bool enabled,
  required bool isMovie,
  required bool used,
  required Duration position,
}) =>
    enabled && !isMovie && !used && position < skipIntroWindow;
