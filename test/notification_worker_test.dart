import 'dart:ui' show Locale;

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/anime_source.dart';
import 'package:anilord/core/sources/config/source_config.dart';
import 'package:anilord/core/sources/failures/anime_failure.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/features/notifications/data/notification_run_store.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';
import 'package:anilord/features/notifications/data/notification_worker.dart';
import 'package:anilord/features/notifications/domain/alert_rules.dart';
import 'package:anilord/features/notifications/domain/alert_text.dart';
import 'package:anilord/features/notifications/domain/notification_check.dart';
import 'package:anilord/features/notifications/domain/notification_preferences.dart';
import 'package:anilord/features/notifications/domain/notification_report.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

LatestEpisode _episode({
  String work = 'w1',
  String ep = 'e1',
  int number = 1,
  String title = 'Anime',
  List<String> genres = const <String>[],
  bool movie = false,
}) {
  return LatestEpisode(
    animeRef: AnimeRef(sourceId: 's1', key: work),
    animeTitle: title,
    episodeRef: EpisodeRef(sourceId: 's1', animeKey: work, key: ep),
    episodeNumber: number,
    coverUrl: '',
    genres: genres,
    releasedAt: DateTime(2026, 12, 20),
    isMovie: movie,
  );
}

class _FakeSource implements AnimeSource {
  _FakeSource(
    this._id, {
    this.items = const <LatestEpisode>[],
    this.fail = false,
  });

  final String _id;
  final List<LatestEpisode> items;
  final bool fail;

  @override
  String get id => _id;

  @override
  FilterCapabilities get filterCapabilities => const FilterCapabilities.none();

  @override
  bool isRealCover(String? url) => url != null && url.trim().isNotEmpty;

  @override
  Future<PagedResult<LatestEpisode>> getLatestEpisodes(int page) async {
    if (fail) throw const NotFoundFailure();
    return PagedResult<LatestEpisode>(items: items, hasNextPage: false);
  }

  @override
  Future<PagedResult<AnimeSummary>> getFeatured(int page) async =>
      const PagedResult<AnimeSummary>(
        items: <AnimeSummary>[],
        hasNextPage: false,
      );

  @override
  Future<PagedResult<AnimeSummary>> search(
    String query,
    AnimeFilters filters,
    int page,
  ) async => const PagedResult<AnimeSummary>(
    items: <AnimeSummary>[],
    hasNextPage: false,
  );

  @override
  Future<AnimeDetails> getDetails(AnimeRef ref) async =>
      throw const NotFoundFailure();

  @override
  Future<List<Episode>> getEpisodes(AnimeRef ref) async => const <Episode>[];

  @override
  Future<List<VideoServer>> getServers(EpisodeRef ref) async =>
      const <VideoServer>[];
}

class _ShowCall {
  _ShowCall({
    required this.id,
    required this.title,
    required this.body,
    required this.payload,
    required this.details,
  });

  final int id;
  final String? title;
  final String? body;
  final String? payload;
  final NotificationDetails details;
}

class _FakeBackend implements NotificationTaskBackend {
  int initializeCalls = 0;
  final List<Map<String, Object?>> periodic = <Map<String, Object?>>[];
  final List<String> cancelled = <String>[];
  final List<String> oneOff = <String>[];

  @override
  Future<void> initialize(Function callback) async {
    initializeCalls++;
  }

  @override
  Future<void> registerPeriodic({
    required String uniqueName,
    required String taskName,
    required Duration frequency,
    required bool requiresBatteryNotLow,
    required bool update,
  }) async {
    periodic.add(<String, Object?>{
      'uniqueName': uniqueName,
      'taskName': taskName,
      'frequency': frequency,
      'requiresBatteryNotLow': requiresBatteryNotLow,
      'update': update,
    });
  }

  @override
  Future<void> cancel(String uniqueName) async {
    cancelled.add(uniqueName);
  }

