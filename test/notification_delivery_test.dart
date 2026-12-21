import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/features/notifications/data/notification_ids.dart';
import 'package:anilord/features/notifications/data/notification_inbox.dart';
import 'package:anilord/features/notifications/domain/app_notification.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

AppNotification _item(String id, String body) => AppNotification(
  id: id,
  kind: AppNotificationKind.episode,
  title: 'Title',
  body: body,
  createdAt: DateTime(2026, 12, 21),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('notification ids', () {
    test('one key keeps one id across calls', () {
      expect(
        notificationIdFor('download:abc'),
        notificationIdFor('download:abc'),
      );
    });

    test('near keys never share an id in practice', () {
      expect(
        notificationIdFor('download:abc'),
        isNot(notificationIdFor('download:abd')),
      );
      expect(
        notificationIdFor('episode:a|b'),
        isNot(notificationIdFor('episode:a|c')),
      );
    });

    test('the id stays inside the per-item range', () {
      for (final String key in <String>['a', 'download:123', 'episode:x|y']) {
        expect(notificationIdFor(key), greaterThanOrEqualTo(10000));
        expect(notificationIdFor(key), lessThan(10000 + (1 << 20)));
      }
    });
  });

  group('the centre inbox', () {
    setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

    test('a repeated id replaces the older row', () async {
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      await addToNotificationInbox(preferences, _item('a', 'old'));
      await addToNotificationInbox(preferences, _item('a', 'new'));
      await addToNotificationInbox(preferences, _item('b', 'other'));

      final List<String> rows =
          preferences.getStringList(StorageKeys.notificationInbox)!;
      expect(rows.length, 2);
      expect(rows.first, contains('new'));
      expect(rows.last, contains('other'));
    });

    test('the inbox stays bounded and keeps the newest rows', () async {
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      for (int index = 0; index < kNotificationInboxLimit + 5; index++) {
        await addToNotificationInbox(preferences, _item('id$index', 'row'));
      }
      final List<String> rows =
          preferences.getStringList(StorageKeys.notificationInbox)!;
      expect(rows.length, kNotificationInboxLimit);
      expect(rows.last, contains('id${kNotificationInboxLimit + 4}'));
    });
  });
}
