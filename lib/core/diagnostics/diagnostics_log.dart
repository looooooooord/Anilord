import 'dart:async';
import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:path_provider/path_provider.dart';

/// The hidden diagnostics log the app keeps for itself.
///
/// It is a ring buffer in a file of at most [maxBytes], it is always written —
/// release builds included — and it only ever holds internal ids, states and
/// durations: never a title, a source name, a domain or a URL.
class DiagnosticsLog {
  DiagnosticsLog._();

  static final DiagnosticsLog instance = DiagnosticsLog._();

  static const int maxBytes = 2 * 1024 * 1024;
  static const Duration frameWindow = Duration(seconds: 60);

  final List<String> _pending = <String>[];
  File? _file;
  Timer? _flush;
  bool _started = false;

  int _frames = 0;
  int _slowFrames = 0;
  int _worstBuildMicros = 0;
  int _worstRasterMicros = 0;
  Timer? _frameStop;

  bool get isReady => _file != null;

  /// Opens the file, trims an old oversized log and starts watching the first
  /// minute of frames. Any failure leaves the app untouched.
  Future<void> initialize({
    Directory? directory,
    bool watchFrames = true,
    bool trim = true,
  }) async {
    if (_started) return;
    _started = true;
    try {
      final Directory base =
          directory ??
          Directory(
            '${(await getApplicationSupportDirectory()).path}/diagnostics',
          );
      if (!await base.exists()) await base.create(recursive: true);
      _file = File('${base.path}/anilord.log');
      // Startup can defer the trim of a large old log until after the first
      // frame; [trimNow] runs it then.
      if (trim) await _trim();
      // The background isolate has no frame loop; it only appends events.
      if (watchFrames) _attachFrames();
      event('app', 'start');
    } on Object {
      _file = null;
    }
  }

  /// Trims an oversized log now, used when startup deferred the trim.
  Future<void> trimNow() => _trim();

  /// One line of what the app is doing.
  void event(String scope, String message) {
    _write('[${_clock()}] [$scope] $message');
  }

  /// A failure with the type and the stack, never the raw payload.
  void error(String scope, Object error, [StackTrace? stack]) {
    final StringBuffer line = StringBuffer(
      '[${_clock()}] [$scope] error ${error.runtimeType}',
    );
    if (stack != null) line.write('\n$stack');
    _write(line.toString());
  }

  /// Starts a timing span; [stop] logs how long the step took.
  DiagnosticsSpan startSpan(String scope, String step) =>
      DiagnosticsSpan._(this, scope, step);

  Future<String?> filePath() async => _file?.path;

  Future<bool> hasEntries() async {
    await flush();
    final File? file = _file;
    if (file == null) return false;
    try {
      return await file.exists() && await file.length() > 0;
    } on Object {
      return false;
    }
  }

  Future<void> clear() async {
    _pending.clear();
    try {
      final File? file = _file;
      if (file != null && await file.exists()) await file.writeAsString('');
    } on Object {
      // Nothing to clear.
    }
  }

  void _write(String line) {
    // Before the log file is open there is nothing to write to; dropping the
    // line also avoids scheduling a flush timer in tests.
    if (_file == null) return;
    _pending.add(line);
    _flush ??= Timer(const Duration(seconds: 2), () {
      _flush = null;
      unawaited(flush());
    });
  }

  /// Writes what is buffered; the file never grows past [maxBytes].
  Future<void> flush() async {
    _flush?.cancel();
    _flush = null;
    final File? file = _file;
    if (file == null || _pending.isEmpty) return;
    final List<String> lines = List<String>.of(_pending);
    _pending.clear();
    try {
      await file.writeAsString(
        '${lines.join('\n')}\n',
        mode: FileMode.append,
        flush: false,
      );
      if (await file.length() > maxBytes) await _trim();
    } on Object {
      // A full or locked file must never break the app.
    }
  }

  /// Keeps the second half of an oversized log.
  Future<void> _trim() async {
    final File? file = _file;
    if (file == null) return;
    try {
      if (!await file.exists()) return;
      if (await file.length() <= maxBytes) return;
      final List<String> lines = await file.readAsLines();
      final List<String> kept = lines.sublist(lines.length ~/ 2);
      await file.writeAsString('${kept.join('\n')}\n');
    } on Object {
      // A damaged log is simply replaced on the next write.
    }
  }

  /// Stops watching frames early, used when the app is closing.
  void stopFrameWatch() {
    _frameStop?.cancel();
    _frameStop = null;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
  }

  void _attachFrames() {
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    _frameStop = Timer(frameWindow, () {
      SchedulerBinding.instance.removeTimingsCallback(_onTimings);
      if (_frames == 0) return;
      event(
        'frames',
        'window=${frameWindow.inSeconds}s frames=$_frames '
            'over16ms=$_slowFrames '
            'worstBuild=${(_worstBuildMicros / 1000).round()}ms '
            'worstRaster=${(_worstRasterMicros / 1000).round()}ms',
      );
    });
  }

  void _onTimings(List<FrameTiming> timings) {
    for (final FrameTiming timing in timings) {
      _frames++;
      final int build = timing.buildDuration.inMicroseconds;
      final int raster = timing.rasterDuration.inMicroseconds;
      if (build > _worstBuildMicros) _worstBuildMicros = build;
      if (raster > _worstRasterMicros) _worstRasterMicros = raster;
      const int budget = 16000;
      if (build <= budget && raster <= budget) continue;
      _slowFrames++;
      event(
        'frame',
        'build=${(build / 1000).round()}ms '
            'raster=${(raster / 1000).round()}ms',
      );
    }
  }

  static String _clock() {
    final DateTime now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(now.hour)}:${two(now.minute)}:${two(now.second)}'
        '.${now.millisecond.toString().padLeft(3, '0')}';
  }
}

/// One measured step: parsing, enrichment, a Hive read, a provider update.
class DiagnosticsSpan {
  DiagnosticsSpan._(this._log, this._scope, this._step)
    : _clock = Stopwatch()..start();

  final DiagnosticsLog _log;
  final String _scope;
  final String _step;
  final Stopwatch _clock;
  bool _done = false;

  /// Records the duration once.
  void stop() {
    if (_done) return;
    _done = true;
    _clock.stop();
    _log.event(_scope, '$_step ${_clock.elapsedMilliseconds}ms');
  }
}
