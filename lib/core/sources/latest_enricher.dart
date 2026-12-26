import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A cancellable enrichment request. The owner cancels it when the card goes
/// off screen; the shared work is only cancelled when no subscriber remains.
class LatestEnrichmentHandle {
  LatestEnrichmentHandle._(this._enricher, this._workKey, this._subscriber, this.result);

  final LatestEnricher _enricher;
  final String _workKey;
  final int _subscriber;
  final Future<LatestEpisode> result;
  bool _cancelled = false;

  bool get cancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _enricher._cancelSubscriber(_workKey, _subscriber);
  }
}

class _Work {
  _Work(this.key, this.ref, this.tag, this.extra);

  final String key;
  final AnimeRef ref;
  final String tag;

  /// The item that started the work, so the fields wanted are known.
  final LatestEpisode extra;
  final Set<int> subscribers = <int>{};
  final Completer<AnimeDetails?> detailsCompleter =
      Completer<AnimeDetails?>();
  Future<AnimeDetails?>? details;
  bool done = false;
  bool cancelled = false;
  bool queued = false;
  bool active = false;
}

/// Fills the fields the latest feed does not carry.
///
/// A card paints as soon as its episode arrives; this reads the title's
/// details behind it to add the rating, genres, artwork and a release date.
/// Requests are coalesced per work (one details read for every episode of the
/// same title), queued visible-first with an adaptive concurrency limit, and
/// cancelled when the card scrolls away and no other card still needs it. A
/// missing date falls back to the moment the app first saw the episode, which
/// is stored with a size cap.
class LatestEnricher {
  LatestEnricher(this._repository);

  final AnimeRepository _repository;

  static const int minConcurrent = 1;
  static const int maxConcurrent = 3;
  static const int startConcurrent = 2;
  static const int _maxSeen = 512;
  static const int _maxPersistedSeen = 400;

  int _limit = startConcurrent;
  int _active = 0;
  int _successStreak = 0;
  int _nextSubscriber = 0;
  final Map<String, _Work> _works = <String, _Work>{};
  final List<_Work> _visibleQueue = <_Work>[];
  final List<_Work> _backgroundQueue = <_Work>[];
  final LinkedHashMap<String, DateTime> _seen =
      LinkedHashMap<String, DateTime>();
  Future<SharedPreferences?>? _preferences;

  /// Adaptive concurrency limit, visible for tests.
  int get activeLimit => _limit;
  int get activeCount => _active;
  int get pendingWorkCount => _works.length;

  /// Starts (or joins) enrichment for [item]. The returned handle can cancel
  /// this subscriber without cancelling the work others still wait for.
  LatestEnrichmentHandle start(
    LatestEpisode item, {
    bool visible = true,
    String? tag,
  }) {
    final String workKey = '${item.animeRef.opaque}|${item.animeRef.path ?? ''}';
    final int subscriber = ++_nextSubscriber;
    final bool wantsDetails =
        item.rating == null || item.genres.isEmpty || item.coverUrl.isEmpty;
    final bool wantsDate = item.releasedAt == null;
    final String workTag = tag ?? 'enrich:$workKey:$subscriber';
    _Work? work = _works[workKey];
    if (work == null) {
      work = _Work(workKey, item.animeRef, workTag, item);
      _works[workKey] = work;
      if (wantsDetails) {
        work.queued = true;
        (visible ? _visibleQueue : _backgroundQueue).add(work);
        _drain();
      } else {
        work.done = true;
        work.detailsCompleter.complete(null);
      }
    }
    work.subscribers.add(subscriber);
    final _Work current = work;
    final Future<LatestEpisode> result = _resultFor(current, item, wantsDate);
    return LatestEnrichmentHandle._(this, workKey, subscriber, result);
  }

  Future<LatestEpisode> _resultFor(
    _Work work,
    LatestEpisode item,
    bool wantsDate,
  ) async {
    final DiagnosticsSpan span = DiagnosticsLog.instance.startSpan(
      'latest',
      'enrich',
    );
    try {
      final AnimeDetails? details = await work.detailsCompleter.future;
      final bool wantsDetails =
          item.rating == null || item.genres.isEmpty || item.coverUrl.isEmpty;
      final ({double? rating, List<String> genres, String coverUrl})? extra =
          (!wantsDetails || details == null)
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
    } finally {
      span.stop();
    }
  }

