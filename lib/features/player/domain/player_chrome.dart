import 'package:flutter/services.dart';

typedef OrientationSetter =
    Future<void> Function(List<DeviceOrientation> orientations);
typedef UiModeSetter = Future<void> Function(SystemUiMode mode);

/// Owns the player's system chrome: landscape immersive inside the player,
/// and portrait with the normal bars again on every exit path.
class PlayerChrome {
  PlayerChrome({OrientationSetter? setOrientations, UiModeSetter? setUiMode})
    : _setOrientations =
          setOrientations ?? SystemChrome.setPreferredOrientations,
      _setUiMode =
          setUiMode ?? SystemChrome.setEnabledSystemUIMode;

  static const List<DeviceOrientation> landscape = <DeviceOrientation>[
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ];
  static const List<DeviceOrientation> portrait = <DeviceOrientation>[
    DeviceOrientation.portraitUp,
  ];

  final OrientationSetter _setOrientations;
  final UiModeSetter _setUiMode;

  bool entered = false;
  bool rotationLocked = false;

  Future<void> enter() async {
    entered = true;
    rotationLocked = false;
    await _setUiMode(SystemUiMode.immersiveSticky);
    await _setOrientations(landscape);
  }

  Future<void> restore() async {
    entered = false;
    rotationLocked = false;
    await _setOrientations(portrait);
    await _setUiMode(SystemUiMode.edgeToEdge);
  }

  Future<void> lock(DeviceOrientation orientation) async {
    rotationLocked = true;
    await _setOrientations(<DeviceOrientation>[orientation]);
  }

  Future<void> unlockRotation() async {
    rotationLocked = false;
    await _setOrientations(landscape);
  }
}
