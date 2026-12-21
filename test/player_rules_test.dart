import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/sources/support/episode_number.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/player/domain/playback_rules.dart';
import 'package:anilord/features/player/domain/player_anime_options.dart';
import 'package:anilord/features/player/domain/player_chrome.dart';
import 'package:anilord/features/player/domain/player_preferences.dart';
import 'package:anilord/features/player/domain/server_scores.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

VideoStream _stream(int height, {String? label, String url = ''}) =>
    VideoStream(
      url: url.isEmpty ? 'https://cdn.example/$height.m3u8' : url,
      quality: label ?? '${height}p',
      format: VideoFormat.hls,
    );

VideoServer _server(String host) => VideoServer(
  streams: <VideoStream>[
    VideoStream(
      url: 'https://$host/master.m3u8',
      quality: '720p',
      format: VideoFormat.hls,
    ),
  ],
);

void main() {
  group('episode identity', () {
    test('decimal and Arabic-Indic titles resolve to their number', () {
      expect(episodeNumberFromTitle('الحلقة 12.5'), 12);
      expect(episodeNumberFromTitle('الحلقه ١٢'), 12);
      expect(episodeNumberFromTitle('الحلقة 07'), 7);
      expect(episodeNumberFromTitle('الحلقة الخاصة'), isNull);
      expect(
        resolveEpisodeNumber(
          title: 'الحلقة 12.5',
          key: 'opaque-handle',
          fallbackIndex: 5,
        ),
        12,
      );
      expect(
        resolveEpisodeNumber(title: 'Special', key: 'abc', fallbackIndex: 3),
        3,
      );
      expect(
        resolveEpisodeNumber(declared: 7, title: 'الحلقة 2', key: '99'),
        7,
      );
    });

    test('an opaque key never becomes the displayed episode number', () {
      expect(
        playerEpisodeNumber(fromEpisode: null, fromLaunch: null, fromSaved: null),
        0,
      );
      expect(
        playerEpisodeNumber(fromEpisode: 4, fromLaunch: 2, fromSaved: 9),
        4,
      );
      expect(
        playerEpisodeNumber(fromEpisode: null, fromLaunch: 6, fromSaved: 9),
        6,
      );
      expect(
        playerEpisodeNumber(fromEpisode: null, fromLaunch: null, fromSaved: 9),
        9,
      );
    });
  });

  group('server ranking', () {
    test('worked mirrors come first, failed ones last, ties stay stable', () {
      final ServerScoreBook book = const ServerScoreBook()
          .record('best', success: true, startMs: 400)
          .record('slow', success: true, startMs: 3000)
          .record('bad', success: false);
      final List<int> order = rankServerIndexes(
        keys: <String>['unknown', 'bad', 'slow', 'best'],
        book: book,
      );
      expect(order, <int>[3, 2, 0, 1]);
    });

    test('a manual pick is first and failed mirrors are moved back', () {
      final ServerScoreBook book = const ServerScoreBook()
          .record('a', success: true, startMs: 500);
      final List<int> order = rankServerIndexes(
        keys: <String>['a', 'b', 'c'],
        book: book,
        failed: <int>{0},
      );
      expect(order.first, isNot(0));
      expect(order.last, 0);
      final List<int> manual = rankServerIndexes(
        keys: <String>['a', 'b', 'c'],
        book: book,
        manual: 2,
      );
      expect(manual.first, 2);
    });

    test('mirror identity is opaque and stable', () {
      final String a = serverIdentity(_server('one.example'));
      final String b = serverIdentity(_server('one.example'));
      final String c = serverIdentity(_server('two.example'));
      expect(a, b);
      expect(a, isNot(c));
      expect(a, isNot(contains('one')));
    });

    test('auto-switch keeps the exact position and fallback order', () {
      expect(failoverKeep(const Duration(minutes: 7, seconds: 12)),
          const Duration(minutes: 7, seconds: 12));
      expect(failoverKeep(const Duration(milliseconds: 500)), isNull);
      expect(
        nextFallbackStep(hasNextCandidate: true, refreshed: false, softwareTried: false),
        FallbackStep.nextServer,
      );
      expect(
        nextFallbackStep(hasNextCandidate: false, refreshed: false, softwareTried: false),
        FallbackStep.refreshLinks,
      );
      expect(
        nextFallbackStep(hasNextCandidate: false, refreshed: true, softwareTried: false),
        FallbackStep.softwareDecode,
      );
      expect(
        nextFallbackStep(hasNextCandidate: false, refreshed: true, softwareTried: true),
        FallbackStep.giveUp,
      );
    });
  });

  group('quality', () {
    final List<VideoStream> streams = <VideoStream>[
      _stream(1080),
      _stream(720),
      _stream(480),
      _stream(360),
    ];

    test('real qualities come from stream heights only', () {
      expect(realQualityHeights(streams), <int>[1080, 720, 480, 360]);
      expect(
        realQualityHeights(<VideoStream>[
          _stream(720),
          _stream(720),
          _stream(0, label: 'auto'),
        ]),
        <int>[720],
      );
      expect(realQualityHeights(<VideoStream>[_stream(0, label: 'auto')]),
          <int>[0]);
      expect(qualityLabel(720), '720p');
      expect(qualityLabel(0), '');
    });

    test('default quality matches height, then fallback, then nearest', () {
      expect(
        pickQualityIndex(streams: streams, preferredQuality: '720p'),
        1,
      );
      expect(
        pickQualityIndex(
          streams: streams,
          preferredQuality: '900p',
          fallbackQuality: '480p',
        ),
        2,
      );
      expect(
        pickQualityIndex(
          streams: streams,
          preferredQuality: '1440p',
          fallbackQuality: '480p',
        ),
        2,
      );
      expect(
        pickQualityIndex(streams: streams, preferredQuality: '900p'),
        1,
      );
      expect(pickQualityIndex(streams: streams), 0);
    });

    test('smart auto mode picks by measured speed and data saver', () {
      expect(
        pickQualityIndex(
          streams: streams,
          auto: true,
          measuredKbps: 6000,
        ),
        0,
      );
      expect(
        pickQualityIndex(
          streams: streams,
          auto: true,
          measuredKbps: 3000,
        ),
        1,
      );
      expect(
        pickQualityIndex(
          streams: streams,
          auto: true,
          measuredKbps: 1400,
        ),
        2,
      );
      expect(
        pickQualityIndex(
          streams: streams,
          auto: true,
          measuredKbps: 500,
        ),
        3,
      );
      expect(
        pickQualityIndex(
          streams: streams,
          auto: true,
          measuredKbps: 6000,
          dataSaver: true,
        ),
        2,
      );
      expect(autoQualityHeight(measuredKbps: 5500), 1080);
    });
  });

  test('watched 50% rule', () {
    const Duration total = Duration(minutes: 20);
    expect(
      isWatchedAt(position: total * 0.49, duration: total),
      isFalse,
    );
    expect(
      isWatchedAt(position: total * 0.5, duration: total),
      isTrue,
    );
    expect(
      isWatchedAt(position: total, duration: Duration.zero),
      isFalse,
    );
  });

  test('progress save throttling', () {
    final ProgressThrottle throttle = ProgressThrottle();
    final DateTime t0 = DateTime(2026, 12, 21, 12);
    expect(
      throttle.shouldSave(position: const Duration(seconds: 1), now: t0),
      isFalse,
    );
    expect(
      throttle.shouldSave(position: const Duration(seconds: 20), now: t0),
      isTrue,
    );
    expect(
      throttle.shouldSave(
        position: const Duration(seconds: 24),
        now: t0.add(const Duration(seconds: 2)),
      ),
      isFalse,
    );
    expect(
      throttle.shouldSave(
        position: const Duration(seconds: 24),
        now: t0.add(const Duration(seconds: 5)),
      ),
      isTrue,
    );
    expect(
      throttle.shouldSave(
        position: const Duration(seconds: 30),
        now: t0.add(const Duration(seconds: 6)),
        force: true,
      ),
      isTrue,
    );
  });

  group('skip intro and outro windows', () {
    test('first ten seconds only when no known window', () {
      bool offer(Duration position, {bool enabled = true, bool used = false, bool movie = false}) =>
          shouldOfferSkipIntro(
            enabled: enabled,
            isMovie: movie,
            used: used,
            position: position,
          );
      expect(offer(Duration.zero), isTrue);
      expect(offer(const Duration(seconds: 9)), isTrue);
      expect(offer(const Duration(seconds: 10)), isFalse);
      expect(offer(const Duration(minutes: 2)), isFalse);
      expect(offer(Duration.zero, enabled: false), isFalse);
      expect(offer(Duration.zero, used: true), isFalse);
      expect(offer(Duration.zero, movie: true), isFalse);
    });

    test('a known window limits the pill to exactly that range', () {
      const IntroWindow window = IntroWindow(
        start: Duration(seconds: 40),
        end: Duration(seconds: 90),
      );
      bool offer(int seconds) => shouldOfferSkipIntro(
        enabled: true,
        isMovie: false,
        used: false,
        position: Duration(seconds: seconds),
        window: window,
      );
      expect(offer(5), isFalse);
      expect(offer(39), isFalse);
      expect(offer(40), isTrue);
      expect(offer(89), isTrue);
      expect(offer(90), isFalse);
      expect(
        skipIntroTarget(
          duration: const Duration(minutes: 24),
          window: window,
        ),
        const Duration(seconds: 90),
      );
    });

    test('the fallback target is 85s and never past the end', () {
      expect(
        skipIntroTarget(duration: const Duration(minutes: 24)),
        const Duration(seconds: 85),
      );
      expect(
        skipIntroTarget(duration: const Duration(seconds: 30)),
        const Duration(seconds: 30),
      );
    });

    test('outro shows only when known or in the last seconds', () {
      const Duration total = Duration(minutes: 24);
      expect(
        shouldOfferSkipOutro(
          enabled: true,
          isMovie: false,
          used: false,
          position: const Duration(minutes: 1),
          duration: total,
        ),
        isFalse,
      );
      expect(
        shouldOfferSkipOutro(
          enabled: true,
          isMovie: false,
          used: false,
          position: total - const Duration(seconds: 20),
          duration: total,
        ),
        isTrue,
      );
      expect(
        shouldOfferSkipOutro(
          enabled: false,
          isMovie: false,
          used: false,
          position: total - const Duration(seconds: 20),
          duration: total,
        ),
        isFalse,
      );
      const IntroWindow known = IntroWindow(
        start: Duration(minutes: 22),
        end: Duration(minutes: 23),
      );
      expect(
        shouldOfferSkipOutro(
          enabled: true,
          isMovie: false,
          used: false,
          position: const Duration(minutes: 22, seconds: 10),
          duration: total,
          window: known,
        ),
        isTrue,
      );
    });
  });

  group('next episode card timing', () {
    const Duration total = Duration(minutes: 24);
    test('never at the start, only in the last two minutes or credits', () {
      expect(
        shouldShowNextCard(
          position: const Duration(seconds: 5),
          duration: total,
          hasNext: true,
          dismissed: false,
        ),
        isFalse,
      );
      expect(
        shouldShowNextCard(
          position: total - const Duration(minutes: 2, seconds: 1),
          duration: total,
          hasNext: true,
          dismissed: false,
        ),
        isFalse,
      );
      expect(
        shouldShowNextCard(
          position: total - const Duration(minutes: 2),
          duration: total,
          hasNext: true,
          dismissed: false,
        ),
        isTrue,
      );
      expect(
        shouldShowNextCard(
          position: const Duration(minutes: 10),
          duration: total,
          hasNext: true,
          dismissed: false,
          creditsStart: const Duration(minutes: 9),
        ),
        isTrue,
      );
      expect(
        shouldShowNextCard(
          position: total - const Duration(minutes: 1),
          duration: total,
          hasNext: false,
          dismissed: false,
        ),
        isFalse,
      );
      expect(
        shouldShowNextCard(
          position: total - const Duration(minutes: 1),
          duration: total,
          hasNext: true,
          dismissed: true,
        ),
        isFalse,
      );
      expect(
        nextEpisodeCountdown(
          position: total - const Duration(seconds: 45),
          duration: total,
        ),
        45,
      );
    });
  });

  group('error classification', () {
    test('offline, region block, expired link and decode errors', () {
      expect(
        classifyPlaybackError(online: false, message: 'timeout'),
        PlaybackErrorKind.offline,
      );
      expect(
        classifyPlaybackError(online: true, message: 'HTTP error 403 Forbidden'),
        PlaybackErrorKind.geoBlocked,
      );
      expect(
        classifyPlaybackError(online: true, message: 'HTTP error 404'),
        PlaybackErrorKind.linkExpired,
      );
      expect(
        classifyPlaybackError(online: true, message: 'failed to decode stream'),
        PlaybackErrorKind.decode,
      );
      expect(
        classifyPlaybackError(
          online: true,
          message: 'connection reset',
          allServersFailed: true,
        ),
        PlaybackErrorKind.serverFailed,
      );
    });
  });

  test('controls stay visible while paused or failed, never while locked', () {
    expect(
      shouldShowControls(
        overlay: false,
        playing: false,
        ready: true,
        loading: false,
        buffering: false,
        error: false,
        locked: false,
      ),
      isTrue,
    );
    expect(
      shouldShowControls(
        overlay: false,
        playing: true,
        ready: true,
        loading: false,
        buffering: true,
        error: false,
        locked: false,
      ),
      isTrue,
    );
    expect(
      shouldShowControls(
        overlay: false,
        playing: true,
        ready: true,
        loading: false,
        buffering: false,
        error: false,
        locked: false,
      ),
      isFalse,
    );
    expect(
      shouldShowControls(
        overlay: true,
        playing: true,
        ready: true,
        loading: false,
        buffering: false,
        error: true,
        locked: true,
      ),
      isFalse,
    );
  });

  group('per-anime options and preferences', () {
    test('speed, fit and subtitle round-trip per anime', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      const AnimeRef anime = AnimeRef(sourceId: 's', key: 'a');
      final ProviderContainer container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      await container
          .read(playerAnimeOptionsProvider.notifier)
          .save(
            anime,
            const PlayerAnimeOptions(
              speed: 1.5,
              fit: PlayerFit.ratio16x9,
              subtitleLanguage: 'العربية',
            ),
          );
      final PlayerAnimeOptions restored = container
          .read(playerAnimeOptionsProvider.notifier)
          .optionsFor(anime);
      expect(restored.speed, 1.5);
      expect(restored.fit, PlayerFit.ratio16x9);
      expect(restored.subtitleLanguage, 'العربية');
      expect(prefs.getString(StorageKeys.playerAnimeOptions), isNotNull);

      final ProviderContainer second = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(second.dispose);
      final PlayerAnimeOptions persisted = second
          .read(playerAnimeOptionsProvider.notifier)
          .optionsFor(anime);
      expect(persisted.speed, 1.5);
      expect(persisted.fit, PlayerFit.ratio16x9);
      expect(persisted.subtitleLanguage, 'العربية');
      expect(PlayerFit.contain.next, PlayerFit.cover);
      expect(PlayerFit.ratio4x3.next, PlayerFit.contain);
    });

    test('new player options default off and round-trip', () {
      const PlayerPreferences defaults = PlayerPreferences();
      expect(defaults.fallbackQuality, isNull);
      expect(defaults.autoQuality, isFalse);
      expect(defaults.loudnessNormalize, isFalse);
      expect(defaults.dialogueBoost, isFalse);
      expect(defaults.nightWarmth, 0);
      expect(defaults.doubleTapSeek, isTrue);

      final PlayerPreferences restored = PlayerPreferences.fromJson(
        defaults
            .copyWith(
              quality: '720p',
              fallbackQuality: '480p',
              autoQuality: true,
              loudnessNormalize: true,
              dialogueBoost: true,
              skipOutro: false,
              nightWarmth: 0.4,
              doubleTapSeek: false,
            )
            .toJson(),
      );
      expect(restored.quality, '720p');
      expect(restored.fallbackQuality, '480p');
      expect(restored.autoQuality, isTrue);
      expect(restored.loudnessNormalize, isTrue);
      expect(restored.dialogueBoost, isTrue);
      expect(restored.skipOutro, isFalse);
      expect(restored.nightWarmth, 0.4);
      expect(restored.doubleTapSeek, isFalse);
    });
  });

  group('player chrome', () {
    test('enter locks landscape immersive and restore returns portrait', () async {
      final List<String> calls = <String>[];
      final PlayerChrome chrome = PlayerChrome(
        setOrientations: (List<DeviceOrientation> values) async {
          calls.add('o:${values.map((DeviceOrientation e) => e.name).join(',')}');
        },
        setUiMode: (SystemUiMode mode) async {
          calls.add('ui:${mode.name}');
        },
      );
      await chrome.enter();
      expect(chrome.entered, isTrue);
      expect(calls, <String>[
        'ui:immersiveSticky',
        'o:landscapeLeft,landscapeRight',
      ]);
      calls.clear();
      await chrome.lock(DeviceOrientation.landscapeRight);
      expect(calls, <String>['o:landscapeRight']);
      calls.clear();
      await chrome.restore();
      expect(chrome.entered, isFalse);
      expect(chrome.rotationLocked, isFalse);
      expect(calls, <String>[
        'o:portraitUp',
        'ui:edgeToEdge',
      ]);
      // Restoring again on another exit path is safe.
      calls.clear();
      await chrome.restore();
      expect(calls, <String>[
        'o:portraitUp',
        'ui:edgeToEdge',
      ]);
    });
  });
}
