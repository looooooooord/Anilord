import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/features/player/domain/player_quality.dart';

VideoStream _stream(String quality, {VideoFormat format = VideoFormat.hls}) {
  return VideoStream(url: 'https://host/$quality.m3u8', quality: quality, format: format);
}

void main() {
  test('qualities are real renditions, highest first, without duplicates', () {
    final List<VideoStream> ordered = PlayerQuality.ordered(<VideoStream>[
      _stream('480p'),
      _stream('1080p'),
      _stream('720p'),
      _stream('1080p'),
      _stream('720P'),
    ]);

    expect(
      ordered.map((VideoStream s) => s.quality).toList(),
      <String>['1080p', '720p', '480p'],
    );
  });

  test('a server with no label offers exactly one honest Auto', () {
    final List<VideoStream> ordered = PlayerQuality.ordered(<VideoStream>[
      _stream(''),
      _stream(''),
      _stream('Auto'),
    ]);

    expect(ordered, hasLength(1));
    expect(PlayerQuality.label(ordered.single, 'Auto'), 'Auto');
    expect(PlayerQuality.hasLabel(ordered.single), isFalse);
  });

  test('unlabelled renditions never compete with labelled ones', () {
    final List<VideoStream> ordered = PlayerQuality.ordered(<VideoStream>[
      _stream(''),
      _stream('1080p'),
    ]);

    expect(ordered, hasLength(1));
    expect(ordered.single.quality, '1080p');
  });

  test('a source label such as HD is kept, not replaced by a number', () {
    expect(PlayerQuality.label(_stream('FHD'), 'Auto'), 'FHD');
    expect(PlayerQuality.hasLabel(_stream('FHD')), isTrue);
    expect(PlayerQuality.label(_stream(''), 'Auto'), 'Auto');
  });

  test('the value line comes from the current rendition, not the server', () {
    expect(PlayerQuality.valueLabel(_stream('720p'), 'Auto'), '720p');
    expect(PlayerQuality.valueLabel(null, 'Auto'), 'Auto');
  });

  test('a server is never turned into a quality label', () {
    final List<VideoStream> ordered = PlayerQuality.ordered(<VideoStream>[
      _stream('Server 1'),
      _stream('Server 2'),
    ]);
    // Neither label names a resolution, so the panel shows one Auto instead of
    // listing the hosts as qualities.
    expect(ordered, hasLength(1));
    expect(PlayerQuality.label(ordered.single, 'Auto'), 'Auto');
  });
}
