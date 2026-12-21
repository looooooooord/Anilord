import 'dart:convert';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'package:anilord/features/player/domain/playback_rules.dart'
    show shouldOfferSkipIntro, skipIntroWindow;

/// The picture fit choices in the settings sheet and the aspect tool.
enum PlayerFit {
  contain,
  cover,
  stretch,
  ratio16x9,
  ratio4x3;

  static PlayerFit fromName(String? name) => values.firstWhere(
    (PlayerFit fit) => fit.name == name,
    orElse: () => PlayerFit.contain,
  );

  PlayerFit get next => switch (this) {
    PlayerFit.contain => PlayerFit.cover,
    PlayerFit.cover => PlayerFit.stretch,
    PlayerFit.stretch => PlayerFit.ratio16x9,
    PlayerFit.ratio16x9 => PlayerFit.ratio4x3,
    PlayerFit.ratio4x3 => PlayerFit.contain,
  };
}

/// Every setting the player reads, edited from the player's own sheet and from
/// the settings screen.
@immutable
class PlayerPreferences {
  const PlayerPreferences({
    this.quality,
    this.fallbackQuality,
    this.autoQuality = false,
    this.speed = 1,
    this.seekSeconds = 10,
    this.autoPlayNext = true,
    this.skipIntro = true,
    this.skipOutro = true,
    this.resume = true,
    this.autoPip = true,
    this.subtitleSize = 1,
    this.subtitleColor = 0xFFFFFFFF,
    this.subtitleBackground = 1,
    this.gestures = true,
    this.doubleTapSeek = true,
    this.verticalGestures = true,
    this.longPressBoost = true,
    this.pinchZoom = true,
    this.loudnessNormalize = false,
    this.dialogueBoost = false,
    this.backgroundAudio = false,
    this.nightWarmth = 0,
  });

  /// Preferred quality, `null` for the highest available.
  final String? quality;

  /// Quality used when the preferred one is not published.
  final String? fallbackQuality;

  /// Smart auto quality: adapts to the measured network rate.
  final bool autoQuality;
  final double speed;
  final int seekSeconds;
  final bool autoPlayNext;
  final bool skipIntro;
  final bool skipOutro;
  final bool resume;
  final bool autoPip;

  /// Subtitle size step: 0 small, 1 medium, 2 large.
  final int subtitleSize;
  final int subtitleColor;

  /// Subtitle background: 0 none, 1 semi-transparent, 2 solid.
  final int subtitleBackground;

  /// Master switch for gestures.
  final bool gestures;
  final bool doubleTapSeek;
  final bool verticalGestures;
  final bool longPressBoost;
  final bool pinchZoom;
  final bool loudnessNormalize;
  final bool dialogueBoost;

  /// Deliberate audio-only continuation when the app goes to background.
  final bool backgroundAudio;

