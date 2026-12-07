import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/stream_resolver.dart';
import 'package:anilord/features/downloads/data/download_resume.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/downloads/data/download_store.dart';
import 'package:anilord/features/downloads/domain/download_conditions.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/downloads/domain/download_preferences.dart';

/// The device state, moved by the test.
class _FakeEnvironment implements DownloadEnvironment {
  DownloadConditions conditions = const DownloadConditions(wifiOnly: false);

  @override
  Stream<void> get changes => const Stream<void>.empty();

  @override
  Future<DownloadConditions> read(DownloadPreferences preferences) async =>
      conditions.copyWith(
        wifiOnly: preferences.wifiOnly,
        chargingOnly: preferences.chargingOnly,
        pauseOnLowBattery: preferences.pauseOnLowBattery,
      );
}

/// A tiny file host: ranges, ETag and a slow mode, so the engine can be
/// exercised end to end without a device or a real source.
class _Host {
  late HttpServer _server;
  final List<String> ranges = <String>[];
  final Uint8List body;
  bool slow = false;

  _Host(int size) : body = Uint8List.fromList(
    List<int>.generate(size, (int index) => index % 251),
  );

  String get url => 'http://127.0.0.1:${_server.port}/episode.mp4';

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen(_handle);
  }

  Future<void> stop() async => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final String range = request.headers.value(HttpHeaders.rangeHeader) ?? '';
    final String? ifRange = request.headers.value('if-range');
    ranges.add(range);
    if (ifRange != null && ifRange != '"v1"') {
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.set(HttpHeaders.etagHeader, '"v2"');
      request.response.headers.set('accept-ranges', 'bytes');
      request.response.contentLength = body.length;
      request.response.add(body);
      await request.response.close();
      return;
    }
    request.response.headers.set(HttpHeaders.etagHeader, '"v1"');
    request.response.headers.set('accept-ranges', 'bytes');
    if (range.isEmpty) {
      request.response.statusCode = HttpStatus.ok;
      request.response.contentLength = body.length;
      if (slow) {
        const int step = 32 * 1024;
        for (int offset = 0; offset < body.length; offset += step) {
          await Future<void>.delayed(const Duration(milliseconds: 40));
          request.response.add(
            body.sublist(offset, (offset + step).clamp(0, body.length)),
          );
          await request.response.flush();
        }
      } else {
        request.response.add(body);
      }
      await request.response.close();
      return;
    }

    final RegExpMatch match = RegExp(r'bytes=(\d+)-(\d*)').firstMatch(range)!;
    final int start = int.parse(match.group(1)!);
    final int end = match.group(2)!.isEmpty
        ? body.length - 1
        : int.parse(match.group(2)!);
    request.response.statusCode = HttpStatus.partialContent;
    request.response.headers.set(
      HttpHeaders.contentRangeHeader,
      'bytes $start-$end/${body.length}',
    );
    request.response.contentLength = end - start + 1;
    if (slow) {
      const int step = 16 * 1024;
      for (int offset = start; offset <= end; offset += step) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
        request.response.add(
          body.sublist(offset, (offset + step).clamp(0, end + 1)),
        );
        await request.response.flush();
      }
    } else {
      request.response.add(body.sublist(start, end + 1));
    }
    await request.response.close();
  }
}

const AnimeSummary _anime = AnimeSummary(
  ref: AnimeRef(sourceId: 's', key: 'a'),
  title: 'Work',
  coverUrl: '',
  bannerUrl: null,
);

Episode _episode(int number) => Episode(
  ref: EpisodeRef(sourceId: 's', animeKey: 'a', key: 'e$number'),
  number: number,
  title: null,
);

