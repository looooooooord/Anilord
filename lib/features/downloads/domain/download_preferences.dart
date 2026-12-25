import 'dart:convert';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The resolutions a download may use.
enum DownloadQuality {
  p1080('1080p'),
  p720('720p'),
  p480('480p'),
  p360('360p');

  const DownloadQuality(this.resolution);

  /// The universal resolution label, identical in both languages.
  final String resolution;

  int get height => switch (this) {
    DownloadQuality.p1080 => 1080,
    DownloadQuality.p720 => 720,
    DownloadQuality.p480 => 480,
    DownloadQuality.p360 => 360,
  };

  static DownloadQuality fromName(String? name) => values.firstWhere(
    (DownloadQuality quality) => quality.name == name,
    orElse: () => DownloadQuality.p720,
  );
}

/// Where new downloads are written. Existing files keep their old folder.
enum DownloadStorageLocation {
  external,
  app;

  static DownloadStorageLocation fromName(String? name) => values.firstWhere(
    (DownloadStorageLocation value) => value.name == name,
    orElse: () => DownloadStorageLocation.external,
  );
}

/// Everything the downloader in the next stage reads.
@immutable
class DownloadPreferences {
  const DownloadPreferences({
    this.quality = DownloadQuality.p1080,
    this.fallbackQuality = DownloadQuality.p480,
    this.wifiOnly = true,
    this.maxSpeedMbps = 0,
    this.concurrentDownloads = 2,
    this.deleteAfterWatch = false,
    this.showInGallery = true,
    this.notifications = true,
    this.autoResume = true,
    this.storageLocation = DownloadStorageLocation.external,
  });

  /// The preferred resolution; [fallbackQuality] is used when it is missing.
  final DownloadQuality quality;
  final DownloadQuality fallbackQuality;
  final bool wifiOnly;

  /// Megabits per second, `0` for no limit.
  final int maxSpeedMbps;

  /// How many episodes download at once.
  final int concurrentDownloads;
  final bool deleteAfterWatch;

  /// Whether a finished episode is published to the device's shared video
  /// library so the gallery and other players can open it.
  final bool showInGallery;

  /// System notifications for progress, completion and failure.
  final bool notifications;

  /// Whether queued work picks itself up again after a restart.
  final bool autoResume;

  /// Where NEW downloads are written; finished files stay where they are.
  final DownloadStorageLocation storageLocation;

  DownloadPreferences copyWith({
    DownloadQuality? quality,
    DownloadQuality? fallbackQuality,
    bool? wifiOnly,
    int? maxSpeedMbps,
    int? concurrentDownloads,
    bool? deleteAfterWatch,
    bool? showInGallery,
    bool? notifications,
    bool? autoResume,
    DownloadStorageLocation? storageLocation,
  }) {
    return DownloadPreferences(
      quality: quality ?? this.quality,
      fallbackQuality: fallbackQuality ?? this.fallbackQuality,
      wifiOnly: wifiOnly ?? this.wifiOnly,
      maxSpeedMbps: maxSpeedMbps ?? this.maxSpeedMbps,
      concurrentDownloads: concurrentDownloads ?? this.concurrentDownloads,
      deleteAfterWatch: deleteAfterWatch ?? this.deleteAfterWatch,
      showInGallery: showInGallery ?? this.showInGallery,
      notifications: notifications ?? this.notifications,
      autoResume: autoResume ?? this.autoResume,
      storageLocation: storageLocation ?? this.storageLocation,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'quality': quality.name,
    'fallbackQuality': fallbackQuality.name,
    'wifiOnly': wifiOnly,
    'maxSpeedMbps': maxSpeedMbps,
    'concurrentDownloads': concurrentDownloads,
    'deleteAfterWatch': deleteAfterWatch,
    'showInGallery': showInGallery,
    'notifications': notifications,
    'autoResume': autoResume,
    'storageLocation': storageLocation.name,
  };

  static DownloadPreferences fromJson(Map<String, Object?> json) {
    return DownloadPreferences(
      quality: DownloadQuality.fromName(json['quality'] as String?),
      fallbackQuality: DownloadQuality.fromName(
        json['fallbackQuality'] as String?,
      ),
      wifiOnly: json['wifiOnly'] as bool? ?? true,
      maxSpeedMbps: (json['maxSpeedMbps'] as num?)?.toInt() ?? 0,
      concurrentDownloads: (json['concurrentDownloads'] as num?)?.toInt() ?? 2,
      deleteAfterWatch: json['deleteAfterWatch'] as bool? ?? false,
      showInGallery: json['showInGallery'] as bool? ?? true,
      notifications: json['notifications'] as bool? ?? true,
      autoResume: json['autoResume'] as bool? ?? true,
      storageLocation: DownloadStorageLocation.fromName(
        json['storageLocation'] as String?,
      ),
    );
  }
}

final downloadPreferencesProvider =
    NotifierProvider<DownloadPreferencesController, DownloadPreferences>(
      DownloadPreferencesController.new,
    );

class DownloadPreferencesController extends Notifier<DownloadPreferences> {
  @override
  DownloadPreferences build() {
    final String? raw = ref
        .read(sharedPreferencesProvider)
        .getString(StorageKeys.downloadPreferences);
    if (raw == null) return const DownloadPreferences();
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map) {
        return DownloadPreferences.fromJson(<String, Object?>{
          for (final MapEntry<Object?, Object?> entry in decoded.entries)
            entry.key.toString(): entry.value,
        });
      }
    } on Object {
      // Fall back to the defaults.
    }
    return const DownloadPreferences();
  }

  Future<void> update(DownloadPreferences preferences) async {
    state = preferences;
    await ref
        .read(sharedPreferencesProvider)
        .setString(
          StorageKeys.downloadPreferences,
          jsonEncode(preferences.toJson()),
        );
  }
}
