import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

/// The Firebase code behind a failure (`permission-denied`, `unavailable`,
/// `failed-precondition`), or null for anything else.
String? firebaseErrorCode(Object error) =>
    error is FirebaseException ? error.code : null;

/// The hidden diagnostics log the app keeps for itself.
///
/// It is a small ring buffer of the last [maxEntries] entries, it is always
/// written — release builds included — and it only ever holds internal ids,
/// states, durations and the device it runs on: never a title, a source name,
/// an address, an e-mail, a user id or a token.
class DiagnosticsLog {
  DiagnosticsLog._();

  static final DiagnosticsLog instance = DiagnosticsLog._();

  /// The newest entries kept; older ones rotate out.
  static const int maxEntries = 500;

  final List<String> _entries = <String>[];
  File? _file;
  Timer? _flush;
  bool _started = false;

  bool get isReady => _file != null;

  /// Opens the file, reads the last entries and records the build and device.
  /// Any failure leaves the app untouched.
  Future<void> initialize({Directory? directory}) async {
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
      await _load();
      await _header();
      event('app', 'start');
    } on Object {
      _file = null;
    }
  }

  /// One line of what the app is doing.
  void event(String scope, String message) {
    _append('[${_clock()}] [$scope] ${_clean(message)}');
  }

  /// A failure with the type, the Firebase code and the stack, never the raw
  /// payload. The code is the part that names the cause: `permission-denied`
  /// from the rules looks exactly like an empty account without it.
  void error(String scope, Object error, [StackTrace? stack]) {
    final StringBuffer line = StringBuffer(
      '[${_clock()}] [$scope] error ${error.runtimeType}',
    );
    final String? code = firebaseErrorCode(error);
    if (code != null) line.write(' ($code)');
    if (stack != null) line.write('\n${_clean(stack.toString())}');
    _append(line.toString());
  }

  /// Starts a timing span; [stop] logs how long the step took.
  DiagnosticsSpan startSpan(String scope, String step) =>
      DiagnosticsSpan._(this, scope, step);

  Future<String?> filePath() async => _file?.path;

  /// Everything held, newest last; what the panel copies or shares.
  String read() => _entries.join('\n');

  Future<bool> hasEntries() async {
    await flush();
    return _entries.isNotEmpty;
  }

  Future<void> clear() async {
    _entries.clear();
    try {
      final File? file = _file;
      if (file != null && await file.exists()) await file.writeAsString('');
    } on Object {
      // Nothing to clear.
    }
  }

  /// Writes what is buffered; the file never holds more than [maxEntries].
  Future<void> flush() async {
    final File? file = _file;
    if (file == null || _entries.isEmpty) return;
    try {
      await file.writeAsString('${_entries.join('\n')}\n');
    } on Object {
      // A full or locked file must never break the app.
    }
  }

  /// The last entries of the previous session.
  Future<void> _load() async {
    final File? file = _file;
    if (file == null) return;
    try {
      if (!await file.exists()) return;
      final List<String> lines = await file.readAsLines();
      _entries
        ..clear()
        ..addAll(
          lines.length > maxEntries
              ? lines.sublist(lines.length - maxEntries)
              : lines,
        );
    } on Object {
      _entries.clear();
    }
  }

  /// The build and the device, so an entry needs no repetition of them.
  Future<void> _header() async {
    String version = '-';
    String android = '-';
    String device = '-';
    try {
      final PackageInfo package = await PackageInfo.fromPlatform();
      final String build = package.buildNumber;
      version = build.isEmpty
          ? package.version
          : '${package.version} ($build)';
    } on Object {
      // A build without package info still logs the rest.
    }
    try {
      if (Platform.isAndroid) {
        final AndroidDeviceInfo info = await DeviceInfoPlugin().androidInfo;
        android = info.version.release;
        device = '${info.manufacturer} ${info.model}'.trim();
      }
    } on Object {
      // The log works without the model.
    }
    event(
      'app',
      'version=$version android=$android device=${device.isEmpty ? '-' : device}',
    );
  }

  void _append(String entry) {
    _entries.add(entry);
    while (_entries.length > maxEntries) {
      _entries.removeAt(0);
    }
    _flush ??= Timer(const Duration(seconds: 2), () {
      _flush = null;
      unawaited(flush());
    });
  }

  /// Drops anything that must never be written: addresses, e-mails and long
  /// tokens that look like keys.
  static String _clean(String value) => value
      .replaceAll(_url, '<url>')
      .replaceAll(_email, '<email>')
      .replaceAll(_token, '<token>');

  static final RegExp _url = RegExp(r'https?://[^\s]+');
  static final RegExp _email = RegExp(r'[\w.+-]+@[\w-]+(\.[\w-]+)+');
  static final RegExp _token = RegExp(r'[A-Za-z0-9_\-]{40,}');

  static String _clock() {
    final DateTime now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)} '
        '${two(now.hour)}:${two(now.minute)}:${two(now.second)}'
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
