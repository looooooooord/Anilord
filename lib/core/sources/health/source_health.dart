import 'dart:async';

import 'package:anilord/core/sources/anime_source.dart';
import 'package:anilord/core/sources/failures/anime_failure.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Typed result of one live health step. Values are machine keys, never a
/// source name, host or raw upstream error.
enum SourceHealthStatus {
  ok,
  empty,
  timeout,
  offline,
  sourceDown,
  parseError,
  unavailable,
  error,
}

class SourceHealthStepResult {
  const SourceHealthStepResult({
    required this.step,
    required this.status,
    required this.durationMs,
    this.count,
  });

  final String step;
  final SourceHealthStatus status;
  final int durationMs;
  final int? count;

  bool get ok => status == SourceHealthStatus.ok;

  String toLine() {
    final String countText = count == null ? '' : ' count=$count';
    return '$step: ${status.name} ${durationMs}ms$countText';
  }
}

class SourceHealthSourceResult {
  const SourceHealthSourceResult({
    required this.label,
    required this.steps,
  });

  final String label;
  final List<SourceHealthStepResult> steps;

  int get totalMs =>
      steps.fold<int>(0, (int total, SourceHealthStepResult item) => total + item.durationMs);

  bool get ok => steps.every((SourceHealthStepResult item) => item.ok);

  String toLines() {
    return <String>[
      '$label (total ${totalMs}ms): ${ok ? 'ok' : 'failed'}',
      for (final SourceHealthStepResult step in steps) '  ${step.toLine()}',
    ].join('\n');
  }
}

class SourceHealthReport {
  const SourceHealthReport({required this.results});

  final List<SourceHealthSourceResult> results;

  /// Copyable plain text; labels are only «مصدر 1» and «مصدر 2» and it holds
  /// no personal data.
  String toText() =>
      <String>['source health', ...results.map((r) => r.toLines())].join('\n');
}

/// Runs a short live check per remaining catalogue: latest feed, one search,
/// details, episodes, and one stream resolution.
class SourceHealthChecker {
  SourceHealthChecker({
    required List<AnimeSource> sources,
    this.timeout = const Duration(seconds: 12),
  }) : _sources = List<AnimeSource>.unmodifiable(sources);

  final List<AnimeSource> _sources;
  final Duration timeout;

  Future<SourceHealthReport> run() async {
    final List<SourceHealthSourceResult> results = <SourceHealthSourceResult>[];
    for (int index = 0; index < _sources.length; index++) {
      results.add(
        await _checkSource('مصدر ${index + 1}', _sources[index]),
      );
    }
    return SourceHealthReport(results: results);
  }

  Future<SourceHealthSourceResult> _checkSource(
    String label,
    AnimeSource source,
  ) async {
    final List<SourceHealthStepResult> steps = <SourceHealthStepResult>[];

    AnimeRef? animeRef;
    final SourceHealthStepResult latest = await _step('latest', () async {
      final PagedResult<LatestEpisode> page = await source.getLatestEpisodes(0);
      animeRef = page.items.isEmpty ? null : page.items.first.animeRef;
      return page.items.length;
    });
    steps.add(latest);

    const String query = '';
    final SourceHealthStepResult search = await _step('search', () async {
      final PagedResult<dynamic> page = await source.search(
        query,
        const AnimeFilters(),
        0,
      );
      final List<dynamic> items = page.items;
      animeRef ??= items.isEmpty ? null : items.first.ref as AnimeRef;
      return items.length;
    });
    steps.add(search);

    final AnimeRef? forDetails = animeRef;
    if (forDetails == null) {
      steps.add(
        const SourceHealthStepResult(
          step: 'details',
          status: SourceHealthStatus.empty,
          durationMs: 0,
        ),
      );
      steps.add(
        const SourceHealthStepResult(
          step: 'episodes',
          status: SourceHealthStatus.empty,
          durationMs: 0,
        ),
      );
      steps.add(
        const SourceHealthStepResult(
          step: 'streams',
          status: SourceHealthStatus.empty,
          durationMs: 0,
        ),
      );
      return SourceHealthSourceResult(label: label, steps: steps);
    }

    steps.add(
      await _step('details', () async {
        await source.getDetails(forDetails);
        return 1;
      }),
    );

    EpisodeRef? episodeRef;
    steps.add(
      await _step('episodes', () async {
        final List<Episode> episodes = await source.getEpisodes(forDetails);
        episodeRef = episodes.isEmpty ? null : episodes.first.ref;
        return episodes.length;
      }),
    );

    final EpisodeRef? forStream = episodeRef;
    if (forStream == null) {
      steps.add(
        const SourceHealthStepResult(
          step: 'streams',
          status: SourceHealthStatus.empty,
          durationMs: 0,
        ),
      );
    } else {
      steps.add(
        await _step('streams', () async {
          final List<VideoServer> servers = await source.getServers(forStream);
          return servers.length;
        }),
      );
    }
    return SourceHealthSourceResult(label: label, steps: steps);
  }

  Future<SourceHealthStepResult> _step(
    String step,
    Future<int> Function() call,
  ) async {
    final Stopwatch watch = Stopwatch()..start();
    try {
      final int count = await call().timeout(timeout);
      watch.stop();
      return SourceHealthStepResult(
        step: step,
        status: count == 0 ? SourceHealthStatus.empty : SourceHealthStatus.ok,
        durationMs: watch.elapsedMilliseconds,
        count: count,
      );
    } on Object catch (error) {
      watch.stop();
      final AnimeFailure failure = error is RequestCancelledFailure
          ? const UnexpectedFailure()
          : animeFailureFrom(error);
      final SourceHealthStatus status = switch (failure) {
        SourceUnavailableFailure() => SourceHealthStatus.sourceDown,
        NetworkFailure() => error is TimeoutException
            ? SourceHealthStatus.timeout
            : SourceHealthStatus.offline,
        NotFoundFailure() || NoServersFailure() || RestrictedContentFailure() =>
          SourceHealthStatus.empty,
        UnexpectedFailure() => SourceHealthStatus.parseError,
        RequestCancelledFailure() => SourceHealthStatus.error,
      };
      return SourceHealthStepResult(
        step: step,
        status: status,
        durationMs: watch.elapsedMilliseconds,
      );
    }
  }
}

/// The checker uses only the catalogues the current content choice enables.
final sourceHealthCheckerProvider = Provider<SourceHealthChecker>((ref) {
  final List<AnimeSource> sources = ref
      .watch(animeRepositoryProvider)
      .sources;
  return SourceHealthChecker(sources: sources);
});
