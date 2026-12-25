import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/stream_resolver.dart';
import 'package:anilord/features/downloads/data/download_notifications.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/downloads/data/download_store.dart';
import 'package:anilord/features/downloads/data/media_library.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/downloads/domain/download_preferences.dart';
import 'package:anilord/features/downloads/domain/download_rules.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

final AppLocalizations _ar = lookupAppLocalizations(const Locale('ar'));

DownloadPreferences _prefs({
  bool wifiOnly = false,
  int concurrent = 1,
  bool notifications = false,
}) => DownloadPreferences(
  quality: DownloadQuality.p720,
  fallbackQuality: DownloadQuality.p480,
  wifiOnly: wifiOnly,
  concurrentDownloads: concurrent,
  showInGallery: false,
  notifications: notifications,
  autoResume: true,
);

Uint8List makeMp4(int size, {int salt = 1}) {
  final Uint8List bytes = Uint8List(size);
  // A valid MP4 `ftyp` box signature at offset 4.
  const List<int> head = <int>[
    0,
    0,
    0,
    0x18,
    0x66,
    0x74,
    0x79,
    0x70,
    0x69,
    0x73,
    0x6f,
    0x6d,
  ];
  for (int i = 0; i < size; i++) {
    bytes[i] = i < head.length ? head[i] : ((i * 31 + 7 + salt) & 0xff);
  }
  return bytes;
}

int checksum(List<int> bytes) {
  int hash = 0xcbf29ce484222325;
  for (final int b in bytes) {
    hash ^= b;
    hash = (hash * 0x100000001b3) & 0xffffffffffffffff;
  }
  return hash;
}

class _FakeMediaLibrary extends MediaLibrary {
  const _FakeMediaLibrary();

  @override
  Future<bool> requestAccess() async => true;

  @override
  Future<LibraryFile?> publish({
    required String path,
    required String displayName,
    required String title,
    required String mimeType,
    required String album,
  }) async => LibraryFile(uri: 'content://test', path: path);

  @override
  Future<bool> remove(String? uri) async => true;

