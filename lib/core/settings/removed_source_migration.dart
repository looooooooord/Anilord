import 'dart:convert';
import 'dart:io';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/support/cover_placeholder.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The catalogue removed in this version. This file is the only place that
/// still knows the identifier; the CI guard allows it for this cleanup.
const String kRemovedSourceId = 'cartoon-tg';

const String _removedCatalogueFile = 'catalogue_tg.json';

/// One-time cleanup after the catalogue removal.
///
/// Purges only cached data, notification baselines and learned placeholder
/// signals that belong to the removed catalogue. Library items, watch progress,
/// continue-watching entries and download records stay untouched.
Future<void> runRemovedSourceCleanup({
  required SharedPreferences preferences,
  required Future<void> Function(String sourceId) purgeCache,
  Directory? supportDirectory,
  CoverPlaceholderDetector? placeholders,
}) async {
  if (preferences.getBool(StorageKeys.removedSourceCleanup) == true) {
    return;
  }
  try {
    await purgeCache(kRemovedSourceId);

    try {
      final Directory directory =
          supportDirectory ?? await getApplicationSupportDirectory();
      final File file = File('${directory.path}/$_removedCatalogueFile');
      if (await file.exists()) await file.delete();
    } on Object {
      // A missing directory or locked file only means nothing to delete.
    }

    // Notification baselines and the queue refer to episodes by their opaque
    // handle; decode each one and drop only the removed catalogue's entries.
    final List<String>? seen = preferences.getStringList(
      StorageKeys.notificationSeenEpisodes,
    );
    if (seen != null) {
      final List<String> kept = <String>[
        for (final String key in seen)
          if (!_isRemovedEpisode(key)) key,
      ];
      if (kept.length != seen.length) {
        await preferences.setStringList(
          StorageKeys.notificationSeenEpisodes,
          kept,
        );
      }
    }
    final List<String>? libraryIndex = preferences.getStringList(
      StorageKeys.libraryAlertIndex,
    );
    if (libraryIndex != null) {
      final List<String> kept = <String>[
        for (final String key in libraryIndex)
          if (!_isRemovedAnime(key)) key,
      ];
      if (kept.length != libraryIndex.length) {
        await preferences.setStringList(StorageKeys.libraryAlertIndex, kept);
      }
    }
    final String? rawQueue = preferences.getString(StorageKeys.notificationQueue);
    if (rawQueue != null && rawQueue.isNotEmpty) {
      try {
        final Object? decoded = jsonDecode(rawQueue);
        if (decoded is List) {
          final List<Object?> kept = <Object?>[];
          for (final Object? entry in decoded) {
            if (!_queueEntryIsRemoved(entry)) kept.add(entry);
          }
          if (kept.length != decoded.length) {
            await preferences.setString(
              StorageKeys.notificationQueue,
              jsonEncode(kept),
            );
          }
        }
      } on Object {
        // A corrupt queue is left for the worker to ignore.
      }
    }

    // Learned placeholder signals are a learned cover cache keyed by image URL,
    // not by source; resetting clears the removed catalogue's learned entries.
    (placeholders ?? CoverPlaceholderDetector.instance).reset();
    await preferences.setBool(StorageKeys.removedSourceCleanup, true);
  } on Object {
    // A plugin or disk failure retries on the next launch.
  }
}

bool _isRemovedEpisode(String key) =>
    EpisodeRef.parse(key)?.sourceId == kRemovedSourceId;

bool _isRemovedAnime(String key) =>
    AnimeRef.parse(key)?.sourceId == kRemovedSourceId;

bool _queueEntryIsRemoved(Object? entry) {
  if (entry is! Map) return false;
  final Object? alert = entry['alert'];
  if (alert is Map) {
    final Object? id = alert['episodeId'];
    if (id is String) return _isRemovedEpisode(id);
    final Object? work = alert['workId'];
    if (work is String) return _isRemovedAnime(work);
  }
  final Object? item = entry['item'];
  if (item is Map) {
    final Object? ref = item['episodeRef'];
    if (ref is Map) {
      return ref['sourceId'] == kRemovedSourceId;
    }
  }
  return false;
}
