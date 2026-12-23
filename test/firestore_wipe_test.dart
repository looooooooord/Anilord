import 'dart:async';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/session/firestore_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SYNC-02 bounded pending wipe', () {
    test('does nothing when no wipe is pending', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences preferences = await SharedPreferences.getInstance();
      int calls = 0;
      await ensurePendingFirestoreWipeDone(
        preferences: preferences,
        wipe: () async => calls++,
      );
      expect(calls, 0);
    });

    test('clears the flag after a successful wipe', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageKeys.firestorePendingWipe: true,
      });
      final SharedPreferences preferences = await SharedPreferences.getInstance();
      int calls = 0;
      await ensurePendingFirestoreWipeDone(
        preferences: preferences,
        wipe: () async => calls++,
      );
      expect(calls, 1);
      expect(preferences.containsKey(StorageKeys.firestorePendingWipe), isFalse);
    });

    test('a slow wipe is bounded by the timeout and keeps the flag', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageKeys.firestorePendingWipe: true,
      });
      final SharedPreferences preferences = await SharedPreferences.getInstance();
      final Stopwatch watch = Stopwatch()..start();
      await ensurePendingFirestoreWipeDone(
        preferences: preferences,
        wipe: () => Completer<void>().future,
        timeout: const Duration(milliseconds: 20),
      );
      watch.stop();
      expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
      expect(preferences.getBool(StorageKeys.firestorePendingWipe), isTrue);
    });

    test('a failing wipe does not throw and keeps the flag', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageKeys.firestorePendingWipe: true,
      });
      final SharedPreferences preferences = await SharedPreferences.getInstance();
      await ensurePendingFirestoreWipeDone(
        preferences: preferences,
        wipe: () async => throw StateError('cache busy'),
      );
      expect(preferences.getBool(StorageKeys.firestorePendingWipe), isTrue);
    });
  });
}