  @override
  Future<void> registerOneOff({
    required String uniqueName,
    required String taskName,
    required Duration initialDelay,
  }) async {
    oneOff.add(uniqueName);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('baseline and de-duplication', () {
    test('first run records a baseline and never floods', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<LatestEpisode> items = <LatestEpisode>[
        _episode(ep: 'e1'),
        _episode(ep: 'e2', number: 2),
      ];
      final NotificationSeenStore store = NotificationSeenStore(prefs);
      final NotificationSeen before = await store.load();
      final FreshEpisodes first = selectFreshEpisodes(
        items: items,
        seen: before.keys,
        primed: before.primed,
        lastRunAt: before.lastRunAt,
        now: DateTime(2026, 12, 22, 10),
        gate: ContentGate.open,
      );
      expect(first.isBaseline, isTrue);
      expect(first.fresh, isEmpty);
      expect(first.baselineKeys, hasLength(2));

      await store.save(
        NotificationSeen(
          primed: true,
          keys: <String>{...before.keys, ...?first.baselineKeys},
          lastRunAt: DateTime(2026, 12, 22, 10),
        ),
      );

      // A new store instance stands for a restart: the baseline survives.
      final NotificationSeen restarted = await NotificationSeenStore(
        prefs,
      ).load();
      expect(restarted.primed, isTrue);
      expect(restarted.keys, hasLength(2));
      final FreshEpisodes same = selectFreshEpisodes(
        items: items,
        seen: restarted.keys,
        primed: restarted.primed,
        lastRunAt: restarted.lastRunAt,
        now: DateTime(2026, 12, 22, 10, 20),
        gate: ContentGate.open,
      );
      expect(same.isBaseline, isFalse);
      expect(same.baselineKeys, isNull);
      expect(same.fresh, isEmpty);

      final List<LatestEpisode> added = <LatestEpisode>[
        ...items,
        _episode(ep: 'e3', number: 3),
      ];
      final FreshEpisodes next = selectFreshEpisodes(
        items: added,
        seen: restarted.keys,
        primed: restarted.primed,
        lastRunAt: restarted.lastRunAt,
        now: DateTime(2026, 12, 22, 10, 40),
        gate: ContentGate.open,
      );
      expect(next.isBaseline, isFalse);
      expect(next.fresh.single.episodeId, added.last.episodeRef.opaque);
    });

    test('a long gap records a fresh baseline instead of a flood', () {
      final FreshEpisodes result = selectFreshEpisodes(
        items: <LatestEpisode>[_episode(ep: 'e1'), _episode(ep: 'e2')],
        seen: const <String>{},
        primed: true,
        lastRunAt: DateTime(2026, 12, 1),
        now: DateTime(2026, 12, 22),
        gate: ContentGate.open,
      );
      expect(result.isBaseline, isTrue);
      expect(result.fresh, isEmpty);
      expect(result.skippedAsBaseline, 2);
    });

    test('notified keys are remembered across a restart', () {
      const EpisodeAlert alert = EpisodeAlert(
        workId: 'w1',
        episodeId: 'e1',
        title: 'T',
        episodeNumber: 1,
      );
      final List<String> remembered = pruneKeys(<String>[
        alert.key,
        ...<String>[for (int i = 0; i < 10; i++) 'k$i'],
      ]);
      final List<EpisodeAlert> alerts = <EpisodeAlert>[alert];
      final AlertPlan plan = planEpisodeAlerts(
        candidates: alerts,
        notifiedKeys: <String>{alert.key},
        libraryWorkIds: const <String>{},
        newEpisodes: true,
        libraryAlerts: true,
      );
      expect(remembered, contains(alert.key));
      expect(plan.isEmpty, isTrue);
    });
  });

