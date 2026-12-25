// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/features/downloads/data/download_probe.dart';
import 'package:dio/dio.dart';

/// Where a resolution of one episode's download options stands.
enum DownloadOptionsStage { resolving, partial, complete, failed }

/// Why the options could not be resolved.
enum DownloadOptionsError { noLinks, sourceUnavailable, cancelled, unknown }

/// One immutable view of the options of one episode.
class DownloadOptionsSnapshot {
  const DownloadOptionsSnapshot({
    required this.episodeKey,
    required this.requestId,
    required this.stage,
    required this.estimate,
    this.refreshing = false,
    this.fromCache = false,
    this.error,
  });

  final String episodeKey;
  final int requestId;
  final DownloadOptionsStage stage;
  final DownloadEstimate estimate;

  /// True when this snapshot is the cached answer shown while a fresh
  /// resolution runs quietly behind it.
  final bool refreshing;
  final bool fromCache;
  final DownloadOptionsError? error;

  bool get pending =>
      stage == DownloadOptionsStage.resolving ||
      stage == DownloadOptionsStage.partial;
}

/// The probe function the hub calls. Injectable for tests.
typedef OptionsProbeFn =
    Future<DownloadEstimate> Function(
      Episode episode, {
      void Function(DownloadEstimate estimate)? onPartial,
      bool refresh,
      CancelToken? cancelToken,
    });

/// One per-episode download options resource.
///
/// Qualities are add-only while the resolution runs: a later partial answer
/// never removes a height already shown. Only a COMPLETE answer may drop an
/// entry it proves is gone. Stale answers from an older request id are
/// discarded. Results are cached per episode so reopening the popup shows the
/// last known qualities instantly and refreshes quietly without flicker.
class DownloadOptionsHub {
  DownloadOptionsHub({
    AnimeRepository? repository,
    DownloadProbe? probe,
    OptionsProbeFn? probeFn,
    this.ttl = const Duration(minutes: 10),
  }) : assert(probe != null || probeFn != null || repository != null),
       _probe = probe ??
           (repository != null ? DownloadProbe(repository: repository) : null),
       _probeFn = probeFn;

  final DownloadProbe? _probe;
  final OptionsProbeFn? _probeFn;
  final Duration ttl;

  final Map<String, _CachedSnapshot> _cache = <String, _CachedSnapshot>{};
  final Map<String, int> _latestRequest = <String, int>{};
  final Map<int, CancelToken> _tokens = <int, CancelToken>{};
  int _sequence = 0;
  bool _disposed = false;

  /// The last cached answer for an episode, if any, without starting work.
  DownloadOptionsSnapshot? peek(Episode episode) {
    final _CachedSnapshot? cached = _cache[episode.ref.opaque];
    if (cached == null) return null;
    return DownloadOptionsSnapshot(
      episodeKey: episode.ref.opaque,
      requestId: cached.requestId,
      stage: DownloadOptionsStage.complete,
      estimate: cached.estimate,
      fromCache: true,
    );
  }

