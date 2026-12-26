import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/support/cover_placeholder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final CoverPlaceholderDetector detector = CoverPlaceholderDetector.instance;

  setUp(() {
    detector.reset();
  });

  test('learned cover collections stay within their caps', () {
    for (int i = 0; i < CoverPlaceholderDetector.maxFailedUrls + 200; i++) {
      detector.markFailed('https://img.test/fail/$i.jpg');
    }
    // The oldest entries are evicted, the newest stay known.
    expect(detector.hasFailed('https://img.test/fail/0.jpg'), isFalse);
    expect(detector.hasFailed('https://img.test/fail/711.jpg'), isTrue);

    for (int i = 0; i < CoverPlaceholderDetector.maxTinyOrBlankUrls + 100; i++) {
      detector.registerDecodedSize(
        'https://img.test/tiny/$i.jpg',
        width: 1,
        height: 1,
      );
    }
    expect(detector.isKnownBad('https://img.test/tiny/0.jpg'), isFalse);
    expect(detector.isKnownBad('https://img.test/tiny/355.jpg'), isTrue);

    // Shared placeholder tracking is capped too: an evicted URL starts over.
    for (int i = 0; i < CoverPlaceholderDetector.maxTrackedUrls + 50; i++) {
      detector.register(
        'https://img.test/shared/$i.jpg',
        sourceId: 's',
        animeKey: 'anime-$i',
      );
    }
    for (int i = 0; i < CoverPlaceholderDetector.repeatedThreshold - 1; i++) {
      detector.register(
        'https://img.test/shared/0.jpg',
        sourceId: 's',
        animeKey: 'again-$i',
      );
    }
    expect(
      detector.isKnownBad(
        'https://img.test/shared/0.jpg',
        sourceId: 's',
        animeKey: 'again-0',
      ),
      isFalse,
    );
  });

  test('persisted failed list is loaded capped and reset clears everything', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      CoverPlaceholderDetector.failedPreferenceKey: <String>[
        for (int i = 0; i < 500; i++) 'https://img.test/old/$i.jpg',
      ],
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    detector.bind(prefs);
    expect(detector.hasFailed('https://img.test/old/0.jpg'), isTrue);
    expect(
      detector.hasFailed('https://img.test/old/${CoverPlaceholderDetector.persistedFailedLimit}.jpg'),
      isFalse,
    );

    detector.register('https://img.test/shared/1.jpg', sourceId: 's', animeKey: 'a');
    detector.registerDecodedSize('https://img.test/tiny.jpg', width: 0, height: 0);
    detector.reset();
    await Future<void>.delayed(Duration.zero);
    expect(detector.isKnownBad('https://img.test/shared/1.jpg', sourceId: 's'), isFalse);
    expect(detector.isKnownBad('https://img.test/tiny.jpg'), isFalse);
    expect(
      prefs.getStringList(CoverPlaceholderDetector.failedPreferenceKey),
      isNull,
    );
  });

  test('clearing caches resets the learned cover state', () {
    final AnimeRepository repository = AnimeRepository(sources: const []);
    detector.markFailed('https://img.test/fail/x.jpg');
    expect(detector.hasFailed('https://img.test/fail/x.jpg'), isTrue);
    repository.clearCaches();
    expect(detector.hasFailed('https://img.test/fail/x.jpg'), isFalse);
    expect(detector.isKnownBad('https://img.test/fail/x.jpg'), isFalse);
  });
}