  group('filters', () {
    test('the +18 gate hides adult work', () {
      final FreshEpisodes result = selectFreshEpisodes(
        items: <LatestEpisode>[
          _episode(ep: 'e1', genres: const <String>['Hentai']),
          _episode(ep: 'e2', number: 2, genres: const <String>['Action']),
        ],
        seen: const <String>{},
        primed: true,
        lastRunAt: DateTime(2026, 12, 21),
        now: DateTime(2026, 12, 22),
        gate: const ContentGate(hidesAdult: true),
      );
      expect(result.fresh.single.episodeNumber, 2);
      expect(result.filteredAdult, 1);
    });

    test('incognito mode silences every item', () {
      final FreshEpisodes result = selectFreshEpisodes(
        items: <LatestEpisode>[_episode(ep: 'e1'), _episode(ep: 'e2')],
        seen: const <String>{},
        primed: true,
        lastRunAt: DateTime(2026, 12, 21),
        now: DateTime(2026, 12, 22),
        gate: ContentGate.open,
        incognito: true,
      );
      expect(result.fresh, isEmpty);
      expect(result.filteredIncognito, 2);
      expect(result.isBaseline, isFalse);
    });

    test('content type disables only the excluded catalogues', () {
      final SourceConfig narrowed = applyContentPreferences(
        SourceConfig.bundled,
        const ContentPreferences(kinds: <ContentKind>{ContentKind.anime}),
      );
      expect(narrowed.isEnabled('catalogue'), isTrue);
      expect(narrowed.isEnabled('cartoon-sp'), isFalse);
      expect(narrowed.isEnabled('cartoon-tg'), isFalse);
      // No stored choice means every catalogue, never an empty feed.
      final ContentPreferences stored = ContentPreferences.fromStored(null);
      expect(stored.kinds, ContentKind.values.toSet());
    });

    test('the repository hides +18 items under the gate', () async {
      final AnimeRepository repository = AnimeRepository(
        sources: <AnimeSource>[
          _FakeSource(
            'one',
            items: <LatestEpisode>[
              _episode(ep: 'e1', genres: const <String>['Ecchi']),
              _episode(ep: 'e2', number: 2, genres: const <String>['Action']),
            ],
          ),
        ],
        gate: () => const ContentGate(hidesAdult: true),
      );
      final PagedResult<LatestEpisode> result = await repository
          .latestEpisodes(forceRefresh: true);
      expect(result.items.single.animeTitle, 'Anime');
      expect(result.items.single.episodeRef.key, 'e2');
    });
  });

  group('source isolation', () {
    test('a failing source does not stop the others', () async {
      final Map<String, ({bool ok, int items})> observed =
          <String, ({bool ok, int items})>{};
      final AnimeRepository repository = AnimeRepository(
        sources: <AnimeSource>[
          _FakeSource('bad', fail: true),
          _FakeSource(
            'good',
            items: <LatestEpisode>[_episode(title: 'Good', ep: 'g1')],
          ),
        ],
        timeout: const Duration(seconds: 2),
        onFeedSource: (String id, bool ok, int items) {
          observed[id] = (ok: ok, items: items);
        },
      );
      final PagedResult<LatestEpisode> result = await repository
          .latestEpisodes(forceRefresh: true);
      expect(result.items.single.animeTitle, 'Good');
      expect(observed['bad']?.ok, isFalse);
      expect(observed['good']?.ok, isTrue);
      expect(observed['good']?.items, 1);
    });
  });

  group('per-check cap and grouping', () {
    test('three individual cards and one summary for the rest', () {
      final List<EpisodeAlert> alerts = <EpisodeAlert>[
        for (int index = 1; index <= 7; index++)
          EpisodeAlert(
            workId: 'w$index',
            episodeId: 'e$index',
            title: 'Anime $index',
            episodeNumber: index,
          ),
      ];
      final AlertPlan plan = planEpisodeAlerts(
        candidates: alerts,
        notifiedKeys: const <String>{},
        libraryWorkIds: const <String>{},
        newEpisodes: true,
        libraryAlerts: true,
      );
      expect(plan.individual, hasLength(3));
      expect(plan.digest, hasLength(4));
      expect(kMaxIndividualAlerts, 3);
    });
  });

  group('notification text', () {
    final AppLocalizations l10n = lookupAppLocalizations(const Locale('ar'));
    const AppNumbers numbers = AppNumbers(languageCode: 'ar');

    test('an episode says «الحلقة N متوفرة الآن»', () {
      final String body = episodeAlertBody(
        alert: const EpisodeAlert(
          workId: 'w1',
          episodeId: 'e1',
          title: 'T',
          episodeNumber: 7,
        ),
        l10n: l10n,
        numbers: numbers,
      );
      expect(body, 'الحلقة 7 متوفرة الآن 🎉🎉');
    });

    test('a movie uses «فيلم» instead of an episode number', () {
      final String body = episodeAlertBody(
        alert: const EpisodeAlert(
          workId: 'w1',
          episodeId: 'e1',
          title: 'T',
          episodeNumber: 1,
          isMovie: true,
        ),
        l10n: l10n,
        numbers: numbers,
      );
      expect(body, contains('فيلم'));
      expect(body, isNot(contains('الحلقة')));
    });
  });

