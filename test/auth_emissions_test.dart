import 'dart:async';

import 'package:anilord/features/auth/domain/auth_emissions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AUTH-05 generation gate with controlled delays', () {
    test('a slower older handler cannot emit after a newer one', () async {
      final AuthEmissionGate gate = AuthEmissionGate();
      final List<String> emitted = <String>[];
      final Completer<void> olderDelay = Completer<void>();

      Future<void> handle(String uid, Future<void> delay) async {
        final int generation = gate.begin();
        await delay;
        if (gate.isCurrent(generation)) emitted.add(uid);
      }

      final Future<void> older = handle('old-user', olderDelay.future);
      final Future<void> newer = handle('new-user', Future<void>.value());

      await newer;
      olderDelay.complete();
      await older;

      expect(emitted, <String>['new-user']);
    });

    test('two rapid events emit only the latest user', () async {
      final AuthEmissionGate gate = AuthEmissionGate();
      final List<String> emitted = <String>[];
      final Completer<void> firstDelay = Completer<void>();
      final Completer<void> secondDelay = Completer<void>();

      Future<void> handle(String uid, Completer<void> delay) async {
        final int generation = gate.begin();
        await delay.future;
        if (gate.isCurrent(generation)) emitted.add(uid);
      }

      final Future<void> first = handle('user-a', firstDelay);
      final Future<void> second = handle('user-b', secondDelay);
      secondDelay.complete();
      await second;
      firstDelay.complete();
      await first;

      expect(emitted, <String>['user-b']);
    });

    test('invalidate drops every in-flight handler', () async {
      final AuthEmissionGate gate = AuthEmissionGate();
      final List<String> emitted = <String>[];
      final Completer<void> delay = Completer<void>();
      final int generation = gate.begin();
      final Future<void> pending = delay.future.then((_) {
        if (gate.isCurrent(generation)) emitted.add('late');
      });
      gate.invalidate();
      delay.complete();
      await pending;
      expect(emitted, isEmpty);
    });
  });
}
