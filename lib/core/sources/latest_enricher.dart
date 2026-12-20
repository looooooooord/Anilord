import 'dart:async';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fills the fields the latest feed does not carry.
///
/// A card paints as soon as its episode arrives; this reads the title's
/// details behind it to add the rating, genres, artwork and a release date,
/// at most three titles at a time, each one asked for once. A title whose
/// details cannot be read keeps the card it already had, and a missing date
/// falls back to the moment the app first saw the episode, which is stored so
/// it stays the same between sessions.
class LatestEnricher {
  LatestEnricher(this._repository);

  final AnimeRepository _repository;

  static const int _maxConcurrent = 3;

  int _active = 0;
  final List<Completer<void>> _waiting = <Completer<void>>[];

  final Map<String, Future<AnimeDetails?>> _details =
      <String, Future<AnimeDetails?>>{};
  final Map<String, DateTime> _seen = <String, DateTime>{};
  Future<SharedPreferences?>? _preferences;

  /// The item with whatever extra fields its title publishes.
  Future<LatestEpisode> enrich(LatestEpisode item) async {
    final DiagnosticsSpan span = DiagnosticsLog.instance.startSpan(
      'latest',
      'enrich',
    );
    try {
      return await _enrich(item);
    } finally {
      span.stop();
    }
  }

  Future<LatestEpisode> _enrich(LatestEpisode item) async {
    final bool wantsDetails =
        item.rating == null || item.genres.isEmpty || item.coverUrl.isEmpty;
    final bool wantsDate = item.releasedAt == null;
    if (!wantsDetails && !wantsDate) return item;

    final AnimeDetails? details = wantsDetails
        ? await _detailsOf(item.animeRef)
        : null;
    final ({double? rating, List<String> genres, String coverUrl})? extra =
        details == null
        ? null
        : (
            rating: details.summary.rating,
            genres: details.summary.genres,
            coverUrl: details.summary.coverUrl,
          );

    DateTime? releasedAt = item.releasedAt;
    if (wantsDate) releasedAt = await _firstSeenOf(item.episodeRef);

    if (extra == null && releasedAt == item.releasedAt) return item;
    return item.copyWith(
      rating: item.rating ?? extra?.rating,
      genres: item.genres.isEmpty && (extra?.genres.isNotEmpty ?? false)
          ? extra!.genres
          : null,
      coverUrl: item.coverUrl.isEmpty && (extra?.coverUrl.isNotEmpty ?? false)
          ? extra!.coverUrl
          : null,
      releasedAt: releasedAt,
    );
  }

  Future<AnimeDetails?> _detailsOf(AnimeRef ref) {
    final key = ref.opaque;
    final pending = _details[key];
    if (pending != null) return pending;
    final future = _withSlot(() async {
      try {
        return await _repository.details(ref);
      } on Object catch (error) {
        if (kDebugMode) {
          debugPrint('[enrich] ${ref.sourceId} ${error.runtimeType}');
        }
        return null;
      }
    });
    _details[key] = future;
    unawaited(future.whenComplete(() => _details.remove(key)));
    return future;
  }

  Future<T> _withSlot<T>(Future<T> Function() run) async {
    if (_active >= _maxConcurrent) {
      final Completer<void> turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    _active++;
    try {
      return await run();
    } finally {
      _active--;
      if (_waiting.isNotEmpty) _waiting.removeAt(0).complete();
    }
  }

  Future<DateTime?> _firstSeenOf(EpisodeRef ref) async {
    final key = 'firstSeen:${ref.opaque}';
    final known = _seen[key];
    if (known != null) return known;
    final SharedPreferences? prefs = await _preferencesOf();
    DateTime? stored;
    if (prefs != null) {
      stored = DateTime.tryParse(prefs.getString(key) ?? '');
      if (stored == null) {
        stored = DateTime.now();
        try {
          await prefs.setString(key, stored.toIso8601String());
        } on Object {
          // Not persisted; the value still applies to this session.
        }
      }
    } else {
      stored = DateTime.now();
    }
    _seen[key] = stored;
    return stored;
  }

  Future<SharedPreferences?> _preferencesOf() {
    return _preferences ??= SharedPreferences.getInstance()
        .then<SharedPreferences?>((prefs) => prefs)
        .catchError((Object _) => null);
  }
}
