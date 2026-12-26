import 'dart:async';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/startup/app_bootstrap.dart';
import 'package:anilord/core/startup/startup_guard.dart';
import 'package:anilord/core/startup/startup_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('first-frame local steps start together and never wait for each other', () async {
    final List<String> events = <String>[];
    final Completer<void> preferences = Completer<void>();
    final Completer<void> storage = Completer<void>();
    final AppBootstrap bootstrap = AppBootstrap(
      guard: StartupGuard(),
      loadPreferences: () async {
        events.add('preferences.start');
        await preferences.future;
        events.add('preferences.end');
        return null;
      },
      openMinimumStorage: () async {
        events.add('storage.start');
        await storage.future;
        events.add('storage.end');
      },
    );

    final Future<StartupResult> running = bootstrap.prepareFirstFrame();
    await Future<void>.delayed(Duration.zero);
    expect(events, <String>['preferences.start', 'storage.start']);

    preferences.complete();
    storage.complete();
    final StartupResult result = await running;
    expect(result.preferences, isNull);
    expect(result.storageReady, isTrue);
    expect(events, containsAll(<String>['preferences.end', 'storage.end']));
  });

  test('a failing or hanging local step falls back without blocking the first frame', () async {
    final AppBootstrap bootstrap = AppBootstrap(
      guard: StartupGuard(),
      loadPreferences: () => Completer<SharedPreferences?>().future,
      openMinimumStorage: () async => throw StateError('storage unavailable'),
      preferencesTimeout: const Duration(milliseconds: 10),
      storageTimeout: const Duration(milliseconds: 10),
    );
    final StartupResult result = await bootstrap.prepareFirstFrame();
    expect(result.preferences, isNull);
    expect(result.storageReady, isFalse);
  });

  test('deferred steps never start before runApp and run staggered in background', () async {
    final List<String> events = <String>[];
    final StartupGuard guard = StartupGuard();
    final AppBootstrap bootstrap = AppBootstrap(
      guard: guard,
      loadPreferences: () async => null,
      openMinimumStorage: () async {},
    );
    await bootstrap.prepareFirstFrame();
    expect(events, isEmpty);

    events.add('runApp');
    final Completer<void> slow = Completer<void>();
    final Future<void> running = runDeferredSteps(guard, <DeferredStep>[
      DeferredStep(
        name: 'first',
        delay: const Duration(milliseconds: 5),
        run: () async => events.add('first'),
      ),
      DeferredStep(
        name: 'slowSecond',
        delay: const Duration(milliseconds: 5),
        run: () => slow.future,
      ),
      DeferredStep(
        name: 'third',
        delay: const Duration(milliseconds: 5),
        run: () async => events.add('third'),
      ),
    ]);
    // The launcher returns without awaiting the slow work.
    await running.timeout(const Duration(milliseconds: 300));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(events, <String>['runApp', 'first', 'third']);
    slow.complete();
    await Future<void>.delayed(const Duration(milliseconds: 10));
  });

  test('a failing deferred step stays isolated from the others', () async {
    final List<String> events = <String>[];
    await runDeferredSteps(StartupGuard(), <DeferredStep>[
      DeferredStep(
        name: 'broken',
        run: () async => throw StateError('plugin missing'),
      ),
      DeferredStep(
        name: 'healthy',
        delay: const Duration(milliseconds: 5),
        run: () async => events.add('healthy'),
      ),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(events, <String>['healthy']);
  });

  test('backend starts once and finishes before the pending wipe', () async {
    final List<String> events = <String>[];
    final Completer<void> backendGate = Completer<void>();
    final BackendBootstrap backend = BackendBootstrap(() async {
      events.add('backend.start');
      await backendGate.future;
      events.add('backend.end');
    });
    SharedPreferences.setMockInitialValues(<String, Object>{
      StorageKeys.firestorePendingWipe: true,
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Future<void> preparing = prepareBeforeAuth(
      backend: backend,
      preferences: prefs,
      wipe: () async => events.add('wipe'),
    );
    await Future<void>.delayed(Duration.zero);
    expect(events, <String>['backend.start']);
    backendGate.complete();
    await preparing;
    expect(events, <String>['backend.start', 'backend.end', 'wipe']);
    await backend.ensureStarted();
    expect(events.length, 3);
  });
}