  /// Starts (or joins) the resolution of [episode]. [onUpdate] is called with
  /// the cached answer first (when there is one), then with every partial
  /// answer, then with the complete or failed answer. The returned id cancels
  /// the request through [cancel].
  int watch(
    Episode episode,
    void Function(DownloadOptionsSnapshot snapshot) onUpdate, {
    bool refresh = true,
  }) {
    final String key = episode.ref.opaque;
    final int requestId = ++_sequence;
    final int? previous = _latestRequest[key];
    if (previous != null) {
      _tokens.remove(previous)?.cancel();
    }
    _latestRequest[key] = requestId;
    final CancelToken token = CancelToken();
    _tokens[requestId] = token;

    final _CachedSnapshot? cached = _cache[key];
    DownloadEstimate current = DownloadEstimate.empty;
    bool settled = false;
    if (cached != null) {
      current = cached.estimate;
      onUpdate(
        DownloadOptionsSnapshot(
          episodeKey: key,
          requestId: requestId,
          stage: DownloadOptionsStage.complete,
          estimate: current,
          fromCache: true,
          refreshing: refresh,
        ),
      );
      final bool fresh =
          DateTime.now().difference(cached.storedAt) < const Duration(seconds: 20);
      if (!refresh || fresh) {
        _tokens.remove(requestId);
        return requestId;
      }
    } else {
      onUpdate(
        DownloadOptionsSnapshot(
          episodeKey: key,
          requestId: requestId,
          stage: DownloadOptionsStage.resolving,
          estimate: DownloadEstimate.empty,
        ),
      );
    }

    final OptionsProbeFn probe = _probeFn ?? _probe!.probe;
    () async {
      try {
        final DownloadEstimate finalEstimate = await probe(
          episode,
          onPartial: (DownloadEstimate partial) {
            if (settled || _disposed || _latestRequest[key] != requestId) {
              return;
            }
            current = current.mergedWith(partial);
            _cache[key] = _CachedSnapshot(current, DateTime.now(), requestId);
            onUpdate(
              DownloadOptionsSnapshot(
                episodeKey: key,
                requestId: requestId,
                stage: DownloadOptionsStage.partial,
                estimate: current,
                fromCache: cached != null,
                refreshing: cached != null,
              ),
            );
          },
          refresh: refresh,
          cancelToken: token,
        );
        if (_disposed ||
            _latestRequest[key] != requestId ||
            token.isCancelled) {
          return;
        }
        final DownloadEstimate merged = finalEstimate.isEmpty && !current.isEmpty
            ? current
            : current.isEmpty
            ? finalEstimate
            : current.replacedBy(finalEstimate);
        settled = true;
        if (merged.isEmpty) {
          final bool hadCache = !current.isEmpty;
          if (!hadCache) {
            onUpdate(
              DownloadOptionsSnapshot(
                episodeKey: key,
                requestId: requestId,
                stage: DownloadOptionsStage.failed,
                estimate: current,
                error: _errorFor(episode),
              ),
            );
          }
          return;
        }
        _cache[key] = _CachedSnapshot(merged, DateTime.now(), requestId);
        onUpdate(
          DownloadOptionsSnapshot(
            episodeKey: key,
            requestId: requestId,
            stage: DownloadOptionsStage.complete,
            estimate: merged,
            fromCache: cached != null,
            refreshing: false,
          ),
        );
      } on Object {
        if (_disposed || _latestRequest[key] != requestId) return;
        settled = true;
        if (token.isCancelled) {
          onUpdate(
            DownloadOptionsSnapshot(
              episodeKey: key,
              requestId: requestId,
              stage: DownloadOptionsStage.failed,
              estimate: current,
              error: DownloadOptionsError.cancelled,
            ),
          );
          return;
        }
        onUpdate(
          DownloadOptionsSnapshot(
            episodeKey: key,
            requestId: requestId,
            stage: DownloadOptionsStage.failed,
            estimate: current,
            error: DownloadOptionsError.unknown,
          ),
        );
      } finally {
        _tokens.remove(requestId);
      }
    }();
    return requestId;
  }

  DownloadOptionsError _errorFor(Episode episode) {
    // An empty verified server list means the source has no working links;
    // the probe itself returns empty for both no-links and an unreachable
    // source, so the typed reason is refined by the coordinator when needed.
    return DownloadOptionsError.noLinks;
  }

  /// Cancels one request; its future callbacks are ignored from now on.
  void cancel(int requestId) {
    _tokens.remove(requestId)?.cancel();
  }

  /// Cancels every request of one episode (the popup closed).
  void cancelEpisode(Episode episode) {
    final String key = episode.ref.opaque;
    final int? current = _latestRequest[key];
    if (current != null) _tokens.remove(current)?.cancel();
    _latestRequest.remove(key);
  }

  void clear() {
    for (final CancelToken token in _tokens.values) {
      token.cancel();
    }
    _tokens.clear();
    _cache.clear();
    _latestRequest.clear();
  }

  void dispose() {
    _disposed = true;
    clear();
  }
}

class _CachedSnapshot {
  const _CachedSnapshot(this.estimate, this.storedAt, this.requestId);

  final DownloadEstimate estimate;
  final DateTime storedAt;
  final int requestId;
}
