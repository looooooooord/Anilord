import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/features/library/domain/library_entry.dart';

/// The background worker cannot read the Hive library safely, so the app keeps
/// a small index of every title in «مكتبتي», in any section: an episode of a
/// completed or saved title is a library alert too.
Future<void> updateLibraryAlertIndex(
  SharedPreferences preferences,
  List<LibraryEntry> entries,
) async {
  final List<String> keys = <String>[
    for (final LibraryEntry entry in entries) entry.animeRef.opaque,
  ];
  await preferences.setStringList(StorageKeys.libraryAlertIndex, keys);
}
