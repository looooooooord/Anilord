import 'dart:async';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/startup/startup_guard.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the first frame needs, after the guarded parallel phase ran.
class StartupResult {
  const StartupResult({
    required this.preferences,
    required this.diagnosticsReady,
    required this.storageReady,
  });

  final SharedPreferences? preferences;
  final bool diagnosticsReady;
  final bool storageReady;
}

/// One deferred startup step. [delay] staggers it so it never competes with
/// the first screen's data loading.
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
/// Only what the first screen cannot render without runs here, all at once:
/// the diagnostics file open (without its trim), the preferences, and the
/// minimum Hive storage for the cached first screen, each with a bounded
/// timeout and a safe fallback. The native night-mode sync needs the
/// preferences, so it follows them while storage and diagnostics are still
/// finishing. Nothing deferrable is awaited or even started here.
class AppBootstrap {
  AppBootstrap({
    required this.guard,
    required this.openDiagnostics,
    required this.loadPreferences,
    required this.applyNightMode,
    required this.openMinimumStorage,
    required this.configureSystemChrome,
    this.diagnosticsTimeout = const Duration(milliseconds: 800),
    this.preferencesTimeout = const Duration(seconds: 2),
    this.nightModeTimeout = const Duration(milliseconds: 1500),
    this.storageTimeout = const Duration(seconds: 3),
  });

  final StartupGuard guard;
  final Future<void> Function() openDiagnostics;
  final Future<SharedPreferences?> Function() loadPreferences;
  final Future<void> Function(SharedPreferences? preferences) applyNightMode;
  final Future<void> Function() openMinimumStorage;
  final void Function() configureSystemChrome;
  final Duration diagnosticsTimeout;
  final Duration preferencesTimeout;
  final Duration nightModeTimeout;
  final Duration storageTimeout;

  Future<StartupResult> prepareFirstFrame() async {
    // Start every independent required step in the same turn.
    final Future<bool> diagnostics = guard
        .step<bool>(
          'diagnostics',
          () async {
            await openDiagnostics();
            return true;
          },
          fallback: false,
          timeout: diagnosticsTimeout,
        )
        .then((bool? value) => value ?? false);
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

    // The native night-mode call needs the stored mode: it follows the
    // preferences while the storage open is still in flight.
    final SharedPreferences? preferences = await preferencesFuture;
    await guard.step<void>(
      'nativeNightMode',
      () => applyNightMode(preferences),
      timeout: nightModeTimeout,
    );
    guard.stepSync('systemChrome', configureSystemChrome);

    final bool diagnosticsReady = await diagnostics;
    final bool storageReady = await storage;
    return StartupResult(
      preferences: preferences,
      diagnosticsReady: diagnosticsReady,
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

/// Records the first content moment into the diagnostics timeline once.
void markFirstContent() => StartupGuard.markFirstContent();

/// A no-op logger used by tests or when diagnostics is unavailable.
void logStartupTimeline(
  String name, {
  int? startMs,
  int? endMs,
}) {
  DiagnosticsLog.instance.event(
    'startup',
    '$name start=${startMs ?? 0}ms end=${endMs ?? 0}ms',
  );
}
