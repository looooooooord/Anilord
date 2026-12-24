import 'dart:async';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/startup/app_bootstrap.dart';
import 'package:anilord/core/startup/startup_guard.dart';
import 'package:anilord/core/startup/startup_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('required startup steps start in parallel and key steps are ordered', () async {
    final List<String> events = <String>[];
    final Completer<void> diagnostics = Completer<void>();
    final Completer<void> preferences = Completer<void>();
    final Completer<void> storage = Completer<void>();
    final StartupGuard guard = StartupGuard();
    final AppBootstrap bootstrap = AppBootstrap(
      guard: guard,
      openDiagnostics: () async {
        events.add('diagnostics.start');
        await diagnostics.future;
        events.add('diagnostics.end');
      },
      loadPreferences: () async {
        events.add('preferences.start');
        await preferences.future;
        events.add('preferences.end');
        return null;
      },
      applyNightMode: (SharedPreferences? prefs) async {
        events.add('night');
      },
      openMinimumStorage: () async {
        events.add('storage.start');
        await storage.future;
        events.add('storage.end');
      },
      configureSystemChrome: () => events.add('chrome'),
    );

    final Future<StartupResult> running = bootstrap.prepareFirstFrame();
    await Future<void>.delayed(Duration.zero);
    // All three independent required steps started in the same turn.
    expect(
      events,
      containsAll(<String>[
        'diagnostics.start',
        'preferences.start',
        'storage.start',
      ]),
    );
    expect(events.where((String e) => e.endsWith('.end')), isEmpty);

    preferences.complete();
    await Future<void>.delayed(Duration.zero);
    expect(events, contains('night'));
    expect(events, contains('chrome'));
    expect(events, isNot(contains('diagnostics.end')));
    expect(events, isNot(contains('storage.end')));

    diagnostics.complete();
    storage.complete();
    final StartupResult result = await running;
    expect(result.preferences, isNull);
    expect(result.diagnosticsReady, isTrue);
    expect(result.storageReady, isTrue);

    final List<String> names = guard.phases.map((p) => p.name).toList();
    expect(
      names,
      containsAll(<String>[
        'diagnostics',
        'preferences',
        'storage',
        'nativeNightMode',
        'systemChrome',
      ]),
    );
    for (final StartupPhase phase in guard.phases) {
      expect(phase.endMilliseconds, greaterThanOrEqualTo(phase.startMilliseconds));
    }
  });

  test('required steps time out and fail with fallbacks, never blocking the frame', () async {
    final List<String> errors = <String>[];
    final StartupGuard guard = StartupGuard();
    final AppBootstrap bootstrap = AppBootstrap(
      guard: guard,
      diagnosticsTimeout: const Duration(milliseconds: 30),
      preferencesTimeout: const Duration(milliseconds: 30),
      nightModeTimeout: const Duration(milliseconds: 30),
      storageTimeout: const Duration(milliseconds: 30),
      openDiagnostics: () => Completer<void>().future,
      loadPreferences: () async {
        errors.add('prefs');
        throw StateError('broken preferences');
      },
      applyNightMode: (SharedPreferences? prefs) async => errors.add('night'),
      openMinimumStorage: () => Completer<void>().future,
      configureSystemChrome: () => errors.add('chrome'),
    );

    final Stopwatch watch = Stopwatch()..start();
    final StartupResult result = await bootstrap.prepareFirstFrame();
    watch.stop();
    expect(watch.elapsedMilliseconds, lessThan(1000));
    expect(result.preferences, isNull);
    expect(result.diagnosticsReady, isFalse);
    expect(result.storageReady, isFalse);
    expect(errors, containsAll(<String>['prefs', 'night', 'chrome']));
    final Map<String, StartupPhase> phases = <String, StartupPhase>{
      for (final StartupPhase phase in guard.phases) phase.name: phase,
    };
    expect(phases['diagnostics']!.failed, isTrue);
    expect(phases['preferences']!.failed, isTrue);
    expect(phases['storage']!.failed, isTrue);
  });

  test('deferred steps never start before runApp and run staggered in background', () async {
    final List<String> events = <String>[];
    final StartupGuard guard = StartupGuard();
    final AppBootstrap bootstrap = AppBootstrap(
      guard: guard,
      openDiagnostics: () async {},
      loadPreferences: () async => null,
      applyNightMode: (SharedPreferences? prefs) async {},
      openMinimumStorage: () async {},
      configureSystemChrome: () {},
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
    await running.timeout(const Duration(milliseconds: 200));
    expect(events, <String>['runApp', 'first', 'third']);
    expect(guard.phases.where((p) => p.name == 'slowSecond'), isEmpty);
    slow.complete();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(
      guard.phases.map((p) => p.name),
      containsAll(<String>['first', 'slowSecond', 'third']),
    );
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
