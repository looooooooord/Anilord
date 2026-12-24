import 'dart:async';

import 'package:anilord/features/downloads/data/media_library.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The permissions Anilord asks for, in the order they are offered: each one is
/// explained on its own card, and only requested when its card appears.
enum AppPermission { notifications, storage, background, battery, microphone }

/// Reads and requests the platform permissions the app needs.
///
/// Everything goes through the platform only when the user asks for it: no
/// permission is requested silently at start-up.
class AppPermissions {
  const AppPermissions();

  static const MethodChannel _channel = MethodChannel(
    'com.anilord.app/settings',
  );

  Future<bool> isGranted(AppPermission permission) async {
    switch (permission) {
      case AppPermission.notifications:
        return NotificationService.instance.areEnabled();
      case AppPermission.storage:
        return _flag('storageStatus');
      case AppPermission.background:
        return _flag('backgroundStatus');
      case AppPermission.battery:
        return _flag('batteryStatus');
      case AppPermission.microphone:
        return _flag('microphoneStatus');
    }
  }

  /// Asks for the permission. Stages that live in the system settings return
  /// `false` because the answer only arrives when the user comes back, and the
  /// card re-reads the state on resume.
  Future<bool> request(AppPermission permission) async {
    switch (permission) {
      case AppPermission.notifications:
        return NotificationService.instance.requestPermission();
      case AppPermission.storage:
        return const MediaLibrary().requestAccess();
      case AppPermission.background:
        await _call('openBackgroundSettings');
        return false;
      case AppPermission.battery:
        return _call('requestIgnoreBattery');
      case AppPermission.microphone:
        await _call('appSettings');
        return false;
    }
  }

  /// Opens the app's own page in the system settings, where the microphone
  /// permission can be turned back on after a permanent refusal.
  Future<void> openAppSettings() async {
    await _call('appSettings');
  }

  Future<bool> _flag(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? true;
    } on Object {
      // A platform without the channel reports the permission as settled so the
      // card never blocks the app.
      return true;
    }
  }

  Future<bool> _call(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } on Object {
      // Opening the settings screen is a best effort.
    }
    return false;
  }
}

/// One stage of the permission walk, with the wording it shows.
@immutable
class PermissionStep {
  const PermissionStep(this.permission, this.icon);

  final AppPermission permission;
  final IconData icon;
}

/// The steps, in order: the ones already granted are dropped before showing.
const List<PermissionStep> kPermissionSteps = <PermissionStep>[
  PermissionStep(
    AppPermission.notifications,
    Icons.notifications_active_rounded,
  ),
  PermissionStep(AppPermission.storage, Icons.sd_storage_rounded),
  PermissionStep(AppPermission.background, Icons.sync_rounded),
  PermissionStep(AppPermission.battery, Icons.battery_saver_rounded),
  PermissionStep(AppPermission.microphone, Icons.mic_rounded),
];
