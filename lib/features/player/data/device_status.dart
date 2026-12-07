import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The phone's battery, as the player shows it.
@immutable
class DeviceBattery {
  const DeviceBattery({required this.level, required this.charging});

  /// Charge in percent, 0–100.
  final int level;
  final bool charging;
}

/// The two device facts the player needs but Flutter does not expose: the
/// display's rotation (to lock the landscape side that is in use) and the
/// battery. Both ride the app's own settings channel, so no package and no
/// extra plugin is needed; every call answers null when it cannot be read.
abstract final class DeviceStatus {
  static const MethodChannel _channel = MethodChannel(
    'com.anilord.app/settings',
  );

  static Future<DeviceBattery?> battery() async {
    if (!Platform.isAndroid) return null;
    try {
      final Object? value = await _channel.invokeMethod<Object?>(
        'batteryState',
      );
      if (value is Map) {
        final int level = (value['level'] as num?)?.toInt() ?? -1;
        if (level < 0) return null;
        return DeviceBattery(
          level: level.clamp(0, 100),
          charging: value['charging'] as bool? ?? false,
        );
      }
    } on Object {
      // An older build of the app, or no channel at all.
    }
    return null;
  }

  /// The display rotation: 0 portrait, 1 landscape turned one way, 3 the
  /// other. Null when it cannot be read.
  static Future<int?> displayRotation() async {
    if (!Platform.isAndroid) return null;
    try {
      final int? value = await _channel.invokeMethod<int>('displayRotation');
      if (value == null || value < 0 || value > 3) return null;
      return value;
    } on Object {
      return null;
    }
  }

  /// The landscape side a display rotation stands for.
  static DeviceOrientation landscapeOf(int rotation) => rotation == 3
      ? DeviceOrientation.landscapeRight
      : DeviceOrientation.landscapeLeft;
}
