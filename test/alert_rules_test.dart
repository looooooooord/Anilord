import 'package:anilord/features/notifications/domain/alert_rules.dart';
import 'package:flutter_test/flutter_test.dart';

EpisodeAlert alert(int episode, {String work = 'w1', bool movie = false}) =>
    EpisodeAlert(
      workId: work,
      episodeId: 'e$episode',
      title: 'Anime $work',
      episodeNumber: episode,
      isMovie: movie,
    );

void main() {
  group('deduplication', () {
    test('the same episode never notifies twice', () {
      final AlertPlan plan = planEpisodeAlerts(
        candidates: <EpisodeAlert>[alert(1), alert(1)],
        notifiedKeys: const <String>{},
        libraryWorkIds: const <String>{},
        newEpisodes: true,
        libraryAlerts: true,
      );
      expect(plan.individual.length, 1);
      expect(plan.individual.single.key, 'w1|e1');
    });

    test('an already notified key is skipped after a restart', () {
      final AlertPlan plan = planEpisodeAlerts(
        candidates: <EpisodeAlert>[alert(1), alert(2)],
        notifiedKeys: <String>{alert(1).key},
        libraryWorkIds: const <String>{},
        newEpisodes: true,
        libraryAlerts: true,
      );
      expect(plan.individual.map((EpisodeAlert item) => item.episodeNumber), <int>[
        2,
      ]);
    });

    test('the work id is part of the key', () {
      expect(alert(1, work: 'a').key, isNot(alert(1, work: 'b').key));
    });

    test('remembered keys are pruned to the newest', () {
      final List<String> keys = <String>[
        for (int index = 0; index < 10; index++) 'k$index',
      ];
      expect(pruneKeys(keys, limit: 4), <String>['k6', 'k7', 'k8', 'k9']);
      expect(pruneKeys(keys, limit: 100).length, 10);
    });
  });

  group('baseline', () {
    test('the first run never floods the user', () {
      expect(
        freshAfterBaseline(
          feed: <EpisodeAlert>[alert(1), alert(2), alert(3)],
          seen: const <String>{},
          primed: false,
        ),
        isEmpty,
      );
    });

    test('only episodes after the baseline are fresh', () {
      final List<EpisodeAlert> fresh = freshAfterBaseline(
        feed: <EpisodeAlert>[alert(1), alert(2), alert(3)],
        seen: <String>{alert(1).key, alert(2).key},
        primed: true,
      );
      expect(fresh.single.episodeNumber, 3);
    });

    test('a duplicate later in the same feed is dropped', () {
      final List<EpisodeAlert> fresh = freshAfterBaseline(
        feed: <EpisodeAlert>[alert(4), alert(4)],
        seen: const <String>{},
        primed: true,
      );
      expect(fresh.length, 1);
    });
  });

  group('per-check cap and grouping', () {
    test('three or fewer stay individual', () {
      final AlertPlan plan = planEpisodeAlerts(
        candidates: <EpisodeAlert>[alert(1), alert(2), alert(3)],
        notifiedKeys: const <String>{},
        libraryWorkIds: const <String>{},
        newEpisodes: true,
        libraryAlerts: true,
      );
      expect(plan.individual.length, 3);
      expect(plan.digest, isEmpty);
    });

    test('the rest collapse into one summary', () {
      final AlertPlan plan = planEpisodeAlerts(
        candidates: <EpisodeAlert>[
          for (int index = 1; index <= kMaxIndividualAlerts + 4; index++)
            alert(index),
        ],
        notifiedKeys: const <String>{},
        libraryWorkIds: const <String>{},
        newEpisodes: true,
        libraryAlerts: true,
      );
      expect(plan.individual.length, kMaxIndividualAlerts);
      expect(plan.digest.length, 4);
      expect(plan.digest.first.episodeNumber, kMaxIndividualAlerts + 1);
    });
  });

  group('settings and content gate', () {
    test('new-episode alerts can be off without touching library ones', () {
      final AlertPlan plan = planEpisodeAlerts(
        candidates: <EpisodeAlert>[alert(1), alert(2, work: 'w2')],
        notifiedKeys: const <String>{},
        libraryWorkIds: <String>{'w1'},
        newEpisodes: false,
        libraryAlerts: true,
      );
      expect(plan.individual.single.workId, 'w1');
    });

    test('library alerts off silences only library titles', () {
      final AlertPlan plan = planEpisodeAlerts(
        candidates: <EpisodeAlert>[alert(1), alert(2, work: 'w2')],
        notifiedKeys: const <String>{},
        libraryWorkIds: <String>{'w1'},
        newEpisodes: true,
        libraryAlerts: false,
      );
      expect(plan.individual.single.workId, 'w2');
    });

    test('both switches off means silence', () {
      final AlertPlan plan = planEpisodeAlerts(
        candidates: <EpisodeAlert>[alert(1)],
        notifiedKeys: const <String>{},
        libraryWorkIds: const <String>{},
        newEpisodes: false,
        libraryAlerts: false,
      );
      expect(plan.isEmpty, isTrue);
    });

    test('a +18 work that the gate hides never notifies', () {
      expect(mayNotifyWork(hiddenByGate: true), isFalse);
      expect(mayNotifyWork(hiddenByGate: false), isTrue);
    });

    test('remembered keys cover the whole plan', () {
      final AlertPlan plan = planEpisodeAlerts(
        candidates: <EpisodeAlert>[
          for (int index = 1; index <= 5; index++) alert(index),
        ],
        notifiedKeys: const <String>{},
        libraryWorkIds: const <String>{},
        newEpisodes: true,
        libraryAlerts: true,
      );
      final List<String> keys = <String>[
        ...keysToRemember(plan.individual),
        ...keysToRemember(plan.digest),
      ];
      expect(keys.length, 5);
      expect(keys.toSet().length, 5);
    });
  });

  group('reminders', () {
    test('the repeats are capped', () {
      expect(reminderRepeatsLeft(delivered: 1), 2);
      expect(reminderRepeatsLeft(delivered: 3), 0);
      expect(reminderRepeatsLeft(delivered: 9), 0);
    });

    test('the delays grow and stop after the third', () {
      expect(reminderRepeatDelay(1), const Duration(minutes: 30));
      expect(reminderRepeatDelay(2), const Duration(hours: 2));
      expect(reminderRepeatDelay(3), const Duration(hours: 6));
    });
  });
}
