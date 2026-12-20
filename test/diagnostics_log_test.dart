import 'dart:io';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory directory;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('anilord-diagnostics');
    await DiagnosticsLog.instance.initialize(directory: directory);
  });

  tearDownAll(() async {
    DiagnosticsLog.instance.stopFrameWatch();
    await DiagnosticsLog.instance.clear();
    await directory.delete(recursive: true);
  });

  test('events, spans and errors land in the file', () async {
    final DiagnosticsLog log = DiagnosticsLog.instance;
    log.event('download', 'queued ep_1 h=720');
    log.startSpan('latest', 'load').stop();
    log.error('download', StateError('gone'), StackTrace.current);

    final String? path = await log.filePath();
    expect(path, isNotNull);
    await log.flush();

    final String text = await File(path!).readAsString();
    expect(text, contains('queued ep_1 h=720'));
    expect(text, contains('latest'));
    expect(text, contains('StateError'));
    expect(await log.hasEntries(), isTrue);
  });

  test('clearing empties it again', () async {
    final DiagnosticsLog log = DiagnosticsLog.instance;
    log.event('app', 'start');
    await log.flush();
    expect(await log.hasEntries(), isTrue);

    await log.clear();
    expect(await log.hasEntries(), isFalse);
  });
}
