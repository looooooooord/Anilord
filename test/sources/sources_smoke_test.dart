@Tags(['source-smoke'])
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/sources/anime_source.dart';
import 'package:anilord/core/sources/extractors/video_extractors.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/sources/sources/cartoon_source.dart';
import 'package:anilord/core/sources/sources/catalogue_source.dart';
import 'package:anilord/core/sources/support/search_index.dart';
import 'package:anilord/core/sources/support/source_http.dart';

/// Live measurement of every catalogue, used by the manual sources-check
/// workflow and by hand:
///
///     flutter test --run-skipped test/sources
///
/// It is tagged `source-smoke` and skipped on every ordinary run, so the APK
/// build never waits for a live site. When `SOURCES_REPORT_PATH` is set, the
/// Markdown table is written there (the workflow points it at
/// `$GITHUB_STEP_SUMMARY`) and the same table is printed to the console.
///
/// Every cell is measured here: timings, counts and the fields the source
/// actually published. Nothing is estimated, and a source that cannot be
/// reached is reported as such instead of being filled in.
void main() {
  final VideoExtraction extraction = VideoExtraction(SourceHttp.mediaClient());
  final FirestoreClient firestore = FirestoreClient(SourceHttp.jsonClient());
  final SearchIndexClient index = SearchIndexClient(
    SourceHttp.jsonClient(),
    firestore,
  );
  final List<AnimeSource> sources = <AnimeSource>[
    CatalogueSource(index, firestore, extraction),
    CartoonSource(
      SourceHttp.textClient(),
      catalogue: CartoonCatalogue.spaceToonGo,
    ),
    CartoonSource(SourceHttp.textClient(), catalogue: CartoonCatalogue.classic),
  ];

  test('measure every catalogue', () async {
    final List<_Row> rows = <_Row>[];
    for (final AnimeSource source in sources) {
      await _measureSource(source, rows);
    }
    final String report = _markdown(rows);
    // ignore: avoid_print
    print(report);
    final String? path = Platform.environment['SOURCES_REPORT_PATH'];
    if (path != null && path.isNotEmpty) {
      try {
        File(path).writeAsStringSync('$report\n', mode: FileMode.append);
      } on Object catch (error) {
        // ignore: avoid_print
        print('Could not write the report file: ${error.runtimeType}');
      }
    }
  }, timeout: const Timeout(Duration(minutes: 12)));
}

Future<void> _measureSource(AnimeSource source, List<_Row> rows) async {
  AnimeSummary? candidate;

  await _measure<PagedResult<LatestEpisode>>(
    rows,
    source: source,
    operation: 'latest',
    run: () => source.getLatestEpisodes(0),
    count: (PagedResult<LatestEpisode> value) => value.items.length,
  );

  await _measure<PagedResult<AnimeSummary>>(
    rows,
    source: source,
    operation: 'featured',
    run: () => source.getFeatured(0),
    count: (PagedResult<AnimeSummary> value) => value.items.length,
    inspect: (PagedResult<AnimeSummary> value) => _summaryFields(value.items),
    capture: (PagedResult<AnimeSummary> value) =>
        candidate ??= value.items.isEmpty ? null : value.items.first,
  );

  for (final String query in const <String>[
    'ناروتو',
    'ون بيس',
    'هجوم العمالقة',
    'naruto',
    'one piece',
  ]) {
    await _measure<PagedResult<AnimeSummary>>(
      rows,
      source: source,
      operation: 'search «$query»',
      run: () => source.search(query, const AnimeFilters(), 0),
      count: (PagedResult<AnimeSummary> value) => value.items.length,
      capture: (PagedResult<AnimeSummary> value) =>
          candidate ??= value.items.isEmpty ? null : value.items.first,
    );
  }

  final AnimeSummary? first = candidate;
  if (first == null) {
    for (final String step in const <String>[
      'details',
      'episodes',
      'servers',
    ]) {
      rows.add(
        _Row(
          source: source.id,
          operation: step,
          note: 'skipped: nothing found',
        ),
      );
    }
    return;
  }

  final AnimeRef ref = first.ref;

  await _measure<AnimeDetails>(
    rows,
    source: source,
    operation: 'details',
    run: () => source.getDetails(ref),
    count: (AnimeDetails value) => 1,
    inspect: (AnimeDetails value) => _detailsFields(value),
  );

  Episode? episode;
  await _measure<List<Episode>>(
    rows,
    source: source,
    operation: 'episodes',
    run: () => source.getEpisodes(ref),
    count: (List<Episode> value) => value.length,
    inspect: _episodeFields,
    capture: (List<Episode> value) =>
        episode ??= value.isEmpty ? null : value.first,
  );

  final Episode? firstEpisode = episode;
  if (firstEpisode == null) {
    rows.add(
      _Row(
        source: source.id,
        operation: 'servers',
        note: 'skipped: no episodes',
      ),
    );
    return;
  }

  VideoStream? stream;
  await _measure<List<VideoServer>>(
    rows,
    source: source,
    operation: 'servers',
    run: () => source.getServers(firstEpisode.ref),
    count: (List<VideoServer> value) => value.fold<int>(
      0,
      (int sum, VideoServer item) => sum + item.streams.length,
    ),
    capture: (List<VideoServer> value) =>
        stream ??= value.isEmpty ? null : value.first.best,
  );

  final VideoStream? playable = stream;
  if (playable == null) {
    rows.add(
      _Row(
        source: source.id,
        operation: 'stream probe',
        note: 'skipped: no stream',
      ),
    );
    return;
  }

  final _Row probe = _Row(source: source.id, operation: 'stream probe');
  rows.add(probe);
  final Stopwatch watch = Stopwatch()..start();
  try {
    final Response<dynamic> response = await SourceHttp.mediaClient()
        .head<void>(
          playable.url,
          options: Options(
            headers: playable.headers,
            followRedirects: true,
            validateStatus: (int? status) => status != null && status < 500,
          ),
        )
        .timeout(const Duration(seconds: 40));
    probe.ok = response.statusCode != null && response.statusCode! < 400;
    probe.note = 'HTTP ${response.statusCode} · ${playable.format.name}';
  } on Object catch (error) {
    probe.ok = false;
    probe.note = error.runtimeType.toString();
  } finally {
    probe.ms = watch.elapsedMilliseconds;
  }
}

