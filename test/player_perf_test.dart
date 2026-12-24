import 'dart:async';
import 'dart:typed_data';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/sources/stream_resolver.dart';
import 'package:anilord/features/player/domain/player_buffer_profile.dart';
import 'package:anilord/features/player/domain/player_session_guard.dart';
import 'package:audio_session/audio_session.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _MediaAdapter implements HttpClientAdapter {
  final Map<String, Duration> delays = <String, Duration>{};
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    final String path = options.uri.path;
    if (delays.containsKey(path)) {
      await Future<void>.delayed(delays[path]!);
    }
    return ResponseBody.fromString(
      '',
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>['video/mp4'],
        Headers.contentLengthHeader: <String>['1000'],
        'accept-ranges': <String>['bytes'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

VideoServer _server(String host) => VideoServer(
  streams: <VideoStream>[
    VideoStream(
      url: 'https://$host/a.mp4',
      quality: '720p',
      format: VideoFormat.mp4,
    ),
  ],
);

const EpisodeRef _episode = EpisodeRef(sourceId: 's', animeKey: 'a', key: 'e1');

void main() {
  test('adaptive buffer profiles: small on low memory, old values only on roomy devices', () {
    final PlayerBufferProfile low = choosePlayerBufferProfile(
      totalRamMb: 1500,
      lowRamDevice: false,
    );
    expect(low.tier, BufferTier.low);
    expect(low.bufferBytes, lessThan(PlayerBufferLimits.generousBufferBytes));
    expect(low.demuxerMaxBytes, lessThan(PlayerBufferLimits.generousDemuxerMaxBytes));

    final PlayerBufferProfile lowFlagged = choosePlayerBufferProfile(
      totalRamMb: 6000,
      lowRamDevice: true,
    );
    expect(lowFlagged.tier, BufferTier.low);

    final PlayerBufferProfile balanced = choosePlayerBufferProfile(
      totalRamMb: 3000,
      lowRamDevice: false,
    );
    expect(balanced.tier, BufferTier.balanced);
    expect(balanced.bufferBytes, PlayerBufferLimits.balancedBufferBytes);

    final PlayerBufferProfile generous = choosePlayerBufferProfile(
      totalRamMb: 8000,
      lowRamDevice: false,
    );
    expect(generous.tier, BufferTier.generous);
    expect(generous.bufferBytes, 64 * 1024 * 1024);
    expect(generous.demuxerMaxBytes, 32 * 1024 * 1024);
    expect(generous.demuxerBackBytes, 16 * 1024 * 1024);
    expect(generous.cacheSecs, 20);
    expect(generous.readaheadSecs, 15);
  });

  test('weak connections keep more read-ahead and cache time even on low memory', () {
    final PlayerBufferProfile weak = choosePlayerBufferProfile(
      totalRamMb: 1500,
      lowRamDevice: false,
      bitrateKbps: 800,
    );
    expect(weak.weakNetwork, isTrue);
    expect(
      weak.readaheadSecs,
      PlayerBufferLimits.lowReadaheadSecs + PlayerBufferLimits.weakReadaheadBonusSecs,
    );
    expect(
      weak.cacheSecs,
      PlayerBufferLimits.lowCacheSecs + PlayerBufferLimits.weakCacheBonusSecs,
    );
    expect(weak.readaheadSecs, greaterThan(PlayerBufferLimits.lowReadaheadSecs));

    final PlayerBufferProfile good = choosePlayerBufferProfile(
      totalRamMb: 8000,
      lowRamDevice: false,
      bitrateKbps: 8000,
    );
    expect(good.weakNetwork, isFalse);
    expect(good.readaheadSecs, lessThan(PlayerBufferLimits.generousReadaheadSecs));

    final PlayerBufferProfile saver = choosePlayerBufferProfile(
      totalRamMb: 8000,
      lowRamDevice: false,
      dataSaver: true,
    );
    expect(saver.dataSaver, isTrue);
    expect(saver.bufferBytes, lessThanOrEqualTo(PlayerBufferLimits.dataSaverBufferCapBytes));
    expect(saver.demuxerMaxBytes, lessThanOrEqualTo(PlayerBufferLimits.dataSaverDemuxerCapBytes));
  });

  test('probe timeout is shorter on good links and bounded on weak ones', () {
    expect(probeTimeoutForKbps(0), PlayerBufferLimits.normalProbeTimeout);
    expect(probeTimeoutForKbps(8000), PlayerBufferLimits.goodProbeTimeout);
    expect(probeTimeoutForKbps(800), PlayerBufferLimits.weakProbeTimeout);
    expect(probeTimeoutForKbps(2500), PlayerBufferLimits.normalProbeTimeout);
  });

  test('resolver returns the first verified server immediately and streams the rest', () async {
    final _MediaAdapter adapter = _MediaAdapter();
    adapter.delays['/b.mp4'] = const Duration(milliseconds: 120);
    final Dio dio = Dio(BaseOptions(baseUrl: 'https://media.test'));
    dio.httpClientAdapter = adapter;
    final StreamResolver resolver = StreamResolver(
      load: (EpisodeRef ref) async => <VideoServer>[
        _server('media.test'),
        const VideoServer(
          streams: <VideoStream>[
            VideoStream(
              url: 'https://slow.test/b.mp4',
              quality: '1080p',
              format: VideoFormat.mp4,
            ),
          ],
        ),
      ],
      dio: dio,
    );
    final List<(int, bool)> updates = <(int, bool)>[];
    final Stopwatch watch = Stopwatch()..start();
    final List<ResolvedServer> first = await resolver.resolve(
      _episode,
      onUpdate: (List<ResolvedServer> partial, bool done) =>
          updates.add((partial.length, done)),
    );
    watch.stop();
    // The fast server starts playback without waiting for the slow one.
    expect(first, hasLength(1));
    expect(watch.elapsedMilliseconds, lessThan(120));
    expect(updates.first, (1, false));

    await Future<void>.delayed(const Duration(milliseconds: 220));
    expect(updates.last, (2, true));
    expect(updates.any((u) => u == (2, true)), isTrue);

    // The completed answer is cached and reused without new HTTP calls.
    final int callsBefore = adapter.calls;
    final List<ResolvedServer> cached = await resolver.resolve(_episode);
    expect(cached, hasLength(2));
    expect(adapter.calls, callsBefore);
  });

  test('resolver probe timeout is bounded and drops a server that never answers in time', () async {
    final _MediaAdapter adapter = _MediaAdapter();
    adapter.delays['/a.mp4'] = const Duration(milliseconds: 400);
    final Dio dio = Dio(BaseOptions(baseUrl: 'https://media.test'));
    dio.httpClientAdapter = adapter;
    final StreamResolver resolver = StreamResolver(
      load: (EpisodeRef ref) async => <VideoServer>[_server('slow.test')],
      dio: dio,
    );
    final Stopwatch watch = Stopwatch()..start();
    final List<ResolvedServer> result = await resolver.resolve(
      _episode,
      probeTimeout: const Duration(milliseconds: 40),
    );
    watch.stop();
    expect(result, isEmpty);
    expect(watch.elapsedMilliseconds, lessThan(700));
  });

  test('audio session release removes listeners and deactivates focus every time', () async {
    final _FakeAudioHandle handle = _FakeAudioHandle();
    final PlayerAudioSession audio = PlayerAudioSession(
      session: () async => handle,
    );
    final List<bool> interruptions = <bool>[];
    int noisy = 0;
    final bool acquired = await audio.acquire(
      onInterrupt: interruptions.add,
      onNoisy: () => noisy++,
    );
    expect(acquired, isTrue);
    expect(audio.active, isTrue);
    expect(handle.configured, 1);
    expect(handle.activeChanges, <bool>[true]);

    handle.emitInterruption(
      AudioInterruptionEvent(true, AudioInterruptionType.pause),
    );
    handle.emitInterruption(
      AudioInterruptionEvent(false, AudioInterruptionType.pause),
    );
    handle.emitNoisy();
    await Future<void>.delayed(Duration.zero);
    expect(interruptions, <bool>[true, false]);
    expect(noisy, 1);

    await audio.release();
    expect(audio.active, isFalse);
    expect(handle.activeChanges, <bool>[true, false]);
    expect(audio.setActiveFalseCount, 1);
    expect(handle.interruptionController.hasListener, isFalse);
    expect(handle.noisyController.hasListener, isFalse);

    // Further releases and events after release do nothing.
    handle.emitInterruption(
      AudioInterruptionEvent(true, AudioInterruptionType.pause),
    );
    await audio.release();
    expect(audio.setActiveFalseCount, 1);
    expect(interruptions, <bool>[true, false]);
    await handle.dispose();
  });

  test('single engine guard allows one live engine and recovers after release', () {
    final SingleEngineGuard guard = SingleEngineGuard();
    guard.engineCreated();
    expect(guard.live, 1);
    expect(guard.created, 1);
    expect(guard.engineCreated, throwsStateError);
    guard.engineReleased();
    expect(guard.live, 0);
    expect(guard.disposed, 1);
    guard.engineCreated();
    expect(guard.live, 1);
    expect(guard.created, 2);
  });
}

class _FakeAudioHandle implements PlayerAudioHandle {
  final StreamController<AudioInterruptionEvent> interruptionController =
      StreamController<AudioInterruptionEvent>.broadcast();
  final StreamController<void> noisyController =
      StreamController<void>.broadcast();
  final List<bool> activeChanges = <bool>[];
  int configured = 0;

  void emitInterruption(AudioInterruptionEvent event) =>
      interruptionController.add(event);
  void emitNoisy() => noisyController.add(null);
  Future<void> dispose() async {
    await interruptionController.close();
    await noisyController.close();
  }

  @override
  Stream<AudioInterruptionEvent> get interruptions =>
      interruptionController.stream;

  @override
  Stream<void> get noisy => noisyController.stream;

  @override
  Future<void> configureMusic() async => configured++;

  @override
  Future<void> setActive(bool active) async => activeChanges.add(active);
}
