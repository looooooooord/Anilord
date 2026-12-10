import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';
import 'package:anilord/features/notifications/data/notification_worker.dart';
import 'package:anilord/features/notifications/domain/notification_preferences.dart';

/// What the system currently allows and when the last check ran.
@immutable
class NotificationStatus {
  const NotificationStatus({
    required this.permissionGranted,
    required this.batteryRestricted,
    required this.lastCheck,
  });

  final bool permissionGranted;

  /// True when the system may delay the background check to save power.
  final bool batteryRestricted;
  final DateTime? lastCheck;
}

/// Read whenever the settings section opens, so a switch changed in the
/// system settings shows at once.
final notificationStatusProvider = FutureProvider<NotificationStatus>((
  Ref ref,
) async {
  final SharedPreferences preferences = ref.watch(sharedPreferencesProvider);
  final bool granted = await NotificationService.instance.areEnabled();
  var restricted = false;
  try {
    final PermissionStatus status =
        await Permission.ignoreBatteryOptimizations.status;
    restricted = !status.isGranted;
  } on Object {
    // A platform without the permission reports nothing.
  }
  return NotificationStatus(
    permissionGranted: granted,
    batteryRestricted: restricted,
    lastCheck: DateTime.tryParse(
      preferences.getString(StorageKeys.notificationLastCheck) ?? '',
    ),
  );
});

/// The in-app «فحص الآن»: reads the feed immediately and returns how many
/// episodes were announced. It never throws; a failure is logged.
Future<int> runNotificationCheckNow(SharedPreferences preferences) async {
  try {
    return await NotificationRunner.checkNow(preferences);
  } on Object {
    return 0;
  }
}

/// Asks the system to stop delaying the background check.
Future<bool> requestBatteryExemption() async {
  try {
    final PermissionStatus status =
        await Permission.ignoreBatteryOptimizations.status;
    if (status.isGranted) return true;
    final PermissionStatus result =
        await Permission.ignoreBatteryOptimizations.request();
    return result.isGranted;
  } on Object {
    return false;
  }
}

/// One clean question, asked once, after alerts are on and permitted.
Future<void> maybeAskBatteryOptimization(
  SharedPreferences preferences,
  BuildContext context,
) async {
  if (!context.mounted) return;
  final NotificationPreferences settings = NotificationPreferences.load(
    preferences,
  );
  if (!settings.anyEnabled) return;
  if (preferences.getBool(StorageKeys.notificationBatteryAsked) ?? false) {
    return;
  }
  final PermissionStatus status;
  try {
    status = await Permission.ignoreBatteryOptimizations.status;
  } on Object {
    return;
  }
  if (status.isGranted) {
    await preferences.setBool(StorageKeys.notificationBatteryAsked, true);
    return;
  }
  await preferences.setBool(StorageKeys.notificationBatteryAsked, true);
  if (!context.mounted) return;
  final AppLocalizations l10n = AppLocalizations.of(context);
  final bool? allow = await AppSheets.dialog<bool>(
    context,
    title: l10n.notificationBatteryAskTitle,
    message: l10n.notificationBatteryAskBody,
    primaryLabel: l10n.notificationBatteryAllow,
    primaryValue: true,
    secondaryLabel: l10n.notificationBatteryLater,
    secondaryValue: false,
  );
  if (allow != true) return;
  unawaited(requestBatteryExemption());
}
