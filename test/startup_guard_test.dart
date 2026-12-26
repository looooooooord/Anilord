import 'dart:async';

import 'package:anilord/core/startup/startup_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a failing startup step is caught and falls back', () async {
    final StartupGuard guard = StartupGuard();
    final int? value = await guard.step<int>(
      'broken',
      () async => throw StateError('plugin missing'),
      fallback: 42,
    );
    expect(value, 42);
    expect(guard.phases.single.failed, isTrue);

    final int? next = await guard.step<int>('healthy', () async => 7);
    expect(next, 7);
    expect(guard.phases.length, 2);
    expect(guard.phases.last.failed, isFalse);
  });

  test('a slow startup step is bounded by its timeout', () async {
    final StartupGuard guard = StartupGuard();
    final String? value = await guard.step<String>(
      'slow',
      () => Completer<String>().future,
      fallback: 'cached',
      timeout: const Duration(milliseconds: 10),
    );
    expect(value, 'cached');
    expect(guard.phases.single.failed, isTrue);
  });

  test('a failing synchronous step never escapes', () {
    final StartupGuard guard = StartupGuard();
    guard.stepSync('sync', () => throw ArgumentError('bad'));
    expect(guard.phases.single.failed, isTrue);
    guard.stepSync('after', () {});
    expect(guard.phases.last.failed, isFalse);
  });
}
