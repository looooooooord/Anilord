import 'dart:async';

import 'package:anilord/core/startup/startup_guard.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the first frame needs, after the guarded local phase ran.
class StartupResult {
  const StartupResult({
    required this.preferences,
    required this.storageReady,
  });

  final SharedPreferences? preferences;
  final bool storageReady;
}

/// One deferred startup step. [delay] staggers it so it never competes with
/// the first screen's data loading or the entry animation.
class DeferredStep {
  const DeferredStep({
    required this.name,
    required this.run,
    this.timeout = const Duration(seconds: 4),
    this.delay = Duration.zero,
  });

  final String name;
  final Future<void> Function() run;
  final Duration timeout;
  final Duration delay;
}

/// The before-first-frame phase.
///
/// Only local state needed to paint the first frame runs here: the saved
/// preferences and the minimum storage the first screen reads, each bounded
/// and with a safe fallback. Nothing deferrable is awaited or even started.
class AppBootstrap {
  AppBootstrap({
    required this.guard,
    required this.loadPreferences,
    required this.openMinimumStorage,
    this.preferencesTimeout = const Duration(milliseconds: 700),
    this.storageTimeout = const Duration(milliseconds: 900),
  });

  final StartupGuard guard;
  final Future<SharedPreferences?> Function() loadPreferences;
  final Future<void> Function() openMinimumStorage;
  final Duration preferencesTimeout;
  final Duration storageTimeout;

  Future<StartupResult> prepareFirstFrame() async {
    final Future<SharedPreferences?> preferencesFuture = guard.step<
      SharedPreferences?
    >(
      'preferences',
      loadPreferences,
      timeout: preferencesTimeout,
    );
    final Future<bool> storage = guard
        .step<bool>(
          'storage',
          () async {
            await openMinimumStorage();
            return true;
          },
          fallback: false,
          timeout: storageTimeout,
        )
        .then((bool? value) => value ?? false);
    final SharedPreferences? preferences = await preferencesFuture;
    final bool storageReady = await storage;
    return StartupResult(
      preferences: preferences,
      storageReady: storageReady,
    );
  }
}

/// Starts deferred steps one after another with their small delays, without
/// awaiting their work: they run in the background after the first frame.
/// Every step is guarded and bounded, so a failing plugin never hurts the app.
Future<void> runDeferredSteps(
  StartupGuard guard,
  List<DeferredStep> steps,
) async {
  for (final DeferredStep step in steps) {
    if (step.delay > Duration.zero) {
      await Future<void>.delayed(step.delay);
    }
    unawaited(
      guard.step<void>(step.name, step.run, timeout: step.timeout),
    );
  }
}
