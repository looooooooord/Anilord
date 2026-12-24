import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/anime_source.dart';
import 'package:anilord/core/sources/failures/anime_failure.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/sources/support/content_cache.dart';
import 'package:anilord/core/sources/support/source_http.dart';
import 'package:anilord/core/sources/support/source_network.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Holds requests until released; completes with a cancel error when the
/// request's cancel token fires, so cancellation reaches the HTTP layer.
class _CancelAdapter implements HttpClientAdapter {
  bool aborted = false;
  int calls = 0;
  Completer<void> gate = Completer<void>();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    final CancelToken? token = options.cancelToken;
    final Completer<void> cancelled = Completer<void>();
    unawaited(
      token?.whenCancel.then((_) {
        aborted = true;
        if (!cancelled.isCompleted) cancelled.complete();
      }),
    );
    await Future.any<void>(<Future<void>>[gate.future, cancelled.future]);
    if (aborted || (token?.isCancelled ?? false)) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.cancel,
        error: 'cancelled',
      );
    }
    return ResponseBody.fromString(
      '{"ok":true}',
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

SourceNetwork fastNetwork() => SourceNetwork(
  policy: const SourcePolicy(
    minInterval: Duration.zero,
    burst: 0,
    maxAttempts: 1,
    failureThreshold: 2,
  ),
);

void main() {
  test('cancelling a tag aborts the in-flight transfer and is not a failure', () async {
    final _CancelAdapter adapter = _CancelAdapter();
    final Dio dio = SourceHttp.jsonClient();
    dio.httpClientAdapter = adapter;
    final SourceNetwork network = fastNetwork();

    final Future<Response<dynamic>> inFlight = network.run<Response<dynamic>>(
      sourceId: 's',
      operation: 'get',
      dedupeKey: 'k',
      cancelTag: 'tag1',
      run: () => dio.get<dynamic>('https://fixture.test/a'),
    );
    final Future<Object?> captured = inFlight.then<Object?>(
      (Response<dynamic> value) => value,
      onError: (Object error) => error,
    );
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(adapter.calls, 1);
    expect(adapter.aborted, isFalse);

    network.cancelTag('tag1');
    await Future<void>.delayed(Duration.zero);
    expect(adapter.aborted, isTrue);
    expect(network.isTagCancelled('tag1'), isTrue);
    network.releaseTag('tag1');
    expect(await captured, isA<RequestCancelledFailure>());
    // Cancellation does not count against the circuit.
    expect(network.isCircuitOpen('s'), isFalse);

    adapter.gate.complete();
    adapter.aborted = false;
    final Response<dynamic> next = await network.run<Response<dynamic>>(
      sourceId: 's',
      operation: 'get',
      dedupeKey: 'k2',
      cancelTag: 'tag1',
      run: () => dio.get<dynamic>('https://fixture.test/a'),
    );
    expect(next.statusCode, 200);
  });

  test('a shared request survives while another subscriber remains', () async {
    final _CancelAdapter adapter = _CancelAdapter();
    final Dio dio = SourceHttp.jsonClient();
    dio.httpClientAdapter = adapter;
    final SourceNetwork network = fastNetwork();
    int runs = 0;

    Future<Response<dynamic>> call(String tag) => network.run<Response<dynamic>>(
      sourceId: 's',
      operation: 'get',
      dedupeKey: 'shared',
      cancelTag: tag,
      run: () {
        runs++;
        return dio.get<dynamic>('https://fixture.test/a');
      },
    );

    final Future<Response<dynamic>> first = call('tagA');
    final Future<Response<dynamic>> second = call('tagB');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(runs, 1);
    network.cancelTag('tagA');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    // The second subscriber still needs the answer, so the transfer lives.
    expect(adapter.aborted, isFalse);

    adapter.gate.complete();
    expect((await second).statusCode, 200);
    expect((await first).statusCode, 200);
    expect(runs, 1);
    expect(adapter.aborted, isFalse);
  });

  test('a cancelled details request writes nothing to the cache', () async {
    final Directory dir = Directory.systemTemp.createTempSync('anilord_cancel');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    final ContentCache cache = ContentCache(
      directory: dir,
      indexFlushDelay: const Duration(milliseconds: 10),
    );
    addTearDown(cache.dispose);
    final _HangingSource source = _HangingSource();
    final AnimeRepository repository = AnimeRepository(
      sources: <AnimeSource>[source],
      cache: cache,
      network: fastNetwork(),
      timeout: const Duration(seconds: 5),
    );

    final Future<AnimeDetails> pending = repository.details(
      const AnimeRef(sourceId: 's', key: 'a'),
      cancelTag: 'details-tag',
    );
    await source.started.future;
    repository.cancelTag('details-tag');
    source.release.complete();
    await expectLater(pending, throwsA(isA<RequestCancelledFailure>()));

    expect(cache.memoryEntryCount, 0);
    await repository.flushCache();
    expect(cache.diskEntryCount, 0);
    expect(cache.indexWriteCount, 0);
  });
}

class _HangingSource implements AnimeSource {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();

  @override
  String get id => 's';

  @override
  bool isRealCover(String? url) => false;

  @override
  FilterCapabilities get filterCapabilities => const FilterCapabilities.none();

  @override
  Future<AnimeDetails> getDetails(AnimeRef ref) async {
    started.complete();
    await release.future;
    return AnimeDetails(
      summary: AnimeSummary(
        ref: ref,
        title: 'title',
        coverUrl: '',
      ),
    );
  }

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) async =>
      throw UnimplementedError();

  @override
  Future<PagedResult<AnimeSummary>> getFeatured(int page) async =>
      throw UnimplementedError();

  @override
  Future<PagedResult<AnimeSummary>> search(
    String query,
    AnimeFilters filters,
    int page,
  ) async => throw UnimplementedError();

  @override
  Future<List<Episode>> getEpisodes(AnimeRef ref) async =>
      const <Episode>[];

  @override
  Future<List<VideoServer>> getServers(EpisodeRef ref) async =>
      const <VideoServer>[];
}
