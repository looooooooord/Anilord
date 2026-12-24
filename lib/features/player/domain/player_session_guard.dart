import 'dart:async';

import 'package:audio_session/audio_session.dart';

/// Owns the player's audio session: configures it once on acquire, listens
/// for interruptions and noisy routes, and on release cancels both listeners
/// and abandons audio focus so no sound can continue after leaving.
/// The small part of the platform audio session this app uses. The real
/// implementation wraps `AudioSession.instance`; tests hand in a fake.
abstract interface class PlayerAudioHandle {
  Future<void> configureMusic();
  Future<void> setActive(bool active);
  Stream<AudioInterruptionEvent> get interruptions;
  Stream<void> get noisy;
}

class _PlatformAudioHandle implements PlayerAudioHandle {
  _PlatformAudioHandle(this._session);

  final AudioSession _session;

  @override
  Future<void> configureMusic() =>
      _session.configure(const AudioSessionConfiguration.music());

  @override
  Future<void> setActive(bool active) => _session.setActive(active);

  @override
  Stream<AudioInterruptionEvent> get interruptions =>
      _session.interruptionEventStream;

  @override
  Stream<void> get noisy => _session.becomingNoisyEventStream;
}

class PlayerAudioSession {
  PlayerAudioSession({
    Future<PlayerAudioHandle> Function()? session,
    this.onError,
  }) : _session = session ?? _openPlatform;

  static Future<PlayerAudioHandle> _openPlatform() async =>
      _PlatformAudioHandle(await AudioSession.instance);

  final Future<PlayerAudioHandle> Function() _session;
  final void Function(String scope, Object error)? onError;
  PlayerAudioHandle? _handle;
  StreamSubscription<AudioInterruptionEvent>? _interruptions;
  StreamSubscription<void>? _noisy;
  bool _released = true;
  int acquireCount = 0;
  int releaseCount = 0;
  int setActiveFalseCount = 0;

  bool get active => !_released;

  /// Configures the music session and listens for interruptions. Calling it
  /// again while active is harmless and replaces the callbacks.
  Future<bool> acquire({
    required void Function(bool begin) onInterrupt,
    required void Function() onNoisy,
  }) async {
    try {
      if (!_released) await release();
      final PlayerAudioHandle handle = await _session();
      _handle = handle;
      await handle.configureMusic();
      await handle.setActive(true);
      _interruptions = handle.interruptions.listen((
        AudioInterruptionEvent event,
      ) {
        if (event.begin && event.type != AudioInterruptionType.duck) {
          onInterrupt(true);
        } else if (!event.begin) {
          onInterrupt(false);
        }
      });
      _noisy = handle.noisy.listen((void _) => onNoisy());
      _released = false;
      acquireCount++;
      return true;
    } on Object catch (error) {
      onError?.call('audio', error);
      return false;
    }
  }

  /// Removes the listeners and abandons audio focus. Safe to call repeatedly
  /// and on every exit path.
  Future<void> release() async {
    if (_released && _handle == null) return;
    _released = true;
    releaseCount++;
    final Future<void> interruptions =
        _interruptions?.cancel() ?? Future<void>.value();
    final Future<void> noisy = _noisy?.cancel() ?? Future<void>.value();
    _interruptions = null;
    _noisy = null;
    await Future.wait<void>(<Future<void>>[interruptions, noisy]);
    final PlayerAudioHandle? handle = _handle;
    _handle = null;
    if (handle != null) {
      try {
        await handle.setActive(false);
        setActiveFalseCount++;
      } on Object catch (error) {
        onError?.call('audio', error);
      }
    }
  }
}

/// Keeps at most one playback engine alive at a time and counts creation and
/// disposal so tests can prove every exit path releases it.
class SingleEngineGuard {
  int _live = 0;
  int created = 0;
  int disposed = 0;

  int get live => _live;

  void engineCreated() {
    if (_live != 0) {
      throw StateError('A second playback engine was created while one lives');
    }
    _live++;
    created++;
  }

  void engineReleased() {
    if (_live > 0) _live--;
    disposed++;
  }
}
