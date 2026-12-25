import 'dart:typed_data';

import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/stream_resolver.dart';
import 'package:anilord/features/downloads/data/download_probe.dart';
import 'package:anilord/features/downloads/data/mp4_duration.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _box(String type, List<int> payload) {
  final ByteData header = ByteData(8);
  header.setUint32(0, payload.length + 8);
  for (int i = 0; i < 4; i++) {
    header.setUint8(4 + i, type.codeUnitAt(i));
  }
  return Uint8List.fromList(<int>[...header.buffer.asUint8List(), ...payload]);
}

Uint8List _mvhd({required int timescale, required int duration}) {
  final ByteData body = ByteData(100);
  body.setUint8(0, 0); // version 0
  body.setUint32(12, timescale);
  body.setUint32(16, duration);
  return _box('mvhd', body.buffer.asUint8List());
}

Uint8List _mehd(int fragmentDuration) {
  final ByteData body = ByteData(8);
  body.setUint8(0, 0);
  body.setUint32(4, fragmentDuration);
  return _box('mehd', body.buffer.asUint8List());
}

void main() {
  group('MP4 duration header parsing', () {
    test('metadata at the start is read from the head', () {
      final Uint8List file = Uint8List.fromList(<int>[
        ..._box('ftyp', List<int>.filled(12, 0)),
        ..._box('moov', _mvhd(timescale: 1000, duration: 1456000)),
      ]);
      expect(
        parseMp4DurationFromHead(file, fileSize: file.length),
        const Duration(minutes: 24, seconds: 16),
      );
    });

    test('metadata at the end is read from the tail range', () {
      final Uint8List file = Uint8List.fromList(<int>[
        ..._box('ftyp', List<int>.filled(12, 0)),
        ..._box('mdat', List<int>.filled(200, 1)),
        ..._box('moov', _mvhd(timescale: 90000, duration: 90000 * 1420)),
      ]);
      final int start = file.length - 180;
      final Uint8List tail = Uint8List.sublistView(file, start);
      expect(
        parseMp4DurationFromTail(tail, fileSize: file.length),
        const Duration(seconds: 1420),
      );
    });

    test('a fragmented file falls back to its mehd fragment duration', () {
      final Uint8List moov = _box('moov', <int>[
        ..._mvhd(timescale: 1000, duration: 0),
        ..._box('mvex', _mehd(600000)),
      ]);
      final Uint8List file = Uint8List.fromList(<int>[
        ..._box('ftyp', List<int>.filled(12, 0)),
        ...moov,
      ]);
      expect(
        parseMp4DurationFromHead(file, fileSize: file.length),
        const Duration(minutes: 10),
      );
    });

    test('probeMp4Duration reads the tail when the head has no moov', () async {
      final Uint8List file = Uint8List.fromList(<int>[
        ..._box('ftyp', List<int>.filled(12, 0)),
        ..._box('mdat', List<int>.filled(2048, 1)),
        ..._box('moov', _mvhd(timescale: 1000, duration: 1234000)),
      ]);
      final List<String> ranges = <String>[];
      final Duration? duration = await probeMp4Duration(
        dio: Dio(),
        url: 'https://example.invalid/v.mp4',
        headers: const <String, String>{},
        fileLength: file.length,
        headBytes: 256,
        tailBytes: 256,
        fetch: (String url, Map<String, String> headers, String range, token) async {
          ranges.add(range);
          final RegExpMatch match =
              RegExp(r'bytes=(\d+)-(\d+)').firstMatch(range)!;
          final int a = int.parse(match.group(1)!);
          final int b = int.parse(match.group(2)!);
          return Response<Uint8List>(
            requestOptions: RequestOptions(path: url),
            statusCode: 206,
            data: Uint8List.sublistView(file, a, b + 1),
          );
        },
      );
      expect(duration, const Duration(seconds: 1234));
      expect(ranges.length, 2);
      expect(ranges.last.startsWith('bytes='), isTrue);
    });
  });

  group('estimate assembly', () {
    const ResolvedServer server = ResolvedServer(
      streams: <ResolvedStream>[
        ResolvedStream(
          url: 'https://example.invalid/v.mp4',
          quality: '720p',
          format: VideoFormat.mp4,
          headers: <String, String>{},
        ),
      ],
    );

    test('duration only derives an estimated size from the bitrate', () {
      final DownloadEstimate estimate = assembleDownloadEstimateFromFacts(
        episodeDuration: const Duration(minutes: 24),
        servers: const <ResolvedServer>[server],
        facts: const <StreamProbeFacts>[
          StreamProbeFacts(height: 720),
        ],
      );
      final ProbedQuality quality = estimate.exact(720)!;
      expect(quality.duration, const Duration(minutes: 24));
      expect(quality.durationCertainty, EstimateCertainty.exact);
      expect(quality.durationOrigin, EstimateOrigin.episodeField);
      expect(quality.sizeCertainty, EstimateCertainty.estimated);
      expect(quality.sizeOrigin, EstimateOrigin.bitrateDerivation);
      expect(quality.bytes, greaterThan(0));
    });

    test('size only derives an estimated duration from the bitrate', () {
      final DownloadEstimate estimate = assembleDownloadEstimateFromFacts(
        episodeDuration: null,
        servers: const <ResolvedServer>[server],
        facts: const <StreamProbeFacts>[
          StreamProbeFacts(
            height: 720,
            bytes: 250000000,
            sizeCertainty: EstimateCertainty.exact,
            sizeOrigin: EstimateOrigin.streamHeader,
          ),
        ],
      );
      final ProbedQuality quality = estimate.exact(720)!;
      expect(quality.sizeCertainty, EstimateCertainty.exact);
      expect(quality.sizeOrigin, EstimateOrigin.streamHeader);
      expect(quality.duration, isNotNull);
      expect(quality.durationCertainty, EstimateCertainty.estimated);
      expect(quality.durationOrigin, EstimateOrigin.bitrateDerivation);
    });

    test('HLS facts give playlist duration and bandwidth size estimate', () {
      final DownloadEstimate estimate = assembleDownloadEstimateFromFacts(
        episodeDuration: null,
        servers: const <ResolvedServer>[
          ResolvedServer(
            streams: <ResolvedStream>[
              ResolvedStream(
                url: 'https://example.invalid/v.m3u8',
                quality: '1080p',
                format: VideoFormat.hls,
                headers: <String, String>{},
              ),
            ],
          ),
        ],
        facts: const <StreamProbeFacts>[
          StreamProbeFacts(
            height: 1080,
            bytes: 30000000,
            sizeCertainty: EstimateCertainty.estimated,
            sizeOrigin: EstimateOrigin.playlist,
            duration: Duration(seconds: 120),
            durationCertainty: EstimateCertainty.exact,
            durationOrigin: EstimateOrigin.playlist,
            bandwidth: 2000000,
          ),
        ],
      );
      final ProbedQuality quality = estimate.exact(1080)!;
      expect(quality.duration, const Duration(seconds: 120));
      expect(quality.durationCertainty, EstimateCertainty.exact);
      expect(quality.durationOrigin, EstimateOrigin.playlist);
      expect(quality.sizeCertainty, EstimateCertainty.estimated);
      expect(quality.sizeOrigin, EstimateOrigin.playlist);
      expect(quality.sizeCertainty, isNot(EstimateCertainty.unknown));
    });

    test('unknown values stay unknown without a duration or bitrate', () {
      final DownloadEstimate estimate = assembleDownloadEstimateFromFacts(
        episodeDuration: null,
        servers: const <ResolvedServer>[],
        facts: const <StreamProbeFacts>[
          StreamProbeFacts(height: 720),
        ],
      );
      final ProbedQuality? quality = estimate.exact(720);
      expect(quality, isNotNull);
      expect(quality!.sizeCertainty, EstimateCertainty.unknown);
      expect(quality.durationCertainty, EstimateCertainty.unknown);
    });

    test('merge keeps earlier qualities and complete can drop gone ones', () {
      const DownloadEstimate partial = DownloadEstimate(
        qualities: <ProbedQuality>[
          ProbedQuality(height: 720, label: '720p', bytes: 100),
          ProbedQuality(height: 480, label: '480p', bytes: 50),
        ],
      );
      const DownloadEstimate other = DownloadEstimate(
        qualities: <ProbedQuality>[
          ProbedQuality(height: 1080, label: '1080p', bytes: 200),
        ],
      );
      final DownloadEstimate merged = partial.mergedWith(other);
      expect(merged.heights, <int>[1080, 720, 480]);
      final DownloadEstimate complete = merged.replacedBy(
        const DownloadEstimate(
          qualities: <ProbedQuality>[
            ProbedQuality(height: 1080, label: '1080p', bytes: 200),
            ProbedQuality(height: 720, label: '720p', bytes: 120),
          ],
        ),
      );
      expect(complete.heights, <int>[1080, 720]);
      expect(complete.exact(720)?.bytes, 120);
    });
  });
}