  group('posting', () {
    tearDown(() => NotificationService.instance.debugConfigure(ready: false));

    test('an image failure still posts the card with the watch action', () async {
      final List<_ShowCall> calls = <_ShowCall>[];
      NotificationService.instance.debugConfigure(
        ready: true,
        enabled: true,
        cover: (String url) async => throw StateError('network down'),
        show:
            ({
              required int id,
              String? title,
              String? body,
              String? payload,
              required NotificationDetails notificationDetails,
            }) async {
              calls.add(
                _ShowCall(
                  id: id,
                  title: title,
                  body: body,
                  payload: payload,
                  details: notificationDetails,
                ),
              );
            },
      );
      final bool posted = await NotificationService.instance
          .showLibraryEpisode(
            id: 42,
            title: 'Anime',
            body: 'الحلقة 1 متوفرة الآن 🎉🎉',
            coverUrl: 'https://example.test/cover.jpg',
            route: '/watch/episode-1',
            highPriority: true,
            watchLabel: 'شاهد الآن',
          );
      expect(posted, isTrue);
      expect(calls, hasLength(1));
      final AndroidNotificationDetails android =
          calls.single.details.android!;
      expect(android.largeIcon, isNull);
      expect(android.styleInformation, isNull);
      expect(android.channelId, NotificationService.libraryChannelId);
      expect(android.importance, Importance.high);
      expect(
        android.actions?.any(
          (AndroidNotificationAction action) =>
              action.id == 'watch' && action.title == 'شاهد الآن',
        ),
        isTrue,
      );
      expect(calls.single.payload, contains('/watch/episode-1'));
    });

    test('a refused permission returns false so the episode retries', () async {
      int shows = 0;
      NotificationService.instance.debugConfigure(
        ready: true,
        enabled: false,
        show:
            ({
              required int id,
              String? title,
              String? body,
              String? payload,
              required NotificationDetails notificationDetails,
            }) async {
              shows++;
            },
      );
      final bool posted = await NotificationService.instance
          .showLibraryEpisode(
            id: 43,
            title: 'Anime',
            body: 'الحلقة 1 متوفرة الآن 🎉🎉',
            coverUrl: '',
            route: '/watch/episode-1',
            highPriority: false,
          );
      expect(posted, isFalse);
      expect(shows, 0);
    });
  });

  group('scheduling', () {
    test('registration is idempotent and turning both switches off cancels', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final _FakeBackend backend = _FakeBackend();
      NotificationScheduler.debugReset(replace: backend);
      addTearDown(() => NotificationScheduler.debugReset());

      const NotificationPreferences on = NotificationPreferences();
      await NotificationScheduler.sync(on);
      await NotificationScheduler.sync(on);

      expect(backend.initializeCalls, 1);
      expect(backend.periodic, hasLength(2));
      expect(
        backend.periodic
            .map((Map<String, Object?> call) => call['uniqueName'])
            .toSet(),
        <String>{'anilord_episode_check'},
      );
      expect(
        backend.periodic.every(
          (Map<String, Object?> call) =>
              call['update'] == true &&
              call['frequency'] == const Duration(minutes: 20) &&
              call['requiresBatteryNotLow'] == true,
        ),
        isTrue,
      );
      expect(backend.cancelled, isEmpty);

      await NotificationScheduler.sync(
        const NotificationPreferences(
          newEpisodes: false,
          libraryAlerts: false,
        ),
      );
      expect(backend.cancelled, contains('anilord_episode_check'));
      expect(backend.cancelled, contains('anilord_episode_flush'));

      final NotificationScheduleState schedule =
          NotificationScheduleStore(
            await SharedPreferences.getInstance(),
          ).load();
      expect(schedule.registered, isFalse);
    });
  });
}
