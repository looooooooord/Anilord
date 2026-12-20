import 'package:anilord/features/player/domain/player_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('skip intro', () {
    bool offer(
      Duration position, {
      bool enabled = true,
      bool used = false,
      bool movie = false,
    }) => shouldOfferSkipIntro(
      enabled: enabled,
      isMovie: movie,
      used: used,
      position: position,
    );

    test('is offered inside the first ten seconds only', () {
      expect(offer(Duration.zero), isTrue);
      expect(offer(const Duration(seconds: 9)), isTrue);
      expect(skipIntroWindow, const Duration(seconds: 10));
      expect(offer(const Duration(seconds: 10)), isFalse);
      expect(offer(const Duration(minutes: 1)), isFalse);
      expect(offer(const Duration(minutes: 3)), isFalse);
    });

    test('is never offered when the setting is off or it was used', () {
      expect(offer(Duration.zero, enabled: false), isFalse);
      expect(offer(Duration.zero, used: true), isFalse);
      expect(offer(Duration.zero, movie: true), isFalse);
    });
  });

  test('a player preference round-trips through storage', () {
    const PlayerPreferences prefs = PlayerPreferences(
      quality: '720p',
      speed: 1.25,
      seekSeconds: 15,
      autoPlayNext: false,
      skipIntro: false,
      resume: false,
      autoPip: false,
      subtitleSize: 2,
      subtitleColor: 0xFFFFEEDD,
      subtitleBackground: 0,
      gestures: false,
    );

    final PlayerPreferences restored = PlayerPreferences.fromJson(
      prefs.toJson(),
    );
    expect(restored.quality, '720p');
    expect(restored.speed, 1.25);
    expect(restored.seekSeconds, 15);
    expect(restored.autoPlayNext, isFalse);
    expect(restored.skipIntro, isFalse);
    expect(restored.resume, isFalse);
    expect(restored.autoPip, isFalse);
    expect(restored.subtitleSize, 2);
    expect(restored.subtitleColor, 0xFFFFEEDD);
    expect(restored.subtitleBackground, 0);
    expect(restored.gestures, isFalse);

    // The derived values follow the stored steps.
    expect(restored.subtitleFontSize, 38);
    expect(restored.subtitleBackdropAlpha, 0);
  });

  test('the seek duration and speed stay inside their range', () {
    const PlayerPreferences prefs = PlayerPreferences(
      seekSeconds: 30,
      speed: 2,
    );
    expect(prefs.seekSeconds, 30);
    expect(prefs.copyWith(speed: 0.5).speed, 0.5);
    expect(prefs.copyWith(seekSeconds: 5).seekSeconds, 5);
  });
}
