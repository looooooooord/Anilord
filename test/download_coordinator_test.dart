import 'dart:async';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/stream_resolver.dart';
import 'package:anilord/features/downloads/data/download_coordinator.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/downloads/domain/download_preferences.dart';
import 'package:anilord/features/downloads/presentation/download_actions.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeService implements DownloadService {
  DownloadQuality? lastQuality;
  String? lastFileName;
  DownloadStart result = DownloadStart.started;

  @override
  Future<DownloadStart> start({
    required AnimeSummary anime,
    required Episode episode,
    DownloadQuality? quality,
    String? fileName,
  }) async {
    lastQuality = quality;
    lastFileName = fileName;
    return result;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const AnimeSummary _anime = AnimeSummary(
  ref: AnimeRef(sourceId: 's1', key: 'a1', path: '/a1'),
  title: 'عنوان',
  coverUrl: '',
);

const EpisodeRef _ref = EpisodeRef(sourceId: 's1', animeKey: 'a1', key: 'e7');

DownloadCoordinator _coordinator({
  List<Episode>? episodes,
  List<ResolvedServer>? servers,
  _FakeService? service,
  bool online = true,
  DownloadPreferences prefs = const DownloadPreferences(),
}) {
  return DownloadCoordinator(
    loadEpisodes: (AnimeRef anime) async =>
        episodes ?? <Episode>[const Episode(ref: _ref, number: 7, title: 'حلقة')],
    checkServers: (EpisodeRef ref) async =>
        servers ??
        const <ResolvedServer>[
          ResolvedServer(
            streams: <ResolvedStream>[
              ResolvedStream(
                url: 'https://example.invalid/a.mp4',
                quality: '720p',
                format: VideoFormat.mp4,
                headers: <String, String>{},
              ),
            ],
          ),
        ],
    service: () async => service ?? _FakeService(),
    preferences: () => prefs,
    isOnline: () async => online,
  );
}

void main() {
  test('long press resolves a partial episode from the feed', () async {
    final _FakeService service = _FakeService();
    final DownloadCoordinator coordinator = _coordinator(service: service);
    Episode? resolved;
    final DownloadEpisodeActions actions = DownloadEpisodeActions(
      resolve: () => coordinator.prepareOptions(
        episodeRef: _ref,
        animeRef: _anime.ref,
        episodeNumber: 7,
        duration: const Duration(minutes: 24),
      ),
      quickDownload: (Episode episode) => coordinator.quickDownload(
        anime: _anime,
        episodeRef: episode.ref,
        episodeNumber: episode.number,
      ),
      openOptions: (Episode episode) async => resolved = episode,
      onLoading: () {},
      onError: (DownloadActionFailure failure) =>
          fail('unexpected failure ${failure.name}'),
      onStarted: () {},
      onExists: () {},
    );
    await actions.longPress();
    expect(resolved, isNotNull);
    expect(resolved!.number, 7);
    expect(resolved!.duration, const Duration(minutes: 24));
    expect(service.lastQuality, isNull, reason: 'opening options queues nothing');
  });

  test('tap resolves lazily and quick-downloads with the default quality',
      () async {
    final _FakeService service = _FakeService();
    final DownloadCoordinator coordinator = _coordinator(
      service: service,
      prefs: const DownloadPreferences(quality: DownloadQuality.p480),
    );
    int started = 0;
    final DownloadEpisodeActions actions = DownloadEpisodeActions(
      resolve: () => coordinator.prepareOptions(
        episodeRef: _ref,
        animeRef: _anime.ref,
        episodeNumber: 7,
      ),
      quickDownload: (Episode episode) => coordinator.quickDownload(
        anime: _anime,
        episodeRef: episode.ref,
        episodeNumber: episode.number,
      ),
      openOptions: (Episode episode) async => fail('tap must not open options'),
      onLoading: () {},
      onError: (DownloadActionFailure failure) =>
          fail('unexpected failure ${failure.name}'),
      onStarted: () => started++,
      onExists: () {},
    );
    await actions.tap();
    expect(started, 1);
    expect(service.lastQuality, DownloadQuality.p480);
  });

  test('each failure maps to its own typed reason and message key', () async {
    Future<DownloadActionFailure?> run({
      bool online = true,
      List<ResolvedServer>? servers,
      DownloadStart start = DownloadStart.started,
    }) async {
      final _FakeService service = _FakeService()..result = start;
      final DownloadCoordinator coordinator = _coordinator(
        service: service,
        online: online,
        servers: servers,
      );
      DownloadActionFailure? failure;
      final DownloadEpisodeActions actions = DownloadEpisodeActions(
        resolve: () => coordinator.prepareOptions(
          episodeRef: _ref,
          animeRef: _anime.ref,
          episodeNumber: 7,
        ),
        quickDownload: (Episode episode) => coordinator.quickDownload(
          anime: _anime,
          episodeRef: episode.ref,
          episodeNumber: episode.number,
        ),
        openOptions: (Episode episode) async {},
        onLoading: () {},
        onError: (DownloadActionFailure value) => failure = value,
        onStarted: () {},
        onExists: () {},
      );
      await actions.tap();
      return failure;
    }

    expect(await run(online: false), DownloadActionFailure.offline);
    expect(
      await run(servers: const <ResolvedServer>[]),
      DownloadActionFailure.noLinks,
    );
    expect(
      await run(start: DownloadStart.insufficientSpace),
      DownloadActionFailure.noSpace,
    );
    expect(
      await run(start: DownloadStart.failed),
      DownloadActionFailure.sourceUnavailable,
    );
    expect(await run(), isNull);
  });

  test('the work finishes after the popup closes', () async {
    final Completer<List<Episode>> episodes = Completer<List<Episode>>();
    final _FakeService service = _FakeService();
    final DownloadCoordinator coordinator = DownloadCoordinator(
      loadEpisodes: (AnimeRef anime) => episodes.future,
      checkServers: (EpisodeRef ref) async => const <ResolvedServer>[
        ResolvedServer(
          streams: <ResolvedStream>[
            ResolvedStream(
              url: 'https://example.invalid/a.mp4',
              quality: '720p',
              format: VideoFormat.mp4,
              headers: <String, String>{},
            ),
          ],
        ),
      ],
      service: () async => service,
      preferences: () => const DownloadPreferences(),
      isOnline: () async => true,
    );
    int started = 0;
    final DownloadEpisodeActions actions = DownloadEpisodeActions(
      resolve: () => coordinator.prepareOptions(
        episodeRef: _ref,
        animeRef: _anime.ref,
        episodeNumber: 7,
      ),
      quickDownload: (Episode episode) => coordinator.quickDownload(
        anime: _anime,
        episodeRef: episode.ref,
        episodeNumber: episode.number,
      ),
      openOptions: (Episode episode) async {},
      onLoading: () {},
      onError: (DownloadActionFailure failure) =>
          fail('unexpected failure ${failure.name}'),
      onStarted: () => started++,
      onExists: () {},
    );
    final Future<DownloadStart?> pending = actions.tap();
    // The originating popup is gone by now; nothing here uses its context.
    episodes.complete(<Episode>[const Episode(ref: _ref, number: 7)]);
    await pending;
    expect(started, 1);
  });
}
