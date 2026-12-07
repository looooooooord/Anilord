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
  };

  /// Prefixes that are never wiped with an account: the sign-in backend keeps
  /// its own session and credentials, the source configuration is remote app
  /// configuration, and `system.` holds this purge's own bookkeeping.
  static const List<String> devicePrefixes = <String>[
    'auth.',
    'sources.',
    'downloads.',
    'system.',
    // The device id is this install's, not the account's.
    'device.',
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

  /// Empties the user-data boxes in place.
  ///
  /// The boxes used to be closed, deleted from disk and reopened. That left
  /// every repository still holding a handle on a closed box, and the first
  /// read after a sign-out — a list rebuilding, a last flush — threw
  /// «Box has already been closed» and took the screen down with it. Emptying
  /// the box removes exactly the same data and keeps the handle valid.
  static Future<void> wipeBoxes() async {
    for (final String name in boxes) {
      try {
        final Box<dynamic> box = Hive.isBoxOpen(name)
            ? Hive.box<dynamic>(name)
            : await Hive.openBox<dynamic>(name);
        await box.clear();
      } on Object {
        // A box that cannot be emptied holds nothing this session can read.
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