void main() {
  late Directory dir;
  late _Host host;
  late _FakeEnvironment environment;
  late Box<dynamic> box;
  late DownloadStore store;
  late DownloadPreferences prefs;
  late HttpDownloadService service;

  Future<void> pumpUntil(bool Function() check, {int tries = 120}) async {
    for (int index = 0; index < tries; index++) {
      if (check()) return;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    fail(
      'condition never became true: '
      '${service.items.map((DownloadItem i) => '${i.id}:${i.status.name}'
          ':${i.failure ?? '-'}:${(i.progress * 100).round()}').join(', ')}',
    );
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('download_engine_test');
    Hive.init(dir.path);
    box = await Hive.openBox<dynamic>('downloads');
    await box.clear();
    store = DownloadStore(box, dir, scope: 'user:a');
    environment = _FakeEnvironment();
    prefs = const DownloadPreferences(wifiOnly: false, showInGallery: false, notifications: false);
    service = HttpDownloadService(
      store: store,
      repository: () => throw UnimplementedError(),
      preferences: () => prefs,
      localize: () => lookupAppLocalizations(const Locale('en')),
      environment: environment,
    );
  });

  tearDown(() async {
    service.dispose();
    await host.stop();
    await Hive.close();
    try {
      await dir.delete(recursive: true);
    } on Object {
      // Already gone.
    }
  });

  Future<List<ResolvedServer>> resolver(
    EpisodeRef ref, {
    bool refresh = false,
  }) async {
    return <ResolvedServer>[
      ResolvedServer(
        streams: <ResolvedStream>[
          ResolvedStream(
            url: host.url,
            quality: '360p',
            format: VideoFormat.mp4,
            headers: const <String, String>{},
            length: host.body.length,
            supportsRanges: true,
            etag: '"v1"',
          ),
        ],
      ),
    ];
  }

  group('download engine', () {
    test('an episode downloads to one playable file', () async {
      host = _Host(64 * 1024);
      await host.start();
      service = HttpDownloadService(
        store: store,
        repository: () => throw UnimplementedError(),
        preferences: () => prefs,
        localize: () => lookupAppLocalizations(const Locale('en')),
        environment: environment,
        resolver: resolver,
      );
      await service.begin();

      final DownloadStart started = await service.start(
        anime: _anime,
        episode: _episode(1),
      );
      expect(started, DownloadStart.started);

      await pumpUntil(
        () => service.items.any(
          (DownloadItem item) => item.status == DownloadStatus.completed,
        ),
      );
      final DownloadItem done = service.items.single;
      expect(done.localPath, isNotNull);
      final File file = File(done.localPath!);
      expect(await file.exists(), isTrue);
      expect(await file.length(), host.body.length);
      expect(done.progress, 1);
    });

    test('a paused range download fetches only the missing range', () async {
      const int total = 8 * 1024 * 1024;
      host = _Host(total);
      await host.start();
      service = HttpDownloadService(
        store: store,
        repository: () => throw UnimplementedError(),
        preferences: () => prefs,
        localize: () => lookupAppLocalizations(const Locale('en')),
        environment: environment,
        resolver: resolver,
      );
      await service.begin();

      final Episode episode = _episode(2);
      final String id = downloadIdFor(episode.ref);
      final Directory folder = store.folderFor(id);
      await folder.create(recursive: true);
      // The first range arrived before the app was killed.
      final List<ByteRange> plan = planChunks(total: total, workers: 4);
      final File first = File('${folder.path}/chunk_000.part');
      await first.writeAsBytes(host.body.sublist(0, plan[0].length));
      await box.put(
        id,
        newDownloadItem(
          anime: _anime,
          episode: episode,
          quality: '360p',
          accountScope: 'user:a',
        ).copyWith(
          status: DownloadStatus.queued,
          resume: Mp4Resume(
            length: total,
            chunkCount: plan.length,
            etag: '"v1"',
            done: const <int>{0},
          ).toJson(),
        ).toJson(),
      );
      service.restore();

      await service.start(anime: _anime, episode: episode);
      await pumpUntil(
        () => service.items.any(
          (DownloadItem item) => item.status == DownloadStatus.completed,
        ),
      );

      // Chunk 0 was never requested again: the ranges start at the second one.
      final List<String> used = host.ranges
          .where((String value) => value.isNotEmpty)
          .toList();
      expect(used, isNotEmpty);
      expect(used.any((String value) => value.startsWith('bytes=0-')), isFalse);
      final DownloadItem done = service.items.single;
      expect(await File(done.localPath!).length(), total);
    });

    test('Wi-Fi only waits, then resumes by itself when the network returns',
        () async {
      host = _Host(64 * 1024);
      await host.start();
      prefs = const DownloadPreferences(wifiOnly: true, showInGallery: false, notifications: false);
      environment.conditions = const DownloadConditions(
        onWifi: false,
        wifiOnly: true,
      );
      service = HttpDownloadService(
        store: store,
        repository: () => throw UnimplementedError(),
        preferences: () => prefs,
        localize: () => lookupAppLocalizations(const Locale('en')),
        environment: environment,
        resolver: resolver,
      );
      await service.begin();

      await service.start(anime: _anime, episode: _episode(3));
      await pumpUntil(
        () => service.items.any(
          (DownloadItem item) => item.status == DownloadStatus.waitingForWifi,
        ),
      );
      expect(host.ranges, isEmpty, reason: 'nothing is fetched on mobile data');

      environment.conditions = const DownloadConditions(
        onWifi: true,
        wifiOnly: true,
      );
      service.applyPreferences(prefs);

      await pumpUntil(
        () => service.items.any(
          (DownloadItem item) => item.status == DownloadStatus.completed,
        ),
      );
      expect(host.ranges, isNotEmpty);
    });

    test('the concurrency setting runs one transfer at a time', () async {
      host = _Host(96 * 1024);
      host.slow = true;
      await host.start();
      prefs = const DownloadPreferences(
        wifiOnly: false,
        showInGallery: false,
        notifications: false,
        concurrentDownloads: 1,
      );
      service = HttpDownloadService(
        store: store,
        repository: () => throw UnimplementedError(),
        preferences: () => prefs,
        localize: () => lookupAppLocalizations(const Locale('en')),
        environment: environment,
        resolver: resolver,
      );
      await service.begin();

      await service.startMany(
        anime: _anime,
        episodes: <Episode>[_episode(1), _episode(2), _episode(3)],
      );
      int peak = 0;
      // Generous under a loaded suite; the loop stops as soon as the batch is
      // done, so a healthy run costs a second.
      for (int index = 0; index < 1000; index++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final int running = service.items
            .where((DownloadItem item) => item.status.isRunning)
            .length;
        if (running > peak) peak = running;
        if (service.items.every(
          (DownloadItem item) => item.status == DownloadStatus.completed,
        )) {
          break;
        }
      }

      expect(peak, 1, reason: 'one transfer at a time');
      // The season runs 1, 2, 3: the queue order, not the write order.
      expect(
        service.items.every(
          (DownloadItem item) => item.status == DownloadStatus.completed,
        ),
        isTrue,
        reason: service.items
            .map((DownloadItem i) => '${i.episodeNumber}:${i.status.name}')
            .join(', '),
      );
    });
  });
}
