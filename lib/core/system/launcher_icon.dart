import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;

/// The launcher alias the app asks Android to show.
///
/// Android keeps one launcher entry per appearance as an activity-alias, and
/// the app enables exactly one. Changing it while the app is on screen makes
/// some launchers and OEMs close the app. This side only records what the next
/// background moment should apply; the platform call happens after the app
/// pauses.
abstract interface class LauncherIconPlatform {
  /// Applies [dark] (true = dark icon, false = light icon).
  ///
  /// Must never be called while the app is on screen.
  Future<void> apply({required bool dark});
}

/// The real channel: `com.anilord.app/settings` → `applyLauncherIcon`.
class MethodChannelLauncherIcons implements LauncherIconPlatform {
  const MethodChannelLauncherIcons();

  static const MethodChannel _channel = MethodChannel(
    'com.anilord.app/settings',
  );

  @override
  Future<void> apply({required bool dark}) async {
    try {
      await _channel.invokeMethod<void>('applyLauncherIcon', <String, Object?>{
        'dark': dark,
      });
    } on Object {
      // A platform without the channel keeps the last icon; nothing to do.
    }
  }
}

/// Schedules the launcher icon switch to a safe moment.
///
/// Rules, in order:
/// * while the app is resumed nothing is applied — the desired variant is only
///   recorded, so a theme switch never flips an alias under the user;
/// * when the app pauses, the newest request is applied after a short debounce
///   and only if it differs from the variant already applied in this process;
/// * cancellation: a resume before the debounce cancels the pending change;
/// * a second request before the debounce wins (the latest request is applied);
/// * a blocked context (the first-run/sign-in flow, an update install) skips
///   the change entirely and leaves the icon as it is.
class LauncherIconScheduler {
  LauncherIconScheduler({
    required this.platform,
    this.debounce = const Duration(milliseconds: 900),
  });

  final LauncherIconPlatform platform;
  final Duration debounce;

  bool _resumed = true;
  bool? _desired;
  bool? _applied;
  bool _blocked = false;
  Timer? _timer;

  /// True while the app is on screen.
  bool get resumed => _resumed;

  /// The variant waiting for the next background moment, if any.
  bool? get pending => _desired == _applied ? null : _desired;

  @visibleForTesting
  bool? get applied => _applied;

  /// Records the variant the effective theme asks for. The safe value is
  /// computed from the theme itself, so system mode follows the device.
  void request({required bool dark}) {
    if (_desired == dark) return;
    _desired = dark;
    if (!_resumed) _schedule();
  }

  /// A blocked context keeps the current icon (for example a sign-in screen
  /// where the launcher may be in the middle of a task switch).
  void blocked(bool value) {
    if (_blocked == value) return;
    _blocked = value;
    if (value) _cancel();
  }

  void lifecycle(AppLifecycleState state) {
    final bool resumed = state == AppLifecycleState.resumed;
    if (resumed == _resumed) return;
    _resumed = resumed;
    if (resumed) {
      _cancel();
    } else if (_desired != null) {
      _schedule();
    }
  }

  void _schedule() {
    if (_blocked) return;
    _timer?.cancel();
    _timer = Timer(debounce, _apply);
  }

  void _cancel() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _apply() async {
    _timer = null;
    final bool? want = _desired;
    if (want == null || _resumed || _blocked) return;
    if (want == _applied) return;
    _applied = want;
    try {
      await platform.apply(dark: want);
    } on Object {
      // Let the next pause try again rather than remember a failure.
      _applied = null;
    }
  }

  void dispose() {
    _cancel();
  }
}

/// The app-wide scheduler, with the platform channel. Tests build their own
/// instance with a fake platform.
final LauncherIconScheduler launcherIcons = LauncherIconScheduler(
  platform: const MethodChannelLauncherIcons(),
);
