import 'package:flutter/painting.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';

/// Removes everything one account left on the device.
///
/// This is the single place that decides what "the account's data" means, so a
/// sign-out, an account deletion and a switched account all clean up the same
/// records. Device-level choices (the language and appearance picked at
/// first-run, the download folder, the source configuration) survive, because
/// they belong to the device and not to whoever was signed in.
abstract final class AccountDataPurge {
  /// The Hive boxes that hold user data, wiped and recreated empty.
  static const List<String> boxes = <String>[
    'library_entries',
    'watch_progress',
    'watch_stats',
    'downloads',
    'notifications',
  ];

  /// Shared-preferences keys that belong to the device, never to an account.
  static const Set<String> deviceKeys = <String>{
    StorageKeys.themeMode,
    StorageKeys.amoledBlack,
    StorageKeys.locale,
    StorageKeys.textScale,
    StorageKeys.cardLayout,
    StorageKeys.setupDone,
    StorageKeys.updateDismissedVersion,
    // The sync mode and the device id belong to the device, not the account.
    'sync.mode',
    'sync.deviceId',
  };

  /// Prefixes that are never wiped with an account: the sign-in backend keeps
  /// its own session and credentials, the source configuration is remote app
  /// configuration, and `system.` holds this purge's own bookkeeping.
  static const List<String> devicePrefixes = <String>[
    'auth.',
    'sources.',
    'downloads.',
    'system.',
  ];

  static bool isDeviceLevelKey(String key) {
    if (deviceKeys.contains(key)) return true;
    for (final String prefix in devicePrefixes) {
      if (key.startsWith(prefix)) return true;
    }
    return false;
  }

  /// Deletes every preference that belongs to the account.
  static Future<void> wipePreferences(SharedPreferences preferences) async {
    for (final String key in preferences.getKeys().toList()) {
      if (isDeviceLevelKey(key)) continue;
      await preferences.remove(key);
    }
  }

  /// Empties, deletes and recreates the user-data boxes.
  ///
  /// Reopening them keeps every repository that reads a box synchronously
  /// working; the scope change that follows rebuilds those repositories, so
  /// none of them keeps a handle on the box that was deleted.
  static Future<void> wipeBoxes() async {
    for (final String name in boxes) {
      try {
        if (Hive.isBoxOpen(name)) {
          final Box<dynamic> box = Hive.box<dynamic>(name);
          await box.clear();
          await box.close();
        }
        await Hive.deleteBoxFromDisk(name);
      } on Object {
        // A box that is already gone needs no work.
      }
      try {
        await Hive.openBox<dynamic>(name);
      } on Object {
        // The owning repository reports a missing box through its own state.
      }
    }
  }

  /// Drops the decoded covers and avatars of the previous account. The
  /// on-disk cache is left alone: it only holds catalogue artwork.
  static void clearImageCaches() {
    try {
      final ImageCache cache = PaintingBinding.instance.imageCache;
      cache.clear();
      cache.clearLiveImages();
    } on Object {
      // No binding (unit tests): there is no cache to clear.
    }
  }
}
