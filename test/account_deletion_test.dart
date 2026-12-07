import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/features/auth/domain/account_verification.dart';

void main() {
  group('a missing profile document only means deletion after it was seen', () {
    test('a new account is never deleted by its first empty snapshot', () {
      final AccountPresenceTracker tracker = AccountPresenceTracker();
      expect(
        tracker.onSnapshot(exists: false, fromCache: false),
        isFalse,
      );
      expect(tracker.hasSeenExisting, isFalse);
    });

    test('a cached snapshot is ignored, whether it exists or not', () {
      final AccountPresenceTracker tracker = AccountPresenceTracker();
      expect(tracker.onSnapshot(exists: true, fromCache: true), isFalse);
      expect(tracker.hasSeenExisting, isFalse);
      expect(tracker.onSnapshot(exists: false, fromCache: true), isFalse);
    });

    test('a server snapshot that removes a seen document is a deletion', () {
      final AccountPresenceTracker tracker = AccountPresenceTracker();
      expect(tracker.onSnapshot(exists: true, fromCache: false), isFalse);
      expect(tracker.onSnapshot(exists: false, fromCache: false), isTrue);
      // Only one confirmation is needed, and it stays confirmed.
      expect(tracker.onSnapshot(exists: false, fromCache: false), isTrue);
    });

    test('going offline after the first sighting does not fire', () {
      final AccountPresenceTracker tracker = AccountPresenceTracker();
      tracker.onSnapshot(exists: true, fromCache: false);
      expect(tracker.onSnapshot(exists: false, fromCache: true), isFalse);
    });

    test('a new session starts empty again', () {
      final AccountPresenceTracker tracker = AccountPresenceTracker();
      tracker.onSnapshot(exists: true, fromCache: false);
      tracker.reset();
      expect(tracker.hasSeenExisting, isFalse);
      expect(tracker.onSnapshot(exists: false, fromCache: false), isFalse);
    });
  });
}
