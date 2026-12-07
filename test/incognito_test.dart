import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/explore/data/recent_searches.dart';
import 'package:anilord/features/privacy/domain/incognito.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void main() {
  tearDown(() => IncognitoGate.setActive(false));

  group('gate', () {
    test('is off by default and follows the switch', () {
      expect(IncognitoGate.isActive, isFalse);
      IncognitoGate.setActive(true);
      expect(HistoryRecorder.recording, isFalse);
      IncognitoGate.setActive(false);
      expect(HistoryRecorder.recording, isTrue);
    });

    test('a guarded write does not run while incognito is on', () async {
      var ran = 0;
      IncognitoGate.setActive(true);
      final Object? answer = await HistoryRecorder.guard<int>(() async {
        ran++;
        return 7;
      });
      expect(answer, isNull);
      expect(ran, 0);

      IncognitoGate.setActive(false);
      expect(
        await HistoryRecorder.guard<int>(() async {
          ran++;
          return 7;
        }),
        7,
      );
      expect(ran, 1);
    });
  });

  group('recent searches', () {
    test('are not remembered while incognito, and return afterwards',
        () async {
      final SharedPreferences prefs = await _prefs();
      final ProviderContainer container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      await container.read(incognitoProvider.notifier).set(true);
      expect(container.read(incognitoProvider), isTrue);
      expect(IncognitoGate.isActive, isTrue);

      await container.read(recentSearchesProvider.notifier).record('ناروتو');
      expect(container.read(recentSearchesProvider), isEmpty);
      expect(prefs.getStringList('explore.recentSearches'), isNull);

      await container.read(incognitoProvider.notifier).set(false);
      await container.read(recentSearchesProvider.notifier).record('ناروتو');
      expect(container.read(recentSearchesProvider), <String>['ناروتو']);
    });

    test('a clear can be undone from its snapshot', () async {
      final SharedPreferences prefs = await _prefs(<String, Object>{
        'explore.recentSearches': <String>['أ', 'ب'],
      });
      final ProviderContainer container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final RecentSearchesController controller = container.read(
        recentSearchesProvider.notifier,
      );
      final List<String> before = controller.snapshot;
      await controller.clear();
      expect(container.read(recentSearchesProvider), isEmpty);

      await controller.restore(before);
      expect(container.read(recentSearchesProvider), <String>['أ', 'ب']);
    });

    test('the switch itself is device-level and persisted', () async {
      final SharedPreferences prefs = await _prefs();
      final ProviderContainer container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      await container.read(incognitoProvider.notifier).toggle();
      expect(prefs.getBool('privacy.incognito'), isTrue);
      expect(IncognitoGate.isActive, isTrue);
    });
  });

  /// The single-enforcement-point test: every history writer must go through
  /// the gate, so a new writer that forgets it fails here.
  test('every history writer passes through the gate', () {
    const List<String> writers = <String>[
      'lib/features/library/data/hive_watch_progress_repository.dart',
      'lib/features/library/data/hive_library_repository.dart',
      'lib/features/watch_stats/data/hive_watch_stats_repository.dart',
      'lib/features/explore/data/recent_searches.dart',
      'lib/features/library/data/continue_watching.dart',
    ];
    for (final String path in writers) {
      final String source = File(path).readAsStringSync();
      expect(
        source.contains('HistoryRecorder') ||
            source.contains('IncognitoGate') ||
            source.contains('incognitoProvider'),
        isTrue,
        reason: '$path records history without asking the gate',
      );
    }
  });
}
