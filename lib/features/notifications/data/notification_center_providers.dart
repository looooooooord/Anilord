import 'package:anilord/core/session/session_providers.dart';
import 'package:anilord/features/notifications/data/notification_store.dart';
import 'package:anilord/features/notifications/domain/app_notification.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The single store the badge and the screen read from.
final notificationStoreProvider = Provider<NotificationStore>((ref) {
  // The centre belongs to the account: the wipe empties it before this is
  // read again under the next scope.
  ref.watch(sessionScopeProvider);
  return NotificationStore.instance!;
});

/// Every notification, newest first, live.
final notificationsProvider = StreamProvider<List<AppNotification>>(
  (ref) => ref.watch(notificationStoreProvider).watch(),
);

/// How many have not been read yet.
final unreadNotificationsProvider = Provider<int>((ref) {
  final List<AppNotification> items =
      ref.watch(notificationsProvider).asData?.value ??
      const <AppNotification>[];
  return items.where((AppNotification item) => !item.read).length;
});
