/// Explicit search state machine.
///
/// idle → loading → partial/results → empty | error.
/// The empty state is reachable only after every enabled source finished, so
/// «لا توجد نتائج» can never flash while a source is still pending. Every
/// query owns a generation; a late answer from an old generation is dropped.
library;

import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/support/search_ordering.dart';

enum SearchPhase { idle, loading, partial, results, empty, error }

class SearchState {
  const SearchState({
    this.phase = SearchPhase.idle,
    this.items = const <AnimeSummary>[],
    this.query = '',
    this.generation = 0,
    this.pendingSources = const <String>{},
    this.failedSources = const <String>{},
    this.succeededSources = const <String>{},
    this.totalSources = 0,
    this.timedOut = false,
    this.hasCached = false,
  });

  final SearchPhase phase;
  final List<AnimeSummary> items;
  final String query;
  final int generation;
  final Set<String> pendingSources;
  final Set<String> failedSources;
  final Set<String> succeededSources;
  final int totalSources;
  final bool timedOut;
  final bool hasCached;

  bool get isPending => pendingSources.isNotEmpty;
  bool get isEmpty => phase == SearchPhase.empty;
  bool get isLoading =>
      phase == SearchPhase.loading ||
      (phase == SearchPhase.partial && items.isEmpty);
  bool get hasItems => items.isNotEmpty;
  bool get isFinished =>
      phase == SearchPhase.results ||
      phase == SearchPhase.empty ||
      phase == SearchPhase.error;
}

class SearchStateMachine {
  SearchState _state = const SearchState();
  final Map<String, List<AnimeSummary>> _bySource =
      <String, List<AnimeSummary>>{};
  List<AnimeSummary> _cachedSeed = const <AnimeSummary>[];
  int _generation = 0;
  bool _closed = false;

  SearchState get state => _state;

  /// Starts a new query; every older generation is invalidated at once.
  SearchState begin({
    required String query,
    required List<String> sources,
  }) {
    _generation++;
    _bySource.clear();
    _cachedSeed = const <AnimeSummary>[];
    _closed = false;
    _state = SearchState(
      phase: SearchPhase.loading,
      query: query,
      generation: _generation,
      pendingSources: sources.toSet(),
      totalSources: sources.length,
    );
    return _state;
  }

  /// Shows cached results for the current query at once, while the sources
  /// are still pending. It is a partial state, never an empty state.
  SearchState? seedCached(int generation, Iterable<AnimeSummary> items) {
    if (generation != _generation || _closed) return null;
    final List<AnimeSummary> ordered = orderSearchResults(
      _state.query,
      items,
    );
    if (ordered.isEmpty) return null;
    _cachedSeed = ordered;
    _state = SearchState(
      phase: SearchPhase.partial,
      items: ordered,
      query: _state.query,
      generation: _state.generation,
      pendingSources: _state.pendingSources,
      failedSources: _state.failedSources,
      succeededSources: _state.succeededSources,
      totalSources: _state.totalSources,
      hasCached: true,
    );
    return _state;
  }

  /// One source answered. A result for an older generation returns null.
  SearchState? sourceResult(
    int generation,
    String sourceId,
    Iterable<AnimeSummary> items,
  ) {
    if (generation != _generation || _closed) return null;
    _bySource[sourceId] = <AnimeSummary>[...items];
    final Set<String> pending = <String>{..._state.pendingSources}
      ..remove(sourceId);
    final Set<String> succeeded = <String>{..._state.succeededSources}
      ..add(sourceId);
    return _publish(pending: pending, succeeded: succeeded);
  }

  /// One source failed; it is finished, so it no longer keeps the search open.
  SearchState? sourceFailed(int generation, String sourceId) {
    if (generation != _generation || _closed) return null;
    final Set<String> pending = <String>{..._state.pendingSources}
      ..remove(sourceId);
    final Set<String> failed = <String>{..._state.failedSources}
      ..add(sourceId);
    return _publish(pending: pending, failed: failed);
  }

  /// Overall timeout: stop waiting and publish whatever arrived.
  SearchState? timeout(int generation) {
    if (generation != _generation || _closed) return null;
    _closed = true;
    final Set<String> pending = <String>{..._state.pendingSources};
    final Set<String> failed = <String>{..._state.failedSources, ...pending};
    final SearchState next = _build(
      pending: const <String>{},
      failed: failed,
      succeeded: _state.succeededSources,
      timedOut: true,
    );
    _state = next;
    return _state;
  }

  SearchState? cancel() {
    _generation++;
    _closed = true;
    _bySource.clear();
    _cachedSeed = const <AnimeSummary>[];
    _state = const SearchState();
    return _state;
  }

  SearchState _publish({
    required Set<String> pending,
    Set<String>? failed,
    Set<String>? succeeded,
  }) {
    final Set<String> failedFinal = failed ?? _state.failedSources;
    final Set<String> succeededFinal = succeeded ?? _state.succeededSources;
    if (pending.isEmpty) _closed = true;
    final SearchState next = _build(
      pending: pending,
      failed: failedFinal,
      succeeded: succeededFinal,
      timedOut: _state.timedOut,
    );
    _state = next;
    return _state;
  }

  SearchState _build({
    required Set<String> pending,
    required Set<String> failed,
    required Set<String> succeeded,
    required bool timedOut,
  }) {
    final List<AnimeSummary> merged = <AnimeSummary>[
      ..._cachedSeed,
      for (final List<AnimeSummary> items in _bySource.values) ...items,
    ];
    final List<AnimeSummary> ordered = orderSearchResults(
      _state.query,
      merged,
    );
    final SearchPhase phase;
    if (pending.isNotEmpty) {
      phase = ordered.isEmpty ? SearchPhase.loading : SearchPhase.partial;
    } else if (ordered.isNotEmpty) {
      phase = SearchPhase.results;
    } else if (succeeded.isEmpty && failed.isNotEmpty) {
      phase = SearchPhase.error;
    } else {
      phase = SearchPhase.empty;
    }
    return SearchState(
      phase: phase,
      items: ordered,
      query: _state.query,
      generation: _state.generation,
      pendingSources: pending,
      failedSources: failed,
      succeededSources: succeeded,
      totalSources: _state.totalSources,
      timedOut: timedOut,
      hasCached: _state.hasCached,
    );
  }
}
