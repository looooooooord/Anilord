import 'dart:convert';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/features/notifications/domain/app_notification.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How many hand-off rows the background check may leave for the centre.
const int kNotificationInboxLimit = 50;

/// Writes one row for the in-app centre from a code path that cannot touch the
/// Hive box (the background isolate, or a download that runs outside a frame).
///
/// The app folds these rows into the store with `mergeInbox`. A repeated id
/// replaces the older copy, so an updated card never shows twice.
Future<void> addToNotificationInbox(
  SharedPreferences preferences,
  AppNotification notification, {
  int limit = kNotificationInboxLimit,
}) async {
  if (notification.id.isEmpty) return;
  try {
    await preferences.reload();
  } on Object {
    // Keep the cached copy when the platform cannot reload.
  }
  final List<String> current =
      preferences.getStringList(StorageKeys.notificationInbox) ??
      const <String>[];
  final List<String> next = <String>[
    for (final String entry in current)
      if (_idOf(entry) != notification.id) entry,
    jsonEncode(notification.toJson()),
  ];
  final List<String> bounded = next.length > limit
      ? next.sublist(next.length - limit)
      : next;
  await preferences.setStringList(StorageKeys.notificationInbox, bounded);
}

String _idOf(String entry) {
  try {
    final Object? decoded = jsonDecode(entry);
    if (decoded is Map) return decoded['id']?.toString() ?? '';
  } on Object {
    // A malformed row is dropped by the next write.
  }
  return '';
}
