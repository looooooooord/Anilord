import 'dart:async';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/library_section.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The background worker cannot read the Hive library safely, so the app keeps
/// a small index of the titles that ask for alerts: «أُشاهده» and
/// «سأشاهده قريباً».
Future<void> updateLibraryAlertIndex(
  SharedPreferences preferences,
  List<LibraryEntry> entries,
) async {
  final List<String> keys = <String>[
    for (final LibraryEntry entry in entries)
      if (entry.section == LibrarySection.watching ||
          entry.section == LibrarySection.soon)
        entry.animeRef.opaque,
  ];
  await preferences.setStringList(StorageKeys.libraryAlertIndex, keys);
}