  @override
  Future<bool> mergeSegments({
    required String outputPath,
    required List<HlsSegmentSource> segments,
    String? initPath,
  }) async {
    final IOSink sink = File(outputPath).openWrite();
    try {
      if (initPath != null) {
        final File init = File(initPath);
        if (await init.exists()) await sink.addStream(init.openRead());
      }
      for (final HlsSegmentSource segment in segments) {
        final File file = File(segment.path);
        if (!await file.exists()) return false;
        await sink.addStream(file.openRead());
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    return true;
  }
}

class _TestServer {
  _TestServer._(this._server, this.handler);

  final HttpServer _server;
  final Future<void> Function(HttpRequest request) handler;
  final List<String> ranges = <String>[];
  final List<String> paths = <String>[];

  String get base => 'http://127.0.0.1:${_server.port}';

  static Future<_TestServer> start(
    Future<void> Function(HttpRequest request) handler,
  ) async {
    final HttpServer server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    late final _TestServer wrapper;
    wrapper = _TestServer._(server, handler);
    server.listen((HttpRequest request) async {
      final String? range = request.headers.value(HttpHeaders.rangeHeader);
      if (range != null) wrapper.ranges.add(range);
      wrapper.paths.add(request.uri.path);
      try {
        await handler(request);
      } on Object {
        try {
          await request.response.close();
        } on Object {
          // The client may have cancelled the request.
        }
      }
    });
    return wrapper;
  }

  Future<void> close() => _server.close(force: true);
}

Future<void> _serveRange(
  HttpRequest request,
  List<int> body, {
  bool ranges = true,
  Duration delay = Duration.zero,
  int chunk = 64 * 1024,
  int? maxBytes,
  Random? random,
  int maxJitterMs = 0,
}) async {
  final String? rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
  int start = 0;
  int end = body.length - 1;
  bool partial = false;
  if (ranges &&
      rangeHeader != null &&
      rangeHeader.startsWith('bytes=') &&
      rangeHeader.contains('-')) {
    final List<String> parts = rangeHeader
        .substring('bytes='.length)
        .split('-');
    final int? requestedStart = int.tryParse(parts[0]);
    final int? requestedEnd = parts.length > 1 && parts[1].isNotEmpty
        ? int.tryParse(parts[1])
        : body.length - 1;
    if (requestedStart != null && requestedEnd != null) {
      start = requestedStart.clamp(0, body.length - 1);
      end = requestedEnd.clamp(start, body.length - 1);
      partial = true;
    }
  }
  int count = end - start + 1;
  if (maxBytes != null && count > maxBytes) count = maxBytes;
  request.response.statusCode = partial ? HttpStatus.partialContent : 200;
  request.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
  request.response.headers.set(
    HttpHeaders.contentTypeHeader,
    'video/mp4',
  );
  if (partial) {
    request.response.headers.set(
      HttpHeaders.contentRangeHeader,
      'bytes $start-$end/${body.length}',
    );
  }
  // Announce the full requested length so an early close is detected as a
  // truncated response by the client.
  request.response.headers.set(
    HttpHeaders.contentLengthHeader,
    (end - start + 1).toString(),
  );
  final IOSink sink = request.response;
  int written = 0;
  try {
    for (int offset = start; offset <= end && written < count; offset += chunk) {
      final int until = min(
        end + 1,
        min(offset + chunk, start + count),
      );
      sink.add(body.sublist(offset, until));
      written += until - offset;
      await sink.flush();
      if (delay > Duration.zero) await Future<void>.delayed(delay);
      if (random != null && maxJitterMs > 0) {
        await Future<void>.delayed(Duration(milliseconds: random.nextInt(maxJitterMs + 1)));
      }
    }
    await sink.close();
  } on Object {
    // A cancelled request closes the socket; nothing else to clean.
  }
}

/// Serves a complete 0-0 probe, then sends [headBytes] of a range request and
/// waits on [gate]. This makes "pause while ranges are partial" deterministic
/// instead of depending on how fast the test machine is.
Future<void> _serveGated(
  HttpRequest request,
  List<int> body, {
  required int headBytes,
  required Future<void> gate,
}) async {
  final String? rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
  if (rangeHeader == null || !rangeHeader.startsWith('bytes=')) {
    await _serveRange(request, body);
    return;
  }
  final List<String> parts = rangeHeader.substring('bytes='.length).split('-');
  final int start = int.parse(parts[0]).clamp(0, body.length - 1);
  final int end = (parts.length > 1 && parts[1].isNotEmpty
          ? int.parse(parts[1])
          : body.length - 1)
      .clamp(start, body.length - 1);
  request.response.statusCode = HttpStatus.partialContent;
  request.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
  request.response.headers.set(HttpHeaders.contentTypeHeader, 'video/mp4');
  request.response.headers.set(
    HttpHeaders.contentRangeHeader,
    'bytes $start-$end/${body.length}',
  );
  request.response.headers.set(
    HttpHeaders.contentLengthHeader,
    (end - start + 1).toString(),
  );
  final int headEnd = min(end + 1, start + headBytes);
  request.response.add(body.sublist(start, headEnd));
  await request.response.flush();
  await gate;
  try {
    await request.response.close();
  } on Object {
    // The client already paused and closed the socket.
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late Box<dynamic> box;
  late DownloadStore store;
  final List<_TestServer> servers = <_TestServer>[];
  final List<DownloadItem> seededItems = <DownloadItem>[];

  setUp(() async {
    // TestWidgetsFlutterBinding installs a mock HttpClient that returns 400;
    // these tests use a real local in-process server on loopback only.
    HttpOverrides.global = null;
    dir = await Directory.systemTemp.createTemp('download_engine_test');
    Hive.init(dir.path);
    box = await Hive.openBox<dynamic>('downloads');
    store = DownloadStore(box, dir);
    SharedPreferences.setMockInitialValues(<String, Object>{
      downloadIntegrityCheckKey: true,
    });
    seededItems.clear();
  });

  tearDown(() async {
    for (final _TestServer server in servers) {
      await server.close();
    }
    servers.clear();
    try {
      store.dispose();
    } on Object {
      // A test may have disposed it already.
    }
    await Hive.close();
    try {
      await dir.delete(recursive: true);
    } on Object {
      // The temporary folder may already be gone.
    }
  });

  Episode episode(String key, {int number = 1}) => Episode(
    ref: EpisodeRef(sourceId: 's', animeKey: 'a', key: key),
    number: number,
  );

  AnimeSummary anime() => const AnimeSummary(
    ref: AnimeRef(sourceId: 's', key: 'a'),
    title: 'Anime',
    coverUrl: '',
    bannerUrl: null,
  );

  ResolvedStream stream(
    String url, {
    required int length,
    bool ranges = true,
    VideoFormat format = VideoFormat.mp4,
  }) => ResolvedStream(
    url: url,
    quality: '720p',
    format: format,
    headers: const <String, String>{},
    length: length,
    supportsRanges: ranges,
  );

  HttpDownloadService buildService({
    required DownloadResolver resolver,
    DownloadStore? withStore,
    DownloadPreferences? preferences,
    MediaLibrary media = const _FakeMediaLibrary(),
    DownloadNotifications notifications = const DownloadNotifications(),
    Future<Directory> Function(DownloadStorageLocation)? resolveStorageRoot,
  }) {
    return HttpDownloadService(
      store: withStore ?? store,
      repository: () => throw UnimplementedError(),
      preferences: () => preferences ?? _prefs(),
      localize: () => _ar,
      mediaLibrary: media,
      notifications: notifications,
      resolveOverride: resolver,
      resolveStorageRoot: resolveStorageRoot,
    );
  }

  Future<_TestServer> server(
    Future<void> Function(HttpRequest request) handler,
  ) async {
    final _TestServer started = await _TestServer.start(handler);
    servers.add(started);
    return started;
  }

  Future<void> waitFor(
    bool Function() condition, {
    Duration timeout = const Duration(seconds: 25),
    String reason = 'condition',
  }) async {
    final DateTime end = DateTime.now().add(timeout);
    while (!condition()) {
      if (DateTime.now().isAfter(end)) fail('Timed out waiting for $reason');
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
  }

  DownloadItem? find(DownloadService service, String id) {
    for (final DownloadItem item in service.items) {
      if (item.id == id) return item;
    }
    return null;
  }

  group('DOWN-01 split correctness', () {
    test(
      '8 MB split with 4 workers equals the source byte for byte, with random timing',
      () async {
        final Uint8List body = makeMp4(8 * 1024 * 1024);
        final Random random = Random(11);
        final _TestServer http = await server((HttpRequest request) {
          return _serveRange(
            request,
            body,
            delay: const Duration(milliseconds: 1),
            chunk: 64 * 1024,
            random: random,
            maxJitterMs: 2,
          );
        });
        final HttpDownloadService service = buildService(
          resolver: (EpisodeRef ref, {bool refresh = false}) async =>
              <ResolvedServer>[
                ResolvedServer(
                  streams: <ResolvedStream>[
                    stream('${http.base}/video.mp4', length: body.length),
                  ],
                ),
              ],
        );
        addTearDown(service.dispose);
        final Episode ep = episode('split-1');
        final String id = downloadIdFor(ep.ref);
        await service.start(anime: anime(), episode: ep);
        await waitFor(
          () => find(service, id)?.status == DownloadStatus.completed,
          reason: 'split completion',
        );
        final DownloadItem done = find(service, id)!;
        final Uint8List out = await File(done.localPath!).readAsBytes();
        expect(out.length, body.length);
        expect(checksum(out), checksum(body));
        expect(done.ranges.length, 4);
        for (final DownloadRange range in done.ranges) {
          expect(range.done, range.length);
        }
        expect(
          http.ranges.where((String r) => r.startsWith('bytes=')).length,
          greaterThanOrEqualTo(4),
        );
      },
      timeout: const Timeout(Duration(seconds: 40)),
    );
  });

  group('DOWN-01/DOWN-02 kill, resume and range bookkeeping', () {
    test(
      'pause mid-transfer resumes each partial range at its exact byte',
      () async {
        final Uint8List body = makeMp4(8 * 1024 * 1024, salt: 3);
        final Completer<void> release = Completer<void>();
        bool gated = true;
        final _TestServer http = await server((HttpRequest request) {
          if (gated) {
            return _serveGated(
              request,
              body,
              headBytes: 256 * 1024,
              gate: release.future,
            );
          }
          return _serveRange(request, body, chunk: 64 * 1024);
        });
        final HttpDownloadService service = buildService(
          resolver: (EpisodeRef ref, {bool refresh = false}) async =>
              <ResolvedServer>[
                ResolvedServer(
                  streams: <ResolvedStream>[
                    stream('${http.base}/v.mp4', length: body.length),
                  ],
                ),
              ],
        );
        final Episode ep = episode('range-resume');
        final String id = downloadIdFor(ep.ref);
        await service.start(anime: anime(), episode: ep);
        await waitFor(() {
          for (int i = 0; i < 4; i++) {
            final File part = File('${store.folderFor(id).path}/video.part.$i');
            if (!part.existsSync() || part.lengthSync() < 64 * 1024) {
              return false;
            }
          }
          return true;
        }, reason: 'partial range part files');
        // Pause while all ranges are still in flight.
        await service.pause(id);
        await Future<void>.delayed(const Duration(milliseconds: 80));
        release.complete();
        final DownloadItem paused = find(service, id)!;
        expect(paused.status, DownloadStatus.paused);
        final List<DownloadRange> layout = paused.ranges;
        expect(layout.length, 4);
        final Map<int, int> partialSizes = <int, int>{};
        for (int i = 0; i < layout.length; i++) {
          final File part = File('${store.folderFor(id).path}/video.part.$i');
          final int size = await part.exists() ? await part.length() : 0;
          expect(size, lessThanOrEqualTo(layout[i].length));
          if (size > 0) partialSizes[i] = size;
        }
        expect(partialSizes.length, 4);
        gated = false;
        service.dispose();
        final int firstHalfRanges = http.ranges.length;
        final DownloadStore nextStore = DownloadStore(box, dir);
        store = nextStore;
        final HttpDownloadService resumed = buildService(
          withStore: nextStore,
          resolver: (EpisodeRef ref, {bool refresh = false}) async =>
              <ResolvedServer>[
                ResolvedServer(
                  streams: <ResolvedStream>[
                    stream('${http.base}/v.mp4', length: body.length),
                  ],
                ),
              ],
        );
        addTearDown(resumed.dispose);
        await resumed.begin();
        await resumed.resume(id);
        await waitFor(
          () => find(resumed, id)?.status == DownloadStatus.completed,
          reason: 'resumed completion',
        );
        final Uint8List out = await File(find(resumed, id)!.localPath!)
            .readAsBytes();
        expect(checksum(out), checksum(body));
        final List<String> secondHalf = http.ranges.skip(firstHalfRanges).toList();
        for (final MapEntry<int, int> entry in partialSizes.entries) {
          final DownloadRange range = layout[entry.key];
          if (entry.value >= range.length) continue;
          final int expectedStart = range.start + entry.value;
          expect(
            secondHalf.any(
              (String header) =>
                  header == 'bytes=$expectedStart-${range.end}',
            ),
            isTrue,
            reason: 'range ${entry.key} should resume at $expectedStart',
          );
        }
        final DownloadItem done = find(resumed, id)!;
        expect(done.ranges.length, 4);
        for (final DownloadRange range in done.ranges) {
          expect(range.done, range.length);
        }
      },
      timeout: const Timeout(Duration(seconds: 40)),
    );

    test(
      'hard stop with no cleanup resumes from the part files and matches the source',
      () async {
        final Uint8List body = makeMp4(4 * 1024 * 1024, salt: 5);
        final Completer<void> never = Completer<void>();
        final _TestServer slow = await server((HttpRequest request) {
          return _serveGated(
            request,
            body,
            headBytes: 256 * 1024,
            gate: never.future.timeout(
              const Duration(seconds: 2),
              onTimeout: () {},
            ),
          );
        });
        final Episode ep = episode('hard-stop');
        final String id = downloadIdFor(ep.ref);
        final HttpDownloadService first = buildService(
          resolver: (EpisodeRef ref, {bool refresh = false}) async =>
              <ResolvedServer>[
                ResolvedServer(
                  streams: <ResolvedStream>[
                    stream('${slow.base}/v.mp4', length: body.length),
                  ],
                ),
              ],
        );
        await first.start(anime: anime(), episode: ep);
        await waitFor(() {
          for (int i = 0; i < 2; i++) {
            final File part = File('${store.folderFor(id).path}/video.part.$i');
            if (!part.existsSync() || part.lengthSync() < 64 * 1024) {
              return false;
            }
          }
          return true;
        }, reason: 'partial data before hard stop');
        // Simulate process death: no pause state write, no cleanup.
        first.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 120));
        final _TestServer fast = await server((HttpRequest request) {
          return _serveRange(request, body);
        });
        final DownloadStore nextStore = DownloadStore(box, dir);
        store = nextStore;
        final HttpDownloadService second = buildService(
          withStore: nextStore,
          resolver: (EpisodeRef ref, {bool refresh = false}) async =>
              <ResolvedServer>[
                ResolvedServer(
                  streams: <ResolvedStream>[
                    stream('${fast.base}/v.mp4', length: body.length),
                  ],
                ),
              ],
        );
        addTearDown(second.dispose);
        await second.begin();
        await waitFor(
          () => find(second, id)?.status == DownloadStatus.completed,
          reason: 'hard-stop resume completion',
        );
        final Uint8List out = await File(find(second, id)!.localPath!)
            .readAsBytes();
        expect(checksum(out), checksum(body));
        final DownloadItem done = find(second, id)!;
        expect(done.ranges.every((DownloadRange r) => r.isComplete), isTrue);
      },
      timeout: const Timeout(Duration(seconds: 40)),
    );

    test(
      'a preallocated full-length part full of zeros is never accepted as complete',
      () async {
        final Uint8List body = makeMp4(4 * 1024 * 1024, salt: 9);
        final Episode ep = episode('prealloc');
        final String id = downloadIdFor(ep.ref);
        final DownloadItem queued = newDownloadItem(
          anime: anime(),
          episode: ep,
          quality: '720p',
        ).copyWith(
          status: DownloadStatus.downloading,
          totalBytes: body.length,
          downloadedBytes: body.length,
          progress: 1,
        );
        await store.put(queued);
        final Directory folder = store.folderFor(id);
        await folder.create(recursive: true);
        // Old buggy engine: full-length preallocated file with zeros.
        await File('${folder.path}/video.part').writeAsBytes(
          Uint8List(body.length),
          flush: true,
        );
        final _TestServer http = await server((HttpRequest request) {
          return _serveRange(request, body);
        });
        final DownloadStore nextStore = DownloadStore(box, dir);
        store = nextStore;
        final HttpDownloadService service = buildService(
          withStore: nextStore,
          resolver: (EpisodeRef ref, {bool refresh = false}) async =>
              <ResolvedServer>[
                ResolvedServer(
                  streams: <ResolvedStream>[
                    stream('${http.base}/v.mp4', length: body.length),
                  ],
                ),
              ],
        );
        addTearDown(service.dispose);
        await service.begin();
        await waitFor(
          () => find(service, id)?.status == DownloadStatus.completed,
          reason: 'preallocated re-download',
        );
        final Uint8List out = await File(find(service, id)!.localPath!)
            .readAsBytes();
        expect(out.length, body.length);
        expect(checksum(out), checksum(body));
        expect(checksum(out), isNot(checksum(Uint8List(body.length))));
      },
      timeout: const Timeout(Duration(seconds: 40)),
    );
  });

  group('server without range support', () {
    test(
      'falls back to one stream and resume restarts only that file',
      () async {
        final Uint8List body = makeMp4(4 * 1024 * 1024, salt: 13);
        bool heldFirstStream = false;
        final Completer<void> release = Completer<void>();
        addTearDown(() {
          if (!release.isCompleted) release.complete();
        });
        final _TestServer http = await server((HttpRequest request) async {
          final String? range = request.headers.value(HttpHeaders.rangeHeader);
          final bool isRangeProbe =
              range != null && range.startsWith('bytes=');
          if (!isRangeProbe && !heldFirstStream) {
            // Hold the first full transfer after some bytes so the pause always
            // happens while the file is partial, independent of machine speed.
            heldFirstStream = true;
            request.response.statusCode = HttpStatus.ok;
            request.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
            request.response.headers.set(
              HttpHeaders.contentTypeHeader,
              'video/mp4',
            );
            request.response.headers.set(
              HttpHeaders.contentLengthHeader,
              body.length.toString(),
            );
            request.response.add(body.sublist(0, 512 * 1024));
            await request.response.flush();
            // Hold the response until the test has seen the partial file and
            // paused, so a fast runner cannot finish and rename it first.
            await release.future;
            try {
              request.response.add(body.sublist(512 * 1024));
              await request.response.close();
            } on Object {
              // The client paused and closed the socket.
            }
            return;
          }
          return _serveRange(request, body, ranges: false);
        });
        final Episode ep = episode('no-range');
        final String id = downloadIdFor(ep.ref);
        final HttpDownloadService service = buildService(
          resolver: (EpisodeRef ref, {bool refresh = false}) async =>
              <ResolvedServer>[
                ResolvedServer(
                  streams: <ResolvedStream>[
                    // Claims range support, but the server ignores the header.
                    stream('${http.base}/v.mp4', length: body.length),
                  ],
                ),
              ],
        );
        addTearDown(service.dispose);
        await service.start(anime: anime(), episode: ep);
        final File part = File('${store.folderFor(id).path}/video.part');
        await waitFor(() {
          final DownloadItem? item = find(service, id);
          return item != null &&
              (item.status == DownloadStatus.downloading ||
                  item.status == DownloadStatus.preparing) &&
              part.existsSync() &&
              part.lengthSync() > 0;
        }, reason: 'single stream partial part');
        expect(find(service, id)!.ranges, isEmpty);
        await service.pause(id);
        await Future<void>.delayed(const Duration(milliseconds: 60));
        final DownloadItem paused = find(service, id)!;
        expect(paused.status, DownloadStatus.paused);
        expect(paused.ranges, isEmpty);
        final int oldSize = part.existsSync() ? part.lengthSync() : 0;
        expect(oldSize, greaterThan(0));
        if (!release.isCompleted) release.complete();
        await service.resume(id);
        await waitFor(
          () => find(service, id)?.status == DownloadStatus.completed,
          reason: 'no-range completion',
        );
        final Uint8List out = await File(find(service, id)!.localPath!)
            .readAsBytes();
        expect(checksum(out), checksum(body));
        // Only the range probe carried a Range header; the actual transfer(s)
        // fetched the file again from byte zero as one stream.
        expect(http.ranges.every((String r) => r == 'bytes=0-0'), isTrue);
        expect(http.paths.length, greaterThanOrEqualTo(2));
      },
      timeout: const Timeout(Duration(seconds: 40)),
    );
  });

  group('DOWN-03 HLS segments', () {
    test(
      'truncated segment is discarded, complete segment is kept, merge is ordered',
      () async {
        final List<Uint8List> segments = <Uint8List>[
          Uint8List.fromList(<int>[0x47, ...List<int>.generate(64 * 1024, (int i) => (i + 1) & 0xff)]),
          Uint8List.fromList(<int>[0x47, ...List<int>.generate(64 * 1024, (int i) => (i + 3) & 0xff)]),
          Uint8List.fromList(<int>[0x47, ...List<int>.generate(64 * 1024, (int i) => (i + 5) & 0xff)]),
        ];
        bool slowMiddle = true;
        final _TestServer http = await server((HttpRequest request) async {
          final String path = request.uri.path;
          if (path == '/media.m3u8') {
            final String playlist = <String>[
              '#EXTM3U',
              '#EXT-X-VERSION:3',
              '#EXT-X-TARGETDURATION:2',
              '#EXTINF:2,',
              'seg0.ts',
              '#EXTINF:2,',
              'seg1.ts',
              '#EXTINF:2,',
              'seg2.ts',
              '#EXT-X-ENDLIST',
            ].join('\n');
            request.response.headers.set(
              HttpHeaders.contentTypeHeader,
              'application/vnd.apple.mpegurl',
            );
            request.response.write(playlist);
            await request.response.close();
            return;
          }
          final int index = int.parse(
            RegExp(r'seg(\d+)\.ts').firstMatch(path)!.group(1)!,
          );
          if (index == 1 && slowMiddle) {
            request.response.statusCode = 200;
            request.response.headers.set(
              HttpHeaders.contentLengthHeader,
              segments[index].length.toString(),
            );
            // Send only the first half, then wait to be paused/killed.
            request.response.add(segments[index].sublist(0, 16 * 1024));
            await request.response.flush();
            await Future<void>.delayed(const Duration(seconds: 2));
            try {
              request.response.add(segments[index].sublist(16 * 1024));
              await request.response.close();
            } on Object {
              // Paused request.
            }
            return;
          }
          if (index == 2 && slowMiddle) {
            await Future<void>.delayed(const Duration(milliseconds: 400));
          }
          request.response.statusCode = 200;
          request.response.headers.set(
            HttpHeaders.contentLengthHeader,
            segments[index].length.toString(),
          );
          request.response.add(segments[index]);
          await request.response.close();
        });
        final Episode ep = episode('hls');
        final String id = downloadIdFor(ep.ref);
        final HttpDownloadService service = buildService(
          resolver: (EpisodeRef ref, {bool refresh = false}) async =>
              <ResolvedServer>[
                ResolvedServer(
                  streams: <ResolvedStream>[
                    stream(
                      '${http.base}/media.m3u8',
                      length: 0,
                      ranges: false,
                      format: VideoFormat.hls,
                    ),
                  ],
                ),
              ],
        );
        addTearDown(service.dispose);
        await service.start(anime: anime(), episode: ep);
        await waitFor(() {
          final DownloadItem? item = find(service, id);
          return item != null && item.completedSegments.contains(0);
        }, reason: 'first complete HLS segment');
        await service.pause(id);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        final DownloadItem paused = find(service, id)!;
        expect(paused.status, DownloadStatus.paused);
        final Directory folder = store.folderFor(id);
        expect(File('${folder.path}/seg_00000.ts').existsSync(), isTrue);
        expect(File('${folder.path}/seg_00001.ts').existsSync(), isFalse);
        expect(File('${folder.path}/seg_00001.ts.tmp').existsSync(), isFalse);
        // Simulate a hard kill leaving a truncated temp and an untracked final
        // segment; both must be discarded on resume.
        await File(
          '${folder.path}/seg_00002.ts.tmp',
        ).writeAsBytes(segments[2].sublist(0, 100), flush: true);
        await File(
          '${folder.path}/seg_00001.ts',
        ).writeAsBytes(segments[1].sublist(0, 100), flush: true);
        slowMiddle = false;
        await service.resume(id);
        await waitFor(
          () => find(service, id)?.status == DownloadStatus.completed,
          reason: 'HLS completion',
        );
        final DownloadItem done = find(service, id)!;
        expect(done.completedSegments, <int>[0, 1, 2]);
        final Uint8List out = await File(done.localPath!).readAsBytes();
        final BytesBuilder expected = BytesBuilder();
        for (final Uint8List segment in segments) {
          expected.add(segment);
        }
        expect(done.localPath!.endsWith('.ts'), isTrue);
        expect(checksum(out), checksum(expected.takeBytes()));
        expect(File('${folder.path}/seg_00002.ts.tmp').existsSync(), isFalse);
      },
      timeout: const Timeout(Duration(seconds: 40)),
    );
  });

  group('DOWN-06 expired links', () {
    test(
      '403 after N bytes re-resolves the same server first and keeps ranges',
      () async {
        final Uint8List body = makeMp4(8 * 1024 * 1024, salt: 21);
        const int expiry = 512 * 1024;
        final _TestServer expired = await server((HttpRequest request) async {
          final String? range = request.headers.value(HttpHeaders.rangeHeader);
          final int start = int.parse(
            RegExp(r'bytes=(\d+)-').firstMatch(range!)!.group(1)!,
          );
          final int end = int.parse(
            RegExp(r'bytes=\d+-(\d+)').firstMatch(range)!.group(1)!,
          );
          if (start > 0) {
            request.response.statusCode = 403;
            await request.response.close();
            return;
          }
          // Range 0 (and the 0-0 probe) starts; serve only N bytes, then
          // close early so the next request sees the expired 403.
          final int serve = min(expiry, end - start + 1);
          await _serveRange(
            request,
            body,
            maxBytes: serve,
            chunk: 32 * 1024,
          );
        });
        final _TestServer fresh = await server((HttpRequest request) {
          return _serveRange(request, body);
        });
        final List<bool> refreshes = <bool>[];
        final HttpDownloadService service = buildService(
          resolver: (EpisodeRef ref, {bool refresh = false}) async {
            refreshes.add(refresh);
            return <ResolvedServer>[
              ResolvedServer(
                streams: <ResolvedStream>[
                  stream(
                    '${(refresh ? fresh : expired).base}/v.mp4',
                    length: body.length,
                  ),
                ],
              ),
            ];
          },
        );
        addTearDown(service.dispose);
        final Episode ep = episode('expired-same');
        final String id = downloadIdFor(ep.ref);
        await service.start(anime: anime(), episode: ep);
        await waitFor(
          () => find(service, id)?.status == DownloadStatus.completed,
          timeout: const Duration(seconds: 35),
          reason: 'expired-link completion',
        );
        expect(refreshes, contains(true));
        final Uint8List out = await File(find(service, id)!.localPath!)
            .readAsBytes();
        expect(checksum(out), checksum(body));
        // Range 0 continued after the bytes already stored on the old link.
        expect(
          fresh.ranges.any(
            (String r) => r.startsWith('bytes=$expiry-'),
          ),
          isTrue,
          reason: 'completed range bytes must be kept, got ${fresh.ranges}',
        );
      },
      timeout: const Timeout(Duration(seconds: 40)),
    );

    test(
      'a refreshed link with a different total restarts only that file',
      () async {
        final Uint8List oldBody = makeMp4(8 * 1024 * 1024, salt: 25);
        final Uint8List newBody = makeMp4(6 * 1024 * 1024, salt: 27);
        const int expiry = 512 * 1024;
        final _TestServer expired = await server((HttpRequest request) async {
          final String? range = request.headers.value(HttpHeaders.rangeHeader);
          final int start = int.parse(
            RegExp(r'bytes=(\d+)-').firstMatch(range!)!.group(1)!,
          );
          final int end = int.parse(
            RegExp(r'bytes=\d+-(\d+)').firstMatch(range)!.group(1)!,
          );
          if (start > 0) {
            request.response.statusCode = 410;
            await request.response.close();
            return;
          }
          await _serveRange(
            request,
            oldBody,
            maxBytes: min(expiry, end - start + 1),
            chunk: 32 * 1024,
          );
        });
        final _TestServer fresh = await server((HttpRequest request) {
          return _serveRange(request, newBody);
        });
        final HttpDownloadService service = buildService(
          resolver: (EpisodeRef ref, {bool refresh = false}) async =>
              <ResolvedServer>[
                ResolvedServer(
                  streams: <ResolvedStream>[
                    stream(
                      '${(refresh ? fresh : expired).base}/v.mp4',
                      length: refresh ? newBody.length : oldBody.length,
                    ),
                  ],
                ),
              ],
        );
        addTearDown(service.dispose);
        final Episode ep = episode('expired-diff');
        final String id = downloadIdFor(ep.ref);
        await service.start(anime: anime(), episode: ep);
        await waitFor(
          () => find(service, id)?.status == DownloadStatus.completed,
          timeout: const Duration(seconds: 35),
          reason: 'different-total completion',
        );
        final DownloadItem done = find(service, id)!;
        final Uint8List out = await File(done.localPath!).readAsBytes();
        expect(out.length, newBody.length);
        expect(checksum(out), checksum(newBody));
        expect(checksum(out), isNot(checksum(oldBody)));
        expect(done.totalBytes, newBody.length);
        expect(
          done.ranges.fold<int>(0, (int sum, DownloadRange r) => sum + r.length),
          newBody.length,
        );
      },
      timeout: const Timeout(Duration(seconds: 40)),
    );
  });

  group('network transitions', () {
    test(
      'Wi-Fi-only and network loss pause into waitingForWifi and resume without burning retries',
      () async {
        final Uint8List body = makeMp4(4 * 1024 * 1024, salt: 31);
        final Completer<void> release = Completer<void>();
        bool gated = true;
        final _TestServer http = await server((HttpRequest request) {
          if (gated) {
            return _serveGated(
              request,
              body,
              headBytes: 256 * 1024,
              gate: release.future,
            );
          }
          return _serveRange(request, body, chunk: 64 * 1024);
        });
        final Episode ep = episode('network');
        final String id = downloadIdFor(ep.ref);
        final HttpDownloadService service = buildService(
          preferences: _prefs(wifiOnly: true),
          resolver: (EpisodeRef ref, {bool refresh = false}) async =>
              <ResolvedServer>[
                ResolvedServer(
                  streams: <ResolvedStream>[
                    stream('${http.base}/v.mp4', length: body.length),
                  ],
                ),
              ],
        );
        addTearDown(service.dispose);
        await service.start(anime: anime(), episode: ep);
        await waitFor(() {
          for (int i = 0; i < 2; i++) {
            final File part = File('${store.folderFor(id).path}/video.part.$i');
            if (!part.existsSync() || part.lengthSync() < 64 * 1024) {
              return false;
            }
          }
          return true;
        }, reason: 'partial download before network change');
        service.debugSetNetwork(online: true, wifi: false);
        await waitFor(
          () => find(service, id)?.status == DownloadStatus.waitingForWifi,
          reason: 'wifi-only pause',
        );
        expect(find(service, id)!.failureReason, isNull);
        service.debugSetNetwork(online: false, wifi: false);
        await Future<void>.delayed(const Duration(milliseconds: 200));
        expect(find(service, id)!.status, DownloadStatus.waitingForWifi);
        expect(find(service, id)!.failureReason, isNull);
        // Mobile returns, but Wi-Fi-only keeps it paused.
        service.debugSetNetwork(online: true, wifi: false);
        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(find(service, id)!.status, DownloadStatus.waitingForWifi);
        expect(find(service, id)!.failureReason, isNull);
        release.complete();
        gated = false;
        service.debugSetNetwork(online: true, wifi: true);
        await waitFor(
          () => find(service, id)?.status == DownloadStatus.completed,
          reason: 'network resume completion',
        );
        final Uint8List out = await File(find(service, id)!.localPath!)
            .readAsBytes();
        expect(checksum(out), checksum(body));
      },
      timeout: const Timeout(Duration(seconds: 40)),
    );
  });

  group('DOWN-05 notification actions after cold launch', () {
    test('launch details action id is parsed and pending action is consumed', () async {
      expect(
        parseDownloadAction('pause:ep_1')?.action,
        DownloadNotificationAction.pause,
      );
      expect(
        parseDownloadAction('retry:ep_1')?.action,
        DownloadNotificationAction.retry,
      );
      expect(parseDownloadAction('watch'), isNull);
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await notificationTapBackground(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: 'cancel:ep_42',
        ),
      );
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(pendingDownloadActionKey), contains('ep_42'));
      final DownloadNotificationIntent? pending =
          await consumePendingDownloadAction();
      expect(pending?.action, DownloadNotificationAction.cancel);
      expect(pending?.downloadId, 'ep_42');

      downloadNotificationIntent.value = null;
      NotificationService.instance.debugConfigure(
        ready: true,
        enabled: true,
        launch: () async => const NotificationAppLaunchDetails(
          true,
          notificationResponse: NotificationResponse(
            notificationResponseType:
                NotificationResponseType.selectedNotificationAction,
            actionId: 'pause:ep_7',
          ),
        ),
      );
      await NotificationService.instance.consumeLaunch();
      final DownloadNotificationIntent? launched =
          downloadNotificationIntent.value;
      expect(launched?.action, DownloadNotificationAction.pause);
      expect(launched?.downloadId, 'ep_7');
      downloadNotificationIntent.value = null;
      NotificationService.instance.debugConfigure(
        ready: false,
        enabled: false,
        launch: null,
      );
    });

    test('the launched action changes only the addressed task', () async {
      final DownloadItem a = DownloadItem(
        id: 'ep_a',
        anime: anime(),
        episodeRef: episode('a').ref,
        episodeNumber: 1,
        episodeTitle: null,
        quality: '720p',
        status: DownloadStatus.downloading,
        createdAt: DateTime(2026, 1, 1),
      );
      final DownloadItem b = DownloadItem(
        id: 'ep_b',
        anime: anime(),
        episodeRef: episode('b').ref,
        episodeNumber: 2,
        episodeTitle: null,
        quality: '720p',
        status: DownloadStatus.downloading,
        createdAt: DateTime(2026, 1, 2),
      );
      await store.put(a);
      await store.put(b);
      final HttpDownloadService service = buildService(
        resolver: (EpisodeRef ref, {bool refresh = false}) async =>
            const <ResolvedServer>[],
      );
      addTearDown(service.dispose);
      final DownloadNotificationIntent? intent = parseDownloadAction(
        'pause:ep_b',
      );
      expect(intent, isNotNull);
      // Same mapping the app listener applies.
      switch (intent!.action) {
        case DownloadNotificationAction.pause:
          await service.pause(intent.downloadId);
        case DownloadNotificationAction.resume:
        case DownloadNotificationAction.retry:
          await service.resume(intent.downloadId);
        case DownloadNotificationAction.cancel:
          await service.cancel(intent.downloadId);
      }
      expect(find(service, 'ep_a')?.status, DownloadStatus.downloading);
      expect(find(service, 'ep_b')?.status, DownloadStatus.paused);
    });
  });