Future<void> _measure<T>(
  List<_Row> rows, {
  required AnimeSource source,
  required String operation,
  required Future<T> Function() run,
  required int Function(T value) count,
  Set<String> Function(T value)? inspect,
  void Function(T value)? capture,
}) async {
  final _Row row = _Row(source: source.id, operation: operation);
  rows.add(row);
  final Stopwatch watch = Stopwatch()..start();
  try {
    final T value = await run().timeout(const Duration(seconds: 60));
    row.ok = true;
    row.count = count(value);
    if (inspect != null) row.fields = inspect(value);
    capture?.call(value);
  } on Object catch (error) {
    row.ok = false;
    row.note = error.runtimeType.toString();
  } finally {
    row.ms = watch.elapsedMilliseconds;
  }
}

Set<String> _summaryFields(List<AnimeSummary> items) {
  if (items.isEmpty) return const <String>{};
  var best = <String>{};
  for (final AnimeSummary item in items) {
    final Set<String> fields = <String>{
      if (item.rating != null) 'rating',
      if (item.genres.isNotEmpty) 'genres',
      if (item.status.name != 'unknown') 'status',
      if (item.year != null) 'year',
      if (item.coverUrl.isNotEmpty) 'cover',
      if ((item.bannerUrl ?? '').isNotEmpty) 'banner',
      if ((item.alternativeTitle ?? '').isNotEmpty) 'alt title',
      if (item.totalEpisodes != null) 'episode count',
    };
    if (fields.length > best.length) best = fields;
  }
  return best;
}

Set<String> _detailsFields(AnimeDetails value) => <String>{
  ..._summaryFields(<AnimeSummary>[value.summary]),
  if ((value.synopsis ?? '').isNotEmpty) 'synopsis',
  if ((value.studio ?? '').isNotEmpty) 'studio',
  if ((value.season ?? '').isNotEmpty) 'season',
  if (value.totalEpisodes != null) 'episode count',
  if (value.episodeDuration != null) 'duration',
  if (value.related.isNotEmpty) 'related',
};

Set<String> _episodeFields(List<Episode> items) => <String>{
  if (items.any((Episode item) => (item.thumbnailUrl ?? '').isNotEmpty))
    'thumbnail',
  if (items.any((Episode item) => item.releasedAt != null)) 'episode date',
  if (items.any((Episode item) => item.number > 0)) 'episode number',
};

String _markdown(List<_Row> rows) {
  final List<String> operations = <String>[];
  final List<String> ids = <String>[];
  for (final _Row row in rows) {
    if (!operations.contains(row.operation)) operations.add(row.operation);
    if (!ids.contains(row.source)) ids.add(row.source);
  }

  final StringBuffer buffer = StringBuffer()
    ..writeln('## Sources check')
    ..writeln()
    ..writeln(
      'Live measurement from the runner, one row per operation and source '
      '(internal ids only). Times include the call and its retries.',
    )
    ..writeln()
    ..writeln('| Operation | Source | Result | Time | Items | Fields |')
    ..writeln('| --- | --- | --- | ---: | ---: | --- |');

  for (final String operation in operations) {
    for (final String id in ids) {
      _Row? match;
      for (final _Row row in rows) {
        if (row.operation == operation && row.source == id) {
          match = row;
          break;
        }
      }
      if (match == null) continue;
      final String result = match.note.startsWith('skipped')
          ? '—'
          : match.ok
          ? 'pass'
          : 'fail';
      final String note = match.note.isEmpty ? '' : ' · ${match.note}';
      buffer.writeln(
        '| ${operation.replaceAll('|', '/')} | $id | $result$note | '
        '${match.ms} ms | ${match.count?.toString() ?? '—'} | '
        '${match.fields.isEmpty ? '—' : match.fields.join(', ')} |',
      );
    }
  }

  buffer
    ..writeln()
    ..writeln(
      'A dash means the step could not run because the one before it failed. '
      'An empty Fields cell means the source published none of those values '
      'for the item it returned.',
    );
  return buffer.toString();
}

class _Row {
  _Row({required this.source, required this.operation, this.note = ''});

  final String source;
  final String operation;
  bool ok = false;
  int ms = 0;
  int? count;
  Set<String> fields = <String>{};
  String note;
}
