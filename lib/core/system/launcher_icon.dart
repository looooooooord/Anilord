import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

import 'package:anilord/core/theme/theme_controller.dart';

const MethodChannel _channel = MethodChannel('com.anilord.app/launcher_icon');

/// Which launcher icon the home screen should show.
enum LauncherIconMode {
  /// The adaptive icon follows the device's own light/dark setting.
  system,

  /// The logo on white.
  light,

  /// The logo on black.
  dark,
}

/// The mode the appearance asks for: a pinned appearance pins the icon, the
/// system appearance lets the device decide.
LauncherIconMode launcherIconFor(AppThemeMode mode) => switch (mode) {
  AppThemeMode.system => LauncherIconMode.system,
  AppThemeMode.light => LauncherIconMode.light,
  // AMOLED is a dark appearance too: both use the black icon.
  AppThemeMode.dark => LauncherIconMode.dark,
};

/// Applies [mode] natively. The activity aliases are switched with
/// DONT_KILL_APP, and the new one is enabled before the old ones are disabled,
/// so the launcher always has an entry. Failures are ignored: the icon the
/// device already shows stays, and everything else keeps working.
Future<void> syncLauncherIcon(LauncherIconMode mode) async {
  try {
    await _channel.invokeMethod<void>('apply', <String, Object?>{
      'mode': mode.name,
    });
  } on Object {
    // A platform without the channel keeps its icon.
  }
}

/// Keeps the launcher icon in step with the appearance, without ever touching
/// the launcher while the app is on screen: a change is applied when the app
/// goes to the background (or immediately when it is already there, as at
/// startup or after a synced preference), and only when it actually changed.
class LauncherIconSync extends StatefulWidget {
  const LauncherIconSync({
    required this.themeMode,
    required this.child,
    super.key,
  });

  final AppThemeMode themeMode;
  final Widget child;

  @override
  State<LauncherIconSync> createState() => _LauncherIconSyncState();
}

class _LauncherIconSyncState extends State<LauncherIconSync>
    with WidgetsBindingObserver {
  LauncherIconMode _applied = LauncherIconMode.system;
  LauncherIconMode _wanted = LauncherIconMode.system;
  AppLifecycleState _lifecycle = AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _wanted = launcherIconFor(widget.themeMode);
    _applied = _wanted;
    // The value the icon was last switched to survives a restart; asking the
    // platform for it costs one call and keeps the two in step.
    _readApplied();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _readApplied() async {
    try {
      final String? name = await _channel.invokeMethod<String>('current');
      LauncherIconMode? current;
      for (final LauncherIconMode mode in LauncherIconMode.values) {
        if (mode.name == name) current = mode;
      }
      if (current != null) {
        _applied = current;
        _flush();
      }
    } on Object {
      // No channel: keep the assumption.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _flush();
    }
  }

  @override
  void didUpdateWidget(LauncherIconSync oldWidget) {
    super.didUpdateWidget(oldWidget);
    _wanted = launcherIconFor(widget.themeMode);
    // A synced preference can land while the app is already in the background:
    // apply it there and then. On screen it waits for the next pause.
    if (_lifecycle != AppLifecycleState.resumed) _flush();
  }

  void _flush() {
    if (_wanted == _applied) return;
    _applied = _wanted;
    syncLauncherIcon(_wanted);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
