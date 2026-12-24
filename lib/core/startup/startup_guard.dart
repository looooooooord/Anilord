import 'dart:async';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';

/// One timed startup phase. Durations are only written to the hidden
/// diagnostics log, never shown to the user.
class StartupPhase {
  const StartupPhase(
    this.name,
    this.milliseconds, {
    required this.failed,
    this.startMilliseconds = 0,
    this.endMilliseconds = 0,
  });

  final String name;
  final int milliseconds;
  final bool failed;
  final int startMilliseconds;
  final int endMilliseconds;
}

final Stopwatch _processWatch = Stopwatch()..start();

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
    final int startMs = _watch.elapsedMilliseconds;
    final Stopwatch phase = Stopwatch()..start();
    try {
      Future<T> future = run();
      if (timeout != null) {
        future = future.timeout(timeout);
      }
      final T value = await future;
      phase.stop();
      _record(
        name,
        phase.elapsedMilliseconds,
        failed: false,
        startMs: startMs,
      );
      return value;
    } on Object catch (error, stack) {
      phase.stop();
      _record(
        name,
        phase.elapsedMilliseconds,
        failed: true,
        startMs: startMs,
      );
      _log.error('startup/$name', error, stack);
      return fallback;
    }
  }

  void stepSync(String name, void Function() run) {
    final int startMs = _watch.elapsedMilliseconds;
    final Stopwatch phase = Stopwatch()..start();
    try {
      run();
      phase.stop();
      _record(
        name,
        phase.elapsedMilliseconds,
        failed: false,
        startMs: startMs,
      );
    } on Object catch (error, stack) {
      phase.stop();
      _record(
        name,
        phase.elapsedMilliseconds,
        failed: true,
        startMs: startMs,
      );
      _log.error('startup/$name', error, stack);
    }
  }

  void _record(
    String name,
    int ms, {
    required bool failed,
    required int startMs,
  }) {
    final int endMs = _watch.elapsedMilliseconds;
    _phases.add(
      StartupPhase(
        name,
        ms,
        failed: failed,
        startMilliseconds: startMs,
        endMilliseconds: endMs,
      ),
    );
    _log.event(
      'startup',
      '$name=${ms}ms${failed ? ' failed' : ''} '
          'start=${startMs}ms end=${endMs}ms total=$endMs ms',
    );
  }

  /// Logs the moment the first useful frame is on screen.
  void firstFrame() {
    _log.event(
      'startup',
      'firstFrame=${_clock().difference(_startedAt).inMilliseconds}ms',
    );
  }

  /// Logs the moment the first real content (a populated Latest list) is
  /// available, once per process.
  static bool _firstContentLogged = false;

  static void markFirstContent() {
    if (_firstContentLogged) return;
    _firstContentLogged = true;
    DiagnosticsLog.instance.event(
      'startup',
      'firstContent=${_processWatch.elapsedMilliseconds}ms',
    );
  }

  /// Resets the once-only markers; tests only.
  static void resetFirstContentForTest() {
    _firstContentLogged = false;
  }
}