  /// Warm night filter strength: 0 off, 1 strongest.
  final double nightWarmth;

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
    String? fallbackQuality,
    bool? autoQuality,
    double? speed,
    int? seekSeconds,
    bool? autoPlayNext,
    bool? skipIntro,
    bool? skipOutro,
    bool? resume,
    bool? autoPip,
    int? subtitleSize,
    int? subtitleColor,
    int? subtitleBackground,
    bool? gestures,
    bool? doubleTapSeek,
    bool? verticalGestures,
    bool? longPressBoost,
    bool? pinchZoom,
    bool? loudnessNormalize,
    bool? dialogueBoost,
    bool? backgroundAudio,
    double? nightWarmth,
  }) {
    return PlayerPreferences(
      quality: quality ?? this.quality,
      fallbackQuality: fallbackQuality ?? this.fallbackQuality,
      autoQuality: autoQuality ?? this.autoQuality,
      speed: speed ?? this.speed,
      seekSeconds: seekSeconds ?? this.seekSeconds,
      autoPlayNext: autoPlayNext ?? this.autoPlayNext,
      skipIntro: skipIntro ?? this.skipIntro,
      skipOutro: skipOutro ?? this.skipOutro,
      resume: resume ?? this.resume,
      autoPip: autoPip ?? this.autoPip,
      subtitleSize: subtitleSize ?? this.subtitleSize,
      subtitleColor: subtitleColor ?? this.subtitleColor,
      subtitleBackground: subtitleBackground ?? this.subtitleBackground,
      gestures: gestures ?? this.gestures,
      doubleTapSeek: doubleTapSeek ?? this.doubleTapSeek,
      verticalGestures: verticalGestures ?? this.verticalGestures,
      longPressBoost: longPressBoost ?? this.longPressBoost,
      pinchZoom: pinchZoom ?? this.pinchZoom,
      loudnessNormalize: loudnessNormalize ?? this.loudnessNormalize,
      dialogueBoost: dialogueBoost ?? this.dialogueBoost,
      backgroundAudio: backgroundAudio ?? this.backgroundAudio,
      nightWarmth: nightWarmth ?? this.nightWarmth,
    );
  }

  /// Stores a quality choice, keeping `null` for the highest available.
  PlayerPreferences withQuality(String? quality) =>
      copyWith(quality: quality);

  PlayerPreferences withFallbackQuality(String? quality) =>
      copyWith(fallbackQuality: quality);

  Map<String, Object?> toJson() => <String, Object?>{
    'quality': quality,
    'fallbackQuality': fallbackQuality,
    'autoQuality': autoQuality,
    'speed': speed,
    'seekSeconds': seekSeconds,
    'autoPlayNext': autoPlayNext,
    'skipIntro': skipIntro,
    'skipOutro': skipOutro,
    'resume': resume,
    'autoPip': autoPip,
    'subtitleSize': subtitleSize,
    'subtitleColor': subtitleColor,
    'subtitleBackground': subtitleBackground,
    'gestures': gestures,
    'doubleTapSeek': doubleTapSeek,
    'verticalGestures': verticalGestures,
    'longPressBoost': longPressBoost,
    'pinchZoom': pinchZoom,
    'loudnessNormalize': loudnessNormalize,
    'dialogueBoost': dialogueBoost,
    'backgroundAudio': backgroundAudio,
    'nightWarmth': nightWarmth,
  };

  static PlayerPreferences fromJson(Map<String, Object?> json) {
    final Object? background = json['subtitleBackground'];
    return PlayerPreferences(
      quality: json['quality'] as String?,
      fallbackQuality: json['fallbackQuality'] as String?,
      autoQuality: json['autoQuality'] as bool? ?? false,
      speed: (json['speed'] as num?)?.toDouble() ?? 1,
      seekSeconds: (json['seekSeconds'] as num?)?.toInt() ?? 10,
      autoPlayNext: json['autoPlayNext'] as bool? ?? true,
      skipIntro: json['skipIntro'] as bool? ?? true,
      skipOutro: json['skipOutro'] as bool? ?? true,
      resume: json['resume'] as bool? ?? true,
      autoPip: json['autoPip'] as bool? ?? true,
      subtitleSize: (json['subtitleSize'] as num?)?.toInt() ?? 1,
      subtitleColor: (json['subtitleColor'] as num?)?.toInt() ?? 0xFFFFFFFF,
      // Older sessions stored the background as a simple on/off switch.
      subtitleBackground: background is bool
          ? (background ? 1 : 0)
          : (background as num?)?.toInt() ?? 1,
      gestures: json['gestures'] as bool? ?? true,
      doubleTapSeek: json['doubleTapSeek'] as bool? ?? true,
      verticalGestures: json['verticalGestures'] as bool? ?? true,
      longPressBoost: json['longPressBoost'] as bool? ?? true,
      pinchZoom: json['pinchZoom'] as bool? ?? true,
      loudnessNormalize: json['loudnessNormalize'] as bool? ?? false,
      dialogueBoost: json['dialogueBoost'] as bool? ?? false,
      backgroundAudio: json['backgroundAudio'] as bool? ?? false,
      nightWarmth: ((json['nightWarmth'] as num?)?.toDouble() ?? 0).clamp(
        0.0,
        1.0,
      ),
    );
  }
}

class PlayerPreferencesController extends Notifier<PlayerPreferences> {
  @override
  PlayerPreferences build() {
    try {
      final String? raw = ref
          .read(sharedPreferencesProvider)
          .getString(StorageKeys.playerPreferences);
      if (raw == null) return const PlayerPreferences();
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
    try {
      await ref
          .read(sharedPreferencesProvider)
          .setString(
            StorageKeys.playerPreferences,
            jsonEncode(preferences.toJson()),
          );
    } on Object {
      // The session keeps the choice in memory.
    }
  }
}

final playerPreferencesProvider =
    NotifierProvider<PlayerPreferencesController, PlayerPreferences>(
      PlayerPreferencesController.new,
    );
