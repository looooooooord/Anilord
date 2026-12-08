import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/features/player/domain/player_lifecycle.dart';

/// Records every native call in order, so the teardown order is proven.
class _FakeEngine implements PlayerAudioEngine {
  _FakeEngine(this.calls, this.id);

  final List<String> calls;
  final int id;
  bool disposed = false;

  @override
  Future<void> pause() async {
    calls.add('pause$id');
  }

  @override
  Future<void> stop() async {
    calls.add('stop$id');
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    calls.add('dispose$id');
  }
}

class _Harness {
  _Harness() {
    controller = PlayerLifecycleController(
      create: () {
        final _FakeEngine engine = _FakeEngine(calls, ++engines);
        created.add(engine);
        return engine;
      },
      saveProgress: () async => calls.add('save'),
      releasePlatform: () async => calls.add('platform'),
      log: messages.add,
    );
  }

  final List<String> calls = <String>[];
  final List<String> messages = <String>[];
  final List<_FakeEngine> created = <_FakeEngine>[];
  int engines = 0;
  late final PlayerLifecycleController controller;
}

void main() {
  group('player lifecycle', () {
    test('every exit path pauses, saves, stops, disposes and leaves no player',
        () async {
      for (final PlayerExitReason reason in PlayerExitReason.values) {
        final _Harness harness = _Harness();
        await harness.controller.acquire(reason: 'open');
        expect(harness.controller.livePlayers, 1);

        harness.calls.clear();
        await harness.controller.release(reason);

        expect(
          harness.calls,
          <String>['pause1', 'save', 'stop1', 'dispose1', 'platform'],
          reason: 'teardown order for ${reason.name}',
        );
        expect(harness.controller.livePlayers, 0, reason: reason.name);
        expect(harness.created.single.disposed, isTrue);
      }
    });

    test('release is idempotent and never disposes twice', () async {
      final _Harness harness = _Harness();
      await harness.controller.acquire(reason: 'open');

      await Future.wait(<Future<void>>[
        harness.controller.release(PlayerExitReason.popped),
        harness.controller.release(PlayerExitReason.signedOut),
      ]);
      await harness.controller.release(PlayerExitReason.accountDeleted);

      expect(
        harness.calls.where((String call) => call == 'dispose1').length,
        1,
      );
      expect(harness.calls.where((String call) => call == 'save').length, 1);
      expect(harness.controller.livePlayers, 0);
    });

    test('a second acquire disposes the first player before creating', () async {
      final _Harness harness = _Harness();
      await harness.controller.acquire(reason: 'open');
      await harness.controller.acquire(reason: 'retry');

      expect(harness.controller.livePlayers, 1);
      expect(harness.created.first.disposed, isTrue);
      expect(harness.created.length, 2);
      expect(
        harness.calls,
        <String>['pause1', 'save', 'stop1', 'dispose1', 'platform'],
      );

      await harness.controller.release(PlayerExitReason.popped);
      expect(harness.created.last.disposed, isTrue);
      expect(harness.controller.livePlayers, 0);
    });

    test('background pauses outside PiP and keeps playing inside it', () async {
      final _Harness harness = _Harness();
      await harness.controller.acquire(reason: 'open');

      await harness.controller.appBackgrounded(inPip: true);
      expect(harness.calls, isEmpty, reason: 'PiP keeps the sound');

      await harness.controller.appBackgrounded(inPip: false);
      expect(harness.calls, <String>['pause1']);
      expect(
        harness.messages,
        contains('background reason=pause'),
      );
    });

    test('no playback call is issued after release', () async {
      final _Harness harness = _Harness();
      await harness.controller.acquire(reason: 'open');
      await harness.controller.release(PlayerExitReason.popped);
      harness.calls.clear();

      await harness.controller.appBackgrounded(inPip: false);
      await harness.controller.pauseFor('audioFocusLost');
      await harness.controller.appForegrounded();

      expect(harness.calls, isEmpty);
      expect(harness.controller.livePlayers, 0);
    });

    test('audio focus loss and headset removal pause the player', () async {
      final _Harness harness = _Harness();
      await harness.controller.acquire(reason: 'open');

      await harness.controller.pauseFor('audioFocusLost');
      await harness.controller.pauseFor('headphonesUnplugged');

      expect(harness.calls, <String>['pause1', 'pause1']);
      expect(harness.controller.livePlayers, 1);
    });

    test('closing PiP from its own button releases the player', () async {
      final _Harness harness = _Harness();
      await harness.controller.acquire(reason: 'open');

      await harness.controller.pipStatus(enabled: true, appInForeground: false);
      await harness.controller.pipStatus(
        enabled: false,
        appInForeground: false,
      );

      expect(
        harness.calls,
        <String>['pause1', 'save', 'stop1', 'dispose1', 'platform'],
      );
      expect(harness.controller.livePlayers, 0);
    });

    test('leaving PiP back to the app keeps the same player', () async {
      final _Harness harness = _Harness();
      await harness.controller.acquire(reason: 'open');

      await harness.controller.pipStatus(enabled: true, appInForeground: false);
      await harness.controller.pipStatus(enabled: false, appInForeground: true);

      expect(harness.calls, isEmpty);
      expect(harness.controller.livePlayers, 1);
      expect(harness.created.length, 1);
    });

    test('a PiP status seen before PiP was entered does not release', () async {
      final _Harness harness = _Harness();
      await harness.controller.acquire(reason: 'open');

      await harness.controller.pipStatus(
        enabled: false,
        appInForeground: false,
      );

      expect(harness.controller.livePlayers, 1);
    });

    test('a failing save still stops and disposes the player', () async {
      final List<String> calls = <String>[];
      final PlayerLifecycleController controller = PlayerLifecycleController(
        create: () => _FakeEngine(calls, 1),
        saveProgress: () async => throw StateError('box closed'),
        releasePlatform: () async => calls.add('platform'),
        log: (_) {},
      );
      await controller.acquire(reason: 'open');

      await controller.release(PlayerExitReason.popped);

      expect(calls, <String>['pause1', 'stop1', 'dispose1', 'platform']);
      expect(controller.livePlayers, 0);
    });

    test('a save that never answers cannot keep the audio alive', () async {
      final List<String> calls = <String>[];
      final PlayerLifecycleController controller = PlayerLifecycleController(
        create: () => _FakeEngine(calls, 1),
        saveProgress: () => Completer<void>().future,
        releasePlatform: () async => calls.add('platform'),
        log: (_) {},
      );
      await controller.acquire(reason: 'open');

      // The release must finish on its own, well before this bound.
      await controller
          .release(PlayerExitReason.popped)
          .timeout(const Duration(seconds: 5));

      expect(calls, <String>['pause1', 'stop1', 'dispose1', 'platform']);
      expect(controller.livePlayers, 0);
    });

    test('forceSilence stops a player whose release is still queued', () async {
      final List<String> calls = <String>[];
      final PlayerLifecycleController controller = PlayerLifecycleController(
        create: () => _FakeEngine(calls, 1),
        saveProgress: () => Completer<void>().future,
        releasePlatform: () async => calls.add('platform'),
        log: (_) {},
      );
      await controller.acquire(reason: 'open');

      // A queued release is stuck in its save; the hard stop must still run.
      final Future<void> queued = controller.release(PlayerExitReason.popped);
      await controller.forceSilence();

      expect(calls, <String>['stop1', 'dispose1']);
      expect(controller.livePlayers, 0);

      // The queued release finds nothing to tear down and never disposes twice.
      await queued.timeout(const Duration(seconds: 5));
      expect(calls.where((String call) => call == 'dispose1').length, 1);
    });
  });
}
