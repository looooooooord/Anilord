import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';

/// Fills the fields the latest feed does not carry.
///
/// A card paints as soon as its episode arrives; this reads the title's
/// details behind it to add the rating, genres and artwork, at most three
/// titles at a time, each one asked for once. A title whose details cannot be
/// read keeps the card it already had.
///
/// A release date the source did not publish stays absent: the card shows no
/// time and the feed keeps that catalogue's own order. Guessing a date from
/// the moment the app first saw the episode would have labelled old episodes
/// as new on every first launch.
class LatestEnricher {
  LatestEnricher(this._repository);

  final AnimeRepository _repository;

  static const int _maxConcurrent = 3;

  int _active = 0;
  final List<Completer<void>> _waiting = <Completer<void>>[];

  final Map<String, Future<AnimeDetails?>> _details =
      <String, Future<AnimeDetails?>>{};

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
        item.rating == null ||
        item.genres.isEmpty ||
        item.coverUrl.isEmpty ||
        item.type == AnimeType.unknown ||
        item.status == AnimeStatus.unknown;
    if (!wantsDetails) return item;

    final AnimeDetails? details = await _detailsOf(item.animeRef);
    final ({
      double? rating,
      List<String> genres,
      String coverUrl,
      AnimeType type,
      AnimeStatus status,
    })?
    extra = details == null
        ? null
        : (
            rating: details.summary.rating,
            genres: details.summary.genres,
            coverUrl: details.summary.coverUrl,
            type: details.summary.type,
            status: details.summary.status,
          );

    if (extra == null) return item;
    return item.copyWith(
      rating: item.rating ?? extra.rating,
      genres: item.genres.isEmpty && extra.genres.isNotEmpty
          ? extra.genres
          : null,
      coverUrl: item.coverUrl.isEmpty && extra.coverUrl.isNotEmpty
          ? extra.coverUrl
          : null,
      type: item.type == AnimeType.unknown ? extra.type : null,
      status: item.status == AnimeStatus.unknown ? extra.status : null,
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

}
