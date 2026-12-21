import 'dart:async';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';

/// One timed startup phase. Durations are only written to the hidden
/// diagnostics log, never shown to the user.
class StartupPhase {
  const StartupPhase(this.name, this.milliseconds, {required this.failed});

  final String name;
  final int milliseconds;
  final bool failed;
}

/// Runs startup steps in a bounded, guarded sequence.
///
/// A failing step is logged and falls back to [fallback] (or null); it never
/// stops the next step and never prevents the first frame. This is the guard
/// that keeps a bad cache, a missing plugin or an unavailable Firebase project
/// from exiting the app on the very first launch.
class StartupGuard {
  StartupGuard({DiagnosticsLog? log, DateTime Function()? clock})
    : _log = log ?? DiagnosticsLog.instance,
      _clock = clock ?? DateTime.now;

  final DiagnosticsLog _log;
  final DateTime Function() _clock;
  final Stopwatch _watch = Stopwatch()..start();
  final List<StartupPhase> _phases = <StartupPhase>[];
  final DateTime _startedAt = DateTime.now();

  List<StartupPhase> get phases => List<StartupPhase>.unmodifiable(_phases);
  int get elapsedMilliseconds => _watch.elapsedMilliseconds;

  Future<T?> step<T>(
    String name,
    Future<T> Function() run, {
    T? fallback,
    Duration? timeout,
  }) async {
    final Stopwatch phase = Stopwatch()..start();
    try {
      Future<T> future = run();
      if (timeout != null) {
        future = future.timeout(timeout);
      }
      final T value = await future;
      phase.stop();
      _record(name, phase.elapsedMilliseconds, failed: false);
      return value;
    } on Object catch (error, stack) {
      phase.stop();
      _record(name, phase.elapsedMilliseconds, failed: true);
      _log.error('startup/$name', error, stack);
      return fallback;
    }
  }

  void stepSync(String name, void Function() run) {
    final Stopwatch phase = Stopwatch()..start();
    try {
      run();
      phase.stop();
      _record(name, phase.elapsedMilliseconds, failed: false);
    } on Object catch (error, stack) {
      phase.stop();
      _record(name, phase.elapsedMilliseconds, failed: true);
      _log.error('startup/$name', error, stack);
    }
  }

  void _record(String name, int ms, {required bool failed}) {
    _phases.add(StartupPhase(name, ms, failed: failed));
    _log.event(
      'startup',
      '$name=${ms}ms${failed ? ' failed' : ''} total=${_watch.elapsedMilliseconds}ms',
    );
  }

  /// Logs the moment the first useful frame is on screen.
  void firstFrame() {
    _log.event(
      'startup',
      'firstFrame=${_clock().difference(_startedAt).inMilliseconds}ms',
    );
  }
}