  void _cancelSubscriber(String workKey, int subscriber) {
    final _Work? work = _works[workKey];
    if (work == null) return;
    work.subscribers.remove(subscriber);
    if (work.subscribers.isNotEmpty) return;
    // Nobody waits for this work any more.
    work.cancelled = true;
    _works.remove(workKey);
    _visibleQueue.remove(work);
    _backgroundQueue.remove(work);
    if (!work.detailsCompleter.isCompleted) {
      work.detailsCompleter.complete(null);
    }
    if (work.active && !work.done) {
      _repository.cancelTag(work.tag);
    } else {
      _repository.releaseTag(work.tag);
    }
  }

  void _drain() {
    while (_active < _limit) {
      final _Work? work = _visibleQueue.isNotEmpty
          ? _visibleQueue.removeAt(0)
          : (_backgroundQueue.isNotEmpty ? _backgroundQueue.removeAt(0) : null);
      if (work == null) return;
      work.queued = false;
      if (work.cancelled) continue;
      _startWork(work);
    }
  }

  void _startWork(_Work work) {
    _active++;
    work.active = true;
    _repository.releaseTag(work.tag);
    final Future<AnimeDetails?> future = _runWork(work);
    work.details = future;
    unawaited(
      future.then((AnimeDetails? value) {
        if (!work.detailsCompleter.isCompleted) {
          work.detailsCompleter.complete(value);
        }
      }).whenComplete(() {
        work.active = false;
        work.done = true;
        _active--;
        if (!work.cancelled) {
          _works.remove(work.key);
          _repository.releaseTag(work.tag);
        }
        if (!work.detailsCompleter.isCompleted) {
          work.detailsCompleter.complete(null);
        }
        _drain();
      }),
    );
  }

  Future<AnimeDetails?> _runWork(_Work work) async {
    try {
      final AnimeDetails details = await _repository.details(
        work.ref,
        cancelTag: work.tag,
      );
      _successStreak++;
      if (_successStreak >= 3 && _limit < maxConcurrent) {
        _limit++;
        _successStreak = 0;
      }
      return details;
    } on Object catch (error) {
      if (kDebugMode) {
        debugPrint('[enrich] ${work.ref.sourceId} ${error.runtimeType}');
      }
      _successStreak = 0;
      _limit = max(minConcurrent, _limit - 1);
      return null;
    }
  }

  Future<DateTime?> _firstSeenOf(EpisodeRef ref) async {
    final String key = 'firstSeen:${ref.opaque}';
    final DateTime? known = _seen.remove(key);
    if (known != null) {
      _seen[key] = known;
      return known;
    }
    final SharedPreferences? prefs = await _preferencesOf();
    DateTime? stored;
    if (prefs != null) {
      stored = DateTime.tryParse(prefs.getString(key) ?? '');
      if (stored == null) {
        stored = DateTime.now();
        try {
          await prefs.setString(key, stored.toIso8601String());
          await _pruneSeen(prefs);
        } on Object {
          // Not persisted; the value still applies to this session.
        }
      }
    } else {
      stored = DateTime.now();
    }
    _seen[key] = stored;
    while (_seen.length > _maxSeen) {
      _seen.remove(_seen.keys.first);
    }
    return stored;
  }

  Future<void> _pruneSeen(SharedPreferences prefs) async {
    final List<String> keys = <String>[
      for (final String key in prefs.getKeys())
        if (key.startsWith('firstSeen:')) key,
    ];
    if (keys.length <= _maxPersistedSeen) return;
    keys.sort(
      (String a, String b) => (prefs.getString(a) ?? '').compareTo(
        prefs.getString(b) ?? '',
      ),
    );
    for (final String key in keys.take(keys.length - _maxPersistedSeen)) {
      await prefs.remove(key);
    }
  }

  Future<SharedPreferences?> _preferencesOf() {
    return _preferences ??= SharedPreferences.getInstance()
        .then<SharedPreferences?>((SharedPreferences prefs) => prefs)
        .catchError((Object _) => null);
  }

  /// Test/debug helper: resets the in-memory state.
  @visibleForTesting
  void resetForTest() {
    _works.clear();
    _visibleQueue.clear();
    _backgroundQueue.clear();
    _seen.clear();
    _active = 0;
    _limit = startConcurrent;
    _successStreak = 0;
  }
}

/// Visible for tests: number of queued or active works.
@visibleForTesting
int latestEnricherQueued(LatestEnricher enricher) =>
    enricher.pendingWorkCount;
