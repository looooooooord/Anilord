import 'dart:async';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';

/// Why the single live player was created, paused or released. The reason is
/// written to the diagnostics log so a report shows which path ran.
enum PlayerExitReason {
  popped,
  closePressed,
  routeReplaced,
  fatalError,
  deepLinkReplaced,
  signedOut,
  accountDeleted,
  accountRevoked,
  processDetached,
  pipClosed;

  /// The reason recorded when one player has to make room for the next.
  static const PlayerExitReason replaced = PlayerExitReason.routeReplaced;
}

/// The minimum a player must be able to do for its lifetime to be managed.
///
/// media_kit's `Player` is adapted to this in the interface; the tests drive a
/// fake that records the calls, so the ordering is proven without a device.
abstract class PlayerAudioEngine {
  Future<void> pause();

  Future<void> stop();

  Future<void> dispose();
}

/// Owns the one live player: it creates it, pauses it when the app leaves the
/// foreground without picture-in-picture, and tears it down with the same
/// order on every exit path — save the position, stop, dispose, release the
/// wakelock and restore the system interface.
///
/// Every public call is serialised through one chain, so a second exit can
/// never dispose twice and a new episode can never overlap the previous
/// engine. Release is idempotent: a route pop after a sign-out that already
/// stopped playback is a no-op.
class PlayerLifecycleController {
  PlayerLifecycleController({
    required this.create,
    required this.saveProgress,
    required this.releasePlatform,
    this.log = _logToDiagnostics,
  });

  /// Builds the engine. The interface stores the same instance for playback.
  final PlayerAudioEngine Function() create;

  /// Saves the position; awaited before the engine is stopped.
  final Future<void> Function() saveProgress;

  /// Disables the wakelock and restores portrait + system chrome.
  final Future<void> Function() releasePlatform;

  final void Function(String message) log;

  PlayerAudioEngine? _engine;
  Future<void> _chain = Future<void>.value();
  bool _enteredPip = false;

  /// Exactly one while playback is alive, zero after every exit path.
  int get livePlayers => _engine == null ? 0 : 1;

  bool get isReleased => _engine == null;

  /// Creates the engine that will be used from now on, first releasing any
  /// engine still alive so two players never decode at once.
  Future<PlayerAudioEngine> acquire({required String reason}) {
    return _serial<PlayerAudioEngine>(() async {
      if (_engine != null) {
        await _release(PlayerExitReason.replaced);
      }
      final PlayerAudioEngine engine = create();
      _engine = engine;
      _enteredPip = false;
      log('create reason=$reason live=1');
      return engine;
    });
  }

  /// The app went to the background or the screen was turned off.
  ///
  /// Outside picture-in-picture the audio pauses at once; inside it, playback
  /// belongs to the small window and keeps running.
  Future<void> appBackgrounded({required bool inPip}) {
    return _serial<void>(() async {
      final PlayerAudioEngine? engine = _engine;
      if (engine == null) return;
      if (inPip) {
        log('background pip=keep');
        return;
      }
      _enteredPip = false;
      await engine.pause();
      log('background reason=pause');
    });
  }

  /// The app is in front again; playback stays exactly as the viewer left it.
  Future<void> appForegrounded() {
    return _serial<void>(() async {
      if (_engine == null) return;
      _enteredPip = false;
      log('foreground');
    });
  }

  /// A call, an unplugged headset or a lost audio focus pauses playback.
  Future<void> pauseFor(String reason) {
    return _serial<void>(() async {
      final PlayerAudioEngine? engine = _engine;
      if (engine == null) return;
      await engine.pause();
      log('pause reason=$reason');
    });
  }

  /// Picture-in-picture ended from its own close button while the app is not
  /// in front: the window is gone, so the player goes with it.
  Future<void> pipStatus({required bool enabled, required bool appInForeground}) {
    if (enabled) {
      _enteredPip = true;
      return Future<void>.value();
    }
    if (appInForeground) {
      // Leaving PiP back to the app resumes in the same player.
      _enteredPip = false;
      return Future<void>.value();
    }
    if (!_enteredPip) return Future<void>.value();
    _enteredPip = false;
    return release(PlayerExitReason.pipClosed);
  }

  /// Stops and disposes the engine, whatever path is leaving the player.
  Future<void> release(PlayerExitReason reason) {
    return _serial<void>(() => _release(reason));
  }

  /// Last-resort silence, outside the serial queue, for when an earlier
  /// platform call wedged and the queued release cannot run. A released
  /// player is already gone, so this is a no-op in the normal path.
  Future<void> forceSilence() async {
    final PlayerAudioEngine? engine = _engine;
    if (engine == null) return;
    _engine = null;
    _enteredPip = false;
    log('force-silence');
    try {
      await engine.stop();
    } on Object {
      // Continue to dispose.
    }
    try {
      await engine.dispose();
    } on Object {
      // A disposed native handle is silent.
    }
  }

  Future<void> _release(PlayerExitReason reason) async {
    final PlayerAudioEngine? engine = _engine;
    if (engine == null) {
      log('release reason=${reason.name} already live=0');
      return;
    }
    // Cleared first: nothing may start on an engine that is going away.
    _engine = null;
    _enteredPip = false;

    // Silent first, before the position is saved: a slow or wedged write must
    // never leave the episode audible after the screen was left.
    try {
      await engine.pause().timeout(const Duration(milliseconds: 400));
    } on Object {
      // A platform pause that does not answer is followed by stop below.
    }

    try {
      // A storage write that never answers must not keep the audio alive.
      await saveProgress().timeout(const Duration(seconds: 2));
    } on Object {
      // A failed save must never keep the audio alive.
    }
    log('save reason=${reason.name}');

    try {
      await engine.stop();
    } on Object {
      // Continue to dispose even when the platform refuses to stop.
    }
    log('stop reason=${reason.name}');

    try {
      await engine.dispose();
    } on Object {
      // A disposed native handle is already silent.
    }
    log('dispose reason=${reason.name} live=0');

    try {
      await releasePlatform();
    } on Object {
      // Portrait and the wakelock are restored by the router guard as well.
    }
  }

  /// Runs [action] after every call queued before it, keeping the queue alive
  /// even when an action throws.
  Future<T> _serial<T>(Future<T> Function() action) {
    final Completer<T> result = Completer<T>();
    _chain = _chain.then((void _) async {
      try {
        result.complete(await action());
      } on Object catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    return result.future;
  }

  static void _logToDiagnostics(String message) =>
      DiagnosticsLog.instance.event('player', message);
}