  group('state machine and queue', () {
    test('only legal transitions exist and the queue honours limit and order', () {
      expect(canTransition(DownloadStatus.completed, DownloadStatus.downloading), isFalse);
      expect(canTransition(DownloadStatus.cancelled, DownloadStatus.completed), isFalse);
      expect(canTransition(DownloadStatus.failed, DownloadStatus.downloading), isFalse);
      expect(canTransition(DownloadStatus.paused, DownloadStatus.completed), isFalse);
      final List<DownloadItem> items = <DownloadItem>[
        for (int i = 3; i >= 1; i--)
          DownloadItem(
            id: 'ep_$i',
            anime: anime(),
            episodeRef: episode('queue$i').ref,
            episodeNumber: i,
            episodeTitle: null,
            quality: '720p',
            status: DownloadStatus.queued,
            createdAt: DateTime(2026, 1, 1, 0, i),
          ),
      ];
      expect(nextStartableIds(items, limit: 2), <String>['ep_1', 'ep_2']);
      expect(
        nextStartableIds(
          items,
          limit: 2,
          wifiOnly: true,
          onWifi: false,
        ),
        isEmpty,
      );
    });

    test('engine starts queued tasks in order and never exceeds the limit', () async {
      final Map<String, Completer<void>> gates = <String, Completer<void>>{
        '/e1.mp4': Completer<void>(),
        '/e2.mp4': Completer<void>(),
        '/e3.mp4': Completer<void>(),
      };
      final List<String> started = <String>[];
      final _TestServer http = await server((HttpRequest request) async {
        started.add(request.uri.path);
        await gates[request.uri.path]!.future;
        final Uint8List body = makeMp4(64 * 1024);
        request.response.headers.set(
          HttpHeaders.contentLengthHeader,
          body.length.toString(),
        );
        request.response.add(body);
        await request.response.close();
      });
      final HttpDownloadService service = buildService(
        preferences: _prefs(concurrent: 2),
        resolver: (EpisodeRef ref, {bool refresh = false}) async {
          final String key = ref.key;
          return <ResolvedServer>[
            ResolvedServer(
              streams: <ResolvedStream>[
                stream(
                  '${http.base}/$key.mp4',
                  length: 64 * 1024,
                  ranges: false,
                ),
              ],
            ),
          ];
        },
      );
      addTearDown(service.dispose);
      await service.start(anime: anime(), episode: episode('e1', number: 1));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await service.start(anime: anime(), episode: episode('e2', number: 2));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await service.start(anime: anime(), episode: episode('e3', number: 3));
      await waitFor(() => started.length >= 2, reason: 'two concurrent starts');
      expect(started.take(2).toList(), <String>['/e1.mp4', '/e2.mp4']);
      expect(find(service, downloadIdFor(episode('e3').ref))!.status, DownloadStatus.queued);
      gates['/e1.mp4']!.complete();
      gates['/e2.mp4']!.complete();
      await waitFor(() => started.length >= 3, reason: 'third start');
      expect(started[2], '/e3.mp4');
      gates['/e3.mp4']!.complete();
      await waitFor(
        () => service.items.every((DownloadItem i) => i.status == DownloadStatus.completed),
        reason: 'queue completion',
      );
    });
  });

