import 'dart:convert';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the notification worker is allowed to deliver, and when.
@immutable
class NotificationPreferences {
  const NotificationPreferences({
    this.newEpisodes = true,
    this.libraryAlerts = true,
    this.quietHours = false,
    this.quietFromMinutes = 0,
    this.quietToMinutes = 8 * 60,
  });

  final bool newEpisodes;
  final bool libraryAlerts;

  /// Suppresses delivery between [quietFromMinutes] and [quietToMinutes].
  final bool quietHours;
  final int quietFromMinutes;
  final int quietToMinutes;

  bool get anyEnabled => newEpisodes || libraryAlerts;

  /// Whether [time] falls inside the quiet window. An empty window (same start
  /// and end) never suppresses anything.
  bool isQuietAt(DateTime time) {
    if (!quietHours || quietFromMinutes == quietToMinutes) return false;
    final int minutes = time.hour * 60 + time.minute;
    if (quietFromMinutes < quietToMinutes) {
      return minutes >= quietFromMinutes && minutes < quietToMinutes;
    }
    return minutes >= quietFromMinutes || minutes < quietToMinutes;
  }

  /// How long until the quiet window ends, from [now].
  Duration quietRemaining(DateTime now) {
    final int minutes = now.hour * 60 + now.minute;
    var delta = quietToMinutes - minutes;
    if (delta <= 0) delta += 24 * 60;
    return Duration(minutes: delta);
  }

  NotificationPreferences copyWith({
    bool? newEpisodes,
    bool? libraryAlerts,
    bool? quietHours,
    int? quietFromMinutes,
    int? quietToMinutes,
  }) {
    return NotificationPreferences(
      newEpisodes: newEpisodes ?? this.newEpisodes,
      libraryAlerts: libraryAlerts ?? this.libraryAlerts,
      quietHours: quietHours ?? this.quietHours,
      quietFromMinutes: quietFromMinutes ?? this.quietFromMinutes,
      quietToMinutes: quietToMinutes ?? this.quietToMinutes,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'newEpisodes': newEpisodes,
    'libraryAlerts': libraryAlerts,
    'quietHours': quietHours,
    'quietFromMinutes': quietFromMinutes,
    'quietToMinutes': quietToMinutes,
  };

  static NotificationPreferences fromJson(Map<String, Object?> json) {
    return NotificationPreferences(
      newEpisodes: json['newEpisodes'] as bool? ?? true,
      libraryAlerts: json['libraryAlerts'] as bool? ?? true,
      quietHours: json['quietHours'] as bool? ?? false,
      quietFromMinutes: (json['quietFromMinutes'] as num?)?.toInt() ?? 0,
      quietToMinutes: (json['quietToMinutes'] as num?)?.toInt() ?? 8 * 60,
    );
  }

  static NotificationPreferences load(SharedPreferences preferences) {
    final String? raw = preferences.getString(
      StorageKeys.notificationPreferences,
    );
    if (raw == null) return const NotificationPreferences();
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map) {
        return NotificationPreferences.fromJson(<String, Object?>{
          for (final MapEntry<Object?, Object?> entry in decoded.entries)
            entry.key.toString(): entry.value,
        });
      }
    } on Object {
      // Fall back to the defaults.
    }
    return const NotificationPreferences();
  }

  Future<void> save(SharedPreferences preferences) => preferences.setString(
    StorageKeys.notificationPreferences,
    jsonEncode(toJson()),
  );
}
