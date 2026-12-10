import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/features/notifications/domain/episode_alerts.dart';
import 'package:anilord/features/notifications/domain/notification_preferences.dart';

LatestEpisode _episode(String show, int number) => LatestEpisode(
  animeRef: AnimeRef(sourceId: 'catalogue', key: show),
  animeTitle: show,
  episodeRef: EpisodeRef(
    sourceId: 'catalogue',
    animeKey: show,
    key: '${show}_$number',
  ),
  episodeNumber: number,
  coverUrl: 'https://example.test/$show.jpg',
);

void main() {
  const NotificationPreferences both = NotificationPreferences();
  const NotificationPreferences libraryOnly = NotificationPreferences(
    newEpisodes: false,
    libraryAlerts: true,
  );

  group('baseline', () {
    test('the first run saves the feed and posts nothing', () {
      final List<LatestEpisode> feed = <LatestEpisode>[
        _episode('a', 1),
        _episode('b', 2),
      ];
      final AlertPlan plan = planEpisodeAlerts(
        items: feed,
        seen: const <String>{},
        primed: false,
        settings: both,
        library: const <String>{},
      );
      expect(plan.baselineOnly, isTrue);
      expect(plan.alerts, isEmpty);
      expect(plan.nextSeen, hasLength(2));
    });

    test('a primed check announces the episodes it has not seen', () {
      final AlertPlan plan = planEpisodeAlerts(
        items: <LatestEpisode>[_episode('a', 1), _episode('b', 2)],
        seen: <String>{_episode('a', 1).episodeRef.opaque},
        primed: true,
        settings: both,
        library: const <String>{},
      );
      expect(plan.baselineOnly, isFalse);
      expect(plan.alerts, hasLength(1));
      expect(plan.alerts.single.episode.animeTitle, 'b');
    });
  });

  group('deduplication', () {
    test('a seen episode never comes back', () {
      final LatestEpisode episode = _episode('a', 1);
      final AlertPlan first = planEpisodeAlerts(
        items: <LatestEpisode>[episode],
        seen: const <String>{},
        primed: true,
        settings: both,
        library: const <String>{},
      );
      expect(first.alerts, hasLength(1));

      final AlertPlan second = planEpisodeAlerts(
        items: <LatestEpisode>[episode],
        seen: first.nextSeen.toSet(),
        primed: true,
        settings: both,
        library: const <String>{},
      );
      expect(second.alerts, isEmpty);
    });

    test('a duplicate inside one feed is announced once', () {
      final LatestEpisode episode = _episode('a', 1);
      final AlertPlan plan = planEpisodeAlerts(
        items: <LatestEpisode>[episode, episode],
        seen: const <String>{},
        primed: true,
        settings: both,
        library: const <String>{},
      );
      expect(plan.alerts, hasLength(1));
      expect(plan.nextSeen, hasLength(1));
    });

    test('the id of an episode is stable and unique', () {
      final EpisodeAlert first = EpisodeAlert(
        episode: _episode('a', 1),
        inLibrary: false,
      );
      final EpisodeAlert same = EpisodeAlert(
        episode: _episode('a', 1),
        inLibrary: true,
      );
      final EpisodeAlert other = EpisodeAlert(
        episode: _episode('a', 2),
        inLibrary: false,
      );
      expect(episodeAlertId(first), episodeAlertId(same));
      expect(episodeAlertId(first), isNot(episodeAlertId(other)));
      expect(episodeAlertId(first), greaterThan(0));
    });
  });

  group('library', () {
    test('library episodes come first even when they appear later', () {
      final LatestEpisode regular = _episode('regular', 1);
      final LatestEpisode saved = _episode('saved', 2);
      final AlertPlan plan = planEpisodeAlerts(
        items: <LatestEpisode>[regular, saved],
        seen: const <String>{},
        primed: true,
        settings: both,
        library: <String>{saved.animeRef.opaque},
      );
      expect(
        plan.alerts.map((EpisodeAlert alert) => alert.episode.animeTitle),
        <String>['saved', 'regular'],
      );
      expect(plan.alerts.first.inLibrary, isTrue);
    });

    test('the library switch alone delivers library episodes', () {
      final LatestEpisode regular = _episode('regular', 1);
      final LatestEpisode saved = _episode('saved', 2);
      final AlertPlan plan = planEpisodeAlerts(
        items: <LatestEpisode>[regular, saved],
        seen: const <String>{},
        primed: true,
        settings: libraryOnly,
        library: <String>{saved.animeRef.opaque},
      );
      expect(plan.alerts, hasLength(1));
      expect(plan.alerts.single.episode.animeTitle, 'saved');
    });

    test('a library title ignored while the switch is off is not sent later', () {
      final LatestEpisode saved = _episode('saved', 2);
      final AlertPlan off = planEpisodeAlerts(
        items: <LatestEpisode>[saved],
        seen: const <String>{},
        primed: true,
        settings: const NotificationPreferences(
          newEpisodes: true,
          libraryAlerts: false,
        ),
        library: <String>{saved.animeRef.opaque},
      );
      expect(off.alerts, isEmpty);
      final AlertPlan on = planEpisodeAlerts(
        items: <LatestEpisode>[saved],
        seen: off.nextSeen.toSet(),
        primed: true,
        settings: both,
        library: <String>{saved.animeRef.opaque},
      );
      expect(on.alerts, isEmpty);
    });
  });

  group('filters', () {
    test('both switches off keeps nothing in the plan', () {
      final AlertPlan plan = planEpisodeAlerts(
        items: <LatestEpisode>[_episode('a', 1)],
        seen: const <String>{},
        primed: true,
        settings: const NotificationPreferences(
          newEpisodes: false,
          libraryAlerts: false,
        ),
        library: const <String>{},
      );
      expect(plan.alerts, isEmpty);
    });

    test('the seen history stays bounded', () {
      final List<LatestEpisode> feed = <LatestEpisode>[
        for (var i = 0; i < 10; i++) _episode('a', i),
      ];
      final AlertPlan plan = planEpisodeAlerts(
        items: feed,
        seen: <String>{
          for (var i = 0; i < kMaxSeenEpisodes + 20; i++) 'old-$i',
        },
        primed: true,
        settings: both,
        library: const <String>{},
      );
      expect(plan.nextSeen, hasLength(kMaxSeenEpisodes));
      expect(plan.nextSeen.first, feed.first.episodeRef.opaque);
    });
  });
}