  group('integrity check', () {
    test('valid files pass; truncated and zero-filled files are flagged and kept', () async {
      final Uint8List valid = makeMp4(256 * 1024);
      final Episode ep1 = episode('valid');
      final Episode ep2 = episode('truncated');
      final Episode ep3 = episode('zero');
      final File validFile = File('${dir.path}/valid.mp4');
      final File truncatedFile = File('${dir.path}/truncated.mp4');
      final File zeroFile = File('${dir.path}/zero.mp4');
      await validFile.writeAsBytes(valid, flush: true);
      await truncatedFile.writeAsBytes(valid.sublist(0, 1024), flush: true);
      await zeroFile.writeAsBytes(Uint8List(valid.length), flush: true);
      DownloadItem completed(
        Episode ep,
        File file,
      ) => DownloadItem(
        id: downloadIdFor(ep.ref),
        anime: anime(),
        episodeRef: ep.ref,
        episodeNumber: ep.number,
        episodeTitle: null,
        quality: '720p',
        status: DownloadStatus.completed,
        localPath: file.path,
        totalBytes: valid.length,
        downloadedBytes: valid.length,
        progress: 1,
        payloadComplete: true,
        createdAt: DateTime(2026, 1, 1),
      );
      final DownloadItem ok = completed(ep1, validFile);
      final DownloadItem truncated = completed(ep2, truncatedFile);
      final DownloadItem zero = completed(ep3, zeroFile);
      await store.put(ok);
      await store.put(truncated);
      await store.put(zero);

      expect(await verifyCompletedDownload(ok), isTrue);
      expect(await verifyCompletedDownload(truncated), isFalse);
      expect(await verifyCompletedDownload(zero), isFalse);

      SharedPreferences.setMockInitialValues(<String, Object>{});
      final DownloadStore nextStore = DownloadStore(box, dir);
      store = nextStore;
      final HttpDownloadService service = buildService(
        withStore: nextStore,
        resolver: (EpisodeRef ref, {bool refresh = false}) async =>
            const <ResolvedServer>[],
      );
      addTearDown(service.dispose);
      await service.restore();
      expect(find(service, ok.id)!.status, DownloadStatus.completed);
      final DownloadItem corruptTruncated = find(service, truncated.id)!;
      final DownloadItem corruptZero = find(service, zero.id)!;
      expect(corruptTruncated.status, DownloadStatus.failed);
      expect(corruptTruncated.failureReason, DownloadFailureReason.corrupt);
      expect(corruptTruncated.failure, _ar.downloadCorrupt);
      expect(corruptTruncated.failure, 'الملف تالف');
      expect(corruptZero.status, DownloadStatus.failed);
      expect(corruptZero.failureReason, DownloadFailureReason.corrupt);
      // The check must never delete user files.
      expect(validFile.existsSync(), isTrue);
      expect(truncatedFile.existsSync(), isTrue);
      expect(zeroFile.existsSync(), isTrue);
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(downloadIntegrityCheckKey), isTrue);
    });
  });

  group('settings live', () {
    test('concurrency change applies mid-queue and seconds start; requested and resolved quality are both kept', () async {
      final Map<String, Completer<void>> gates = <String, Completer<void>>{
        '/e1.mp4': Completer<void>(),
        '/e2.mp4': Completer<void>(),
      };
      final List<String> started = <String>[];
      final _TestServer http = await server((HttpRequest request) async {
        started.add(request.uri.path);
        await gates[request.uri.path]!.future;
        final Uint8List body = makeMp4(64 * 1024);
        request.response.headers.set(
          HttpHeaders.contentLengthHeader,
          body.length.toString(),
        );
        request.response.add(body);
        await request.response.close();
      });
      DownloadPreferences current = _prefs(concurrent: 1);
      final HttpDownloadService service = HttpDownloadService(
        store: store,
        repository: () => throw UnimplementedError(),
        preferences: () => current,
        localize: () => _ar,
        mediaLibrary: const _FakeMediaLibrary(),
        resolveOverride: (EpisodeRef ref, {bool refresh = false}) async =>
            <ResolvedServer>[
              ResolvedServer(
                streams: <ResolvedStream>[
                  stream('${http.base}/${ref.key}.mp4', length: 64 * 1024),
                ],
              ),
            ],
      );
      addTearDown(service.dispose);
      final Episode e1 = episode('e1', number: 1);
      final Episode e2 = episode('e2', number: 2);
      await service.start(
        anime: anime(),
        episode: e1,
        quality: DownloadQuality.p480,
      );
      await waitFor(() => started.isNotEmpty, reason: 'first start');
      await service.start(anime: anime(), episode: e2);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(
        find(service, downloadIdFor(e2.ref))!.status,
        DownloadStatus.queued,
      );
      current = _prefs(concurrent: 2);
      service.applyPreferences(current);
      await waitFor(() => started.length >= 2, reason: 'second start after change');
      gates['/e1.mp4']!.complete();
      gates['/e2.mp4']!.complete();
      await waitFor(
        () => service.items.every((DownloadItem i) => i.status == DownloadStatus.completed),
        reason: 'completion',
      );
      final DownloadItem item1 = find(service, downloadIdFor(e1.ref))!;
      expect(item1.quality, '480p', reason: 'requested quality stays');
      expect(item1.resolvedQuality, '720p', reason: 'resolved stream quality is recorded');
    });

    test('continue on mobile data once resumes a Wi-Fi-waiting task', () async {
      final Uint8List body = makeMp4(128 * 1024, salt: 41);
      final _TestServer http = await server(
        (HttpRequest request) => _serveRange(request, body),
      );
      final Episode ep = episode('mobile');
      final String id = downloadIdFor(ep.ref);
      final HttpDownloadService service = buildService(
        preferences: _prefs(wifiOnly: true),
        resolver: (EpisodeRef ref, {bool refresh = false}) async =>
            <ResolvedServer>[
              ResolvedServer(
                streams: <ResolvedStream>[
                  stream('${http.base}/v.mp4', length: body.length),
                ],
              ),
            ],
      );
      addTearDown(service.dispose);
      service.debugSetNetwork(online: true, wifi: false);
      await service.start(anime: anime(), episode: ep);
      await waitFor(
        () => find(service, id)?.status == DownloadStatus.waitingForWifi,
        reason: 'waiting for wifi',
      );
      await service.resumeOnMobileData(id);
      await waitFor(
        () => find(service, id)?.status == DownloadStatus.completed,
        reason: 'mobile completion',
      );
      expect(find(service, id)!.failureReason, isNull);
    });

    test('storage location change sends only new downloads to the new root', () async {
      final Uint8List body = makeMp4(64 * 1024, salt: 43);
      final _TestServer http = await server(
        (HttpRequest request) => _serveRange(request, body),
      );
      final Directory appRoot = Directory('${dir.path}/app_storage');
      await appRoot.create(recursive: true);
      final Episode oldEp = episode('old', number: 1);
      final Episode newEp = episode('new', number: 2);
      final HttpDownloadService service = buildService(
        preferences: _prefs(),
        resolveStorageRoot: (DownloadStorageLocation location) async =>
            location == DownloadStorageLocation.app ? appRoot : dir,
        resolver: (EpisodeRef ref, {bool refresh = false}) async =>
            <ResolvedServer>[
              ResolvedServer(
                streams: <ResolvedStream>[
                  stream('${http.base}/${ref.key}.mp4', length: body.length),
                ],
              ),
            ],
      );
      addTearDown(service.dispose);
      await service.start(anime: anime(), episode: oldEp);
      await waitFor(
        () => find(service, downloadIdFor(oldEp.ref))?.status == DownloadStatus.completed,
        reason: 'old completion',
      );
      final DownloadItem oldItem = find(service, downloadIdFor(oldEp.ref))!;
      expect(oldItem.localPath!, startsWith(dir.path));

      service.applyStorageLocation(DownloadStorageLocation.app);
      service.applyPreferences(
        _prefs().copyWith(storageLocation: DownloadStorageLocation.app),
      );
      await service.start(anime: anime(), episode: newEp);
      await waitFor(
        () => find(service, downloadIdFor(newEp.ref))?.status == DownloadStatus.completed,
        reason: 'new completion',
      );
      final DownloadItem newItem = find(service, downloadIdFor(newEp.ref))!;
      expect(newItem.localPath!, startsWith(appRoot.path));
      expect(File(oldItem.localPath!).existsSync(), isTrue);
    });

    test('notifications off silences the extra cards while the task still completes', () async {
      final Uint8List body = makeMp4(64 * 1024, salt: 45);
      final _TestServer http = await server(
        (HttpRequest request) => _serveRange(request, body),
      );
      final _CountingNotifications notifications = _CountingNotifications();
      final Episode ep = episode('quiet');
      final HttpDownloadService service = buildService(
        preferences: _prefs(notifications: false),
        notifications: notifications,
        resolver: (EpisodeRef ref, {bool refresh = false}) async =>
            <ResolvedServer>[
              ResolvedServer(
                streams: <ResolvedStream>[
                  stream('${http.base}/v.mp4', length: body.length),
                ],
              ),
            ],
      );
      addTearDown(service.dispose);
      await service.start(anime: anime(), episode: ep);
      await waitFor(
        () => find(service, downloadIdFor(ep.ref))?.status == DownloadStatus.completed,
        reason: 'quiet completion',
      );
      expect(notifications.calls, 0);
    });
  });
}

class _CountingNotifications extends DownloadNotifications {
  int calls = 0;

  @override
  Future<void> progress({
    required String downloadId,
    required String title,
    required String body,
    required int percent,
    String coverUrl = '',
    String pauseLabel = '',
    String cancelLabel = '',
  }) async {
    calls++;
  }

  @override
  Future<void> paused({
    required String downloadId,
    required String title,
    required String body,
    required int percent,
    String coverUrl = '',
    String resumeLabel = '',
    String cancelLabel = '',
  }) async {
    calls++;
  }

  @override
  Future<void> failed({
    required String downloadId,
    required String title,
    required String body,
    String coverUrl = '',
    String retryLabel = '',
    String cancelLabel = '',
  }) async {
    calls++;
  }

  @override
  Future<void> summary({
    required String title,
    required List<String> lines,
    required int percent,
  }) async {
    calls++;
  }

  @override
  Future<void> completed({
    required String downloadId,
    required String title,
    required String body,
    String coverUrl = '',
    String route = '/downloads',
  }) async {
    calls++;
  }

  @override
  Future<void> clear(String downloadId) async {}
}
