import 'dart:async';

import 'package:flutter/services.dart';

/// The bridge to the Android foreground service that keeps the Dart download
/// engine alive when the task is swiped away or the screen turns off.
///
/// Every call is best-effort: in unit tests and on platforms without the
/// native service a missing plugin is ignored, so the engine keeps working.
class DownloadBackground {
  DownloadBackground({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.anilord.app/background_download';

  final MethodChannel _channel;

  bool _started = false;
  DateTime _lastUpdate = DateTime.fromMillisecondsSinceEpoch(0);

  bool get isStarted => _started;

  /// Mirrors the queue state into the persistent foreground notification.
  Future<void> sync({
    required bool active,
    required String title,
    required String body,
    required int percent,
  }) async {
    try {
      if (active) {
        final int safe = percent.clamp(0, 100);
        final DateTime now = DateTime.now();
        if (!_started) {
          _started = true;
          _lastUpdate = now;
          await _channel.invokeMethod<void>('start', <String, Object?>{
            'title': title,
            'body': body,
            'percent': safe,
          });
        } else if (now.difference(_lastUpdate) >=
            const Duration(milliseconds: 800)) {
          _lastUpdate = now;
          await _channel.invokeMethod<void>('update', <String, Object?>{
            'title': title,
            'body': body,
            'percent': safe,
          });
        }
      } else if (_started) {
        _started = false;
        await _channel.invokeMethod<void>('stop');
      }
    } on MissingPluginException {
      // No native service (tests or another platform).
    } on PlatformException {
      // A refused foreground start must never break the download itself.
    } on Object {
      // Best effort only.
    }
  }

  /// True when the native service started the engine for queued work.
  Future<bool> consumeWake() async {
    try {
      return await _channel.invokeMethod<bool>('consumeWake') ?? false;
    } on Object {
      return false;
    }
  }

  /// Registers the native -> Dart wake callback for a service restart.
  void bindWake(Future<void> Function() onWake) {
    try {
      _channel.setMethodCallHandler((MethodCall call) async {
        if (call.method == 'wake') await onWake();
        return null;
      });
    } on Object {
      // Missing plugin in tests.
    }
  }
}
