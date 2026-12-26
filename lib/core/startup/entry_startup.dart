import 'dart:async';

typedef TimerFactory = Timer Function(Duration, void Function());

/// One-shot first-frame deferral. The binding's first frame stays held until
/// [ready] is called (local state is ready) or the bounded timeout fires.
class FirstFrameDeferral {
  FirstFrameDeferral({
    required this.allowFrame,
    this.timerFactory = Timer.new,
  });

  final void Function() allowFrame;
  final TimerFactory timerFactory;
  Timer? _timer;
  bool _released = false;
  bool _armed = false;

  bool get released => _released;

  /// Starts the hard timeout. Calling it twice keeps the first timer.
  void hold(Duration timeout) {
    if (_armed || _released) return;
    _armed = true;
    _timer = timerFactory(timeout, release);
  }

  /// Local state is ready: allow the first frame exactly once.
  void ready() => release();

  void release() {
    if (_released) return;
    _released = true;
    _timer?.cancel();
    _timer = null;
    allowFrame();
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}

/// Drives the entry stage from the static first frame to the first content.
///
/// Nothing here waits for the network or any backend. [onGlide] and [onExit]
/// are called once after the minimum hold following the first frame, at the
/// hard maximum, or at the watchdog. The decision behind [onExit] must only
/// read local state.
class EntryStartupMachine {
  EntryStartupMachine({
    required this.onGlide,
    required this.onExit,
    this.minimumHold = const Duration(milliseconds: 400),
    this.hardMaximum = const Duration(milliseconds: 2600),
    this.watchdog = const Duration(milliseconds: 3000),
    this.timerFactory = Timer.new,
  });

  final void Function() onGlide;
  final void Function() onExit;
  final TimerFactory timerFactory;
  final Duration minimumHold;
  final Duration hardMaximum;
  final Duration watchdog;

  Timer? _holdTimer;
  Timer? _hardTimer;
  Timer? _watchdogTimer;
  bool _started = false;
  bool _firstFrame = false;
  bool _gliding = false;
  bool _exited = false;

  bool get gliding => _gliding;
  bool get exited => _exited;

  void start() {
    if (_started) return;
    _started = true;
    _hardTimer = timerFactory(hardMaximum, _proceed);
    _watchdogTimer = timerFactory(watchdog, _proceed);
  }

  /// Called after the static first Flutter frame is on screen. The short hold
  /// starts only then, so the splash never fades before it has been painted.
  void firstFrameRendered() {
    if (_firstFrame || _exited) return;
    _firstFrame = true;
    if (!_started) start();
    _holdTimer = timerFactory(minimumHold, _proceed);
  }

  void _proceed() {
    if (_exited) return;
    _exited = true;
    _holdTimer?.cancel();
    _hardTimer?.cancel();
    _watchdogTimer?.cancel();
    _holdTimer = null;
    _hardTimer = null;
    _watchdogTimer = null;
    if (!_gliding) {
      _gliding = true;
      onGlide();
    }
    onExit();
  }

  void dispose() {
    _holdTimer?.cancel();
    _hardTimer?.cancel();
    _watchdogTimer?.cancel();
    _holdTimer = null;
    _hardTimer = null;
    _watchdogTimer = null;
  }
}
