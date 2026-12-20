import 'dart:io';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/session/account_data_purge.dart';
import 'package:anilord/core/session/session_providers.dart';
import 'package:anilord/core/session/session_scope.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/watch_stats/data/watch_stats_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ScopeController extends Notifier<SessionScope> {
  @override
  SessionScope build() => SessionScope.guest;

  void setScope(SessionScope scope) => state = scope;
}

final _scopeProvider = NotifierProvider<_ScopeController, SessionScope>(
  _ScopeController.new,
);

const AppUser _accountA = AppUser(id: 'a', displayName: 'A');
const AppUser _accountB = AppUser(id: 'b', displayName: 'B');

void main() {
  group('SessionScope', () {
    test('an account carries its own uid, a guest has its own scope', () {
      expect(SessionScope.forUser(null).id, SessionScope.none.id);
      expect(SessionScope.forUser(const AppUser.guest()).isGuest, isTrue);
      expect(SessionScope.forUser(_accountA).id, 'user:a');
      expect(SessionScope.forUser(_accountB).id, isNot('user:a'));
    });

    test('signing in keeps the device, anything else starts empty', () {
      // First account on the device: sign-in and guest-to-account are merges.
      expect(
        SessionScope.requiresPurge(
          SessionScope.none,
          SessionScope.forUser(_accountA),
        ),
        isFalse,
      );
      expect(
        SessionScope.requiresPurge(
          SessionScope.guest,
          SessionScope.forUser(_accountA),
        ),
        isFalse,
      );
      // A sign-out, a guest ending and a different account are wipes.
      expect(
        SessionScope.requiresPurge(
          SessionScope.forUser(_accountA),
          SessionScope.none,
        ),
        isTrue,
      );
      expect(
        SessionScope.requiresPurge(
          SessionScope.forUser(_accountA),
          SessionScope.guest,
        ),
        isTrue,
      );
      expect(
        SessionScope.requiresPurge(
          SessionScope.forUser(_accountA),
          SessionScope.forUser(_accountB),
        ),
        isTrue,
      );
      expect(
        SessionScope.requiresPurge(
          SessionScope.forUser(_accountA),
          SessionScope.forUser(_accountA),
        ),
        isFalse,
      );
    });
  });

  group('AccountDataPurge', () {
    setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

    test(
      'removes every account record and keeps device-level choices',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          StorageKeys.themeMode: 'dark',
          StorageKeys.locale: 'ar',
          StorageKeys.textScale: 'large',
          StorageKeys.setupDone: true,
          StorageKeys.updateDismissedVersion: '1.4.0',
          'sources.config': '{}',
          'downloads.preferences': '{}',
          'auth.session': '{}',
          StorageKeys.sessionScope: 'user:a',
          StorageKeys.firestorePendingWipe: true,
          StorageKeys.continueWatchingHidden: <String>['anime'],
          StorageKeys.recentSearches: <String>['query'],
          StorageKeys.notificationSeenEpisodes: <String>['episode'],
          StorageKeys.librarySort: 'title',
          StorageKeys.contentKinds: '[]',
          'sync_outbox': '[{"id":"x"}]',
        });
        final SharedPreferences preferences =
            await SharedPreferences.getInstance();

        await AccountDataPurge.wipePreferences(preferences);

        for (final String kept in <String>[
          StorageKeys.themeMode,
          StorageKeys.locale,
          StorageKeys.textScale,
          StorageKeys.setupDone,
          StorageKeys.updateDismissedVersion,
          'sources.config',
          'downloads.preferences',
          'auth.session',
          StorageKeys.firestorePendingWipe,
        ]) {
          expect(preferences.containsKey(kept), isTrue, reason: kept);
        }
        for (final String removed in <String>[
          StorageKeys.sessionScope,
          StorageKeys.continueWatchingHidden,
          StorageKeys.recentSearches,
          StorageKeys.notificationSeenEpisodes,
          StorageKeys.librarySort,
          StorageKeys.contentKinds,
          'sync_outbox',
        ]) {
          expect(preferences.containsKey(removed), isFalse, reason: removed);
        }
      },
    );
  });

  group('boxes and providers', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('session_isolation_test');
      Hive.init(dir.path);
    });

    tearDown(() async {
      await Hive.close();
      try {
        await dir.delete(recursive: true);
      } on Object {
        // The temporary folder may already be gone.
      }
    });

    test(
      'wipeBoxes empties every user-data box and leaves it usable',
      () async {
        for (final String name in AccountDataPurge.boxes) {
          final Box<dynamic> box = await Hive.openBox<dynamic>(name);
          await box.put('k', <String, Object?>{'value': name});
        }

        await AccountDataPurge.wipeBoxes();

        for (final String name in AccountDataPurge.boxes) {
          expect(Hive.isBoxOpen(name), isTrue, reason: name);
          expect(Hive.box<dynamic>(name).isEmpty, isTrue, reason: name);
        }
      },
    );

    test(
      'user-data providers rebuild when the session scope changes',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final SharedPreferences preferences =
            await SharedPreferences.getInstance();
        await Hive.openBox<dynamic>('library_entries');
        await Hive.openBox<dynamic>('watch_progress');
        await Hive.openBox<dynamic>('watch_stats');

        final ProviderContainer container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(preferences),
            sessionScopeProvider.overrideWith(
              (Ref ref) => ref.watch(_scopeProvider),
            ),
          ],
        );
        addTearDown(container.dispose);

        final Object libraryBefore = container.read(libraryRepositoryProvider);
        final Object progressBefore = container.read(
          watchProgressRepositoryProvider,
        );
        final Object statsBefore = container.read(watchStatsRepositoryProvider);

        container
            .read(_scopeProvider.notifier)
            .setScope(SessionScope.forUser(_accountB));

        expect(
          identical(container.read(libraryRepositoryProvider), libraryBefore),
          isFalse,
        );
        expect(
          identical(
            container.read(watchProgressRepositoryProvider),
            progressBefore,
          ),
          isFalse,
        );
        expect(
          identical(container.read(watchStatsRepositoryProvider), statsBefore),
          isFalse,
        );
      },
    );
  });
}
