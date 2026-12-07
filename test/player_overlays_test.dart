import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/features/player/domain/boost_gesture.dart';
import 'package:anilord/features/player/domain/night_filter.dart';
import 'package:anilord/features/player/domain/title_card.dart';

void main() {
  group('title card', () {
    test('it belongs to a fresh start only', () {
      expect(
        shouldShowTitleCard(
          enabled: true,
          isMovie: false,
          shown: false,
          position: const Duration(seconds: 2),
        ),
        isTrue,
      );
      expect(
        shouldShowTitleCard(
          enabled: true,
          isMovie: false,
          shown: false,
          position: const Duration(seconds: 40),
        ),
        isFalse,
        reason: 'a resumed episode keeps its card away',
      );
      expect(
        shouldShowTitleCard(
          enabled: true,
          isMovie: false,
          shown: false,
          position: Duration.zero,
        ),
        isFalse,
      );
    });

    test('the setting and the movie rule turn it off, and it shows once', () {
      expect(
        shouldShowTitleCard(
          enabled: false,
          isMovie: false,
          shown: false,
          position: const Duration(seconds: 2),
        ),
        isFalse,
      );
      expect(
        shouldShowTitleCard(
          enabled: true,
          isMovie: true,
          shown: false,
          position: const Duration(seconds: 2),
        ),
        isFalse,
      );
      expect(
        shouldShowTitleCard(
          enabled: true,
          isMovie: false,
          shown: true,
          position: const Duration(seconds: 2),
        ),
        isFalse,
      );
    });
  });

  group('intro range', () {
    test('it exists only when the source publishes both ends', () {
      const VideoStream without = VideoStream(
        url: 'https://example.invalid/a.m3u8',
        quality: '1080p',
        format: VideoFormat.hls,
      );
      expect(without.introRange, isNull);

      const VideoStream openEnded = VideoStream(
        url: 'https://example.invalid/a.m3u8',
        quality: '1080p',
        format: VideoFormat.hls,
        introStart: Duration(seconds: 30),
      );
      expect(openEnded.introRange, isNull);

      const VideoStream backwards = VideoStream(
        url: 'https://example.invalid/a.m3u8',
        quality: '1080p',
        format: VideoFormat.hls,
        introStart: Duration(seconds: 90),
        introEnd: Duration(seconds: 90),
      );
      expect(backwards.introRange, isNull);

      const VideoStream real = VideoStream(
        url: 'https://example.invalid/a.m3u8',
        quality: '1080p',
        format: VideoFormat.hls,
        introStart: Duration(seconds: 30),
        introEnd: Duration(seconds: 105),
      );
      expect(real.introRange, isNotNull);
      expect(real.introRange!.start, const Duration(seconds: 30));
      expect(real.introRange!.end, const Duration(seconds: 105));
      expect(VideoStream.fromJson(real.toJson()).introRange, isNotNull);
    });
  });

  group('night filter', () {
    test('the strength maps to a light wash and never more', () {
      expect(nightFilterAlpha(0), 0);
      expect(nightFilterAlpha(50), closeTo(0.14, 0.001));
      expect(nightFilterAlpha(100), closeTo(nightFilterMaxAlpha, 0.001));
      expect(nightFilterAlpha(180), closeTo(nightFilterMaxAlpha, 0.001));
      expect(nightFilterAlpha(-20), 0);
      expect(nightFilterColor(100).a, closeTo(nightFilterMaxAlpha, 0.01));
      expect(nightFilterColor(0).a, 0);
    });
  });

  group('boost gesture', () {
    test('a hold starts at 2× and goes to 3× after two seconds', () {
      fakeAsync((FakeAsync async) {
        final List<BoostSpeed> seen = <BoostSpeed>[];
        final BoostGesture gesture = BoostGesture(onChanged: seen.add)
          ..start();
        expect(gesture.multiplier, 2);
        expect(seen, <BoostSpeed>[BoostSpeed.double]);

        async.elapse(const Duration(milliseconds: 1500));
        expect(gesture.multiplier, 2);

        async.elapse(const Duration(milliseconds: 600));
        expect(gesture.multiplier, 3);
        expect(seen, <BoostSpeed>[BoostSpeed.double, BoostSpeed.triple]);

        gesture.end();
        expect(gesture.multiplier, 1);
        expect(seen.last, BoostSpeed.none);
      });
    });

    test('dragging up reaches 3× and dragging back down returns to 2×', () {
      fakeAsync((FakeAsync async) {
        final BoostGesture gesture = BoostGesture(onChanged: (_) {})..start();
        gesture.drag(-30);
        expect(gesture.multiplier, 2, reason: 'under the threshold');
        gesture.drag(-60);
        expect(gesture.multiplier, 3);
        gesture.drag(10);
        expect(gesture.multiplier, 3, reason: 'not back down yet');
        gesture.drag(60);
        expect(gesture.multiplier, 2);
        gesture.end();
        expect(gesture.multiplier, 1);
      });
    });

    test('the hold timer dies with the gesture', () {
      fakeAsync((FakeAsync async) {
        int changes = 0;
        final BoostGesture gesture = BoostGesture(onChanged: (_) => changes++)
          ..start();
        gesture.end();
        async.elapse(const Duration(seconds: 5));
        expect(gesture.multiplier, 1);
        expect(changes, 2, reason: 'double then none, and no late triple');
      });
    });
  });
}
