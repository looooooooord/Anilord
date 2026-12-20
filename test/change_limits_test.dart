import 'package:anilord/features/auth/domain/change_limits.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime now = DateTime.utc(2026, 6, 10, 12);

  group('change limits', () {
    test('display name cooldown is 24 hours', () {
      expect(kDisplayNameCooldownLimit, const Duration(hours: 24));
      expect(
        nextDisplayNameChangeAt(
          now.subtract(const Duration(hours: 23)),
          now: now,
        ),
        now.add(const Duration(hours: 1)),
      );
      expect(
        nextDisplayNameChangeAt(
          now.subtract(const Duration(hours: 24)),
          now: now,
        ),
        isNull,
      );
      expect(nextDisplayNameChangeAt(null, now: now), isNull);
    });

    test('username cooldown is 7 days', () {
      expect(kUsernameCooldownLimit, const Duration(days: 7));
      expect(kUsernameChangeCooldown, const Duration(days: 7));
      expect(
        nextUsernameChangeAt(now.subtract(const Duration(days: 6)), now: now),
        now.add(const Duration(days: 1)),
      );
      expect(
        nextUsernameChangeAt(now.subtract(const Duration(days: 7)), now: now),
        isNull,
      );
      expect(usernameChangeAllowedAt(null, now: now), isNull);
    });

    test('remaining delay never goes negative', () {
      expect(
        remainingChangeDelay(now.add(const Duration(seconds: 30)), now),
        const Duration(seconds: 30),
      );
      expect(
        remainingChangeDelay(now.subtract(const Duration(seconds: 1)), now),
        Duration.zero,
      );
    });

    test('server clock offset corrects the device clock once', () {
      final DateTime device = DateTime.utc(2026, 6, 10, 12);
      // The device is one hour behind the server.
      final ServerClock clock = ServerClock.fromServerTimestamp(
        device.add(const Duration(hours: 1)),
        deviceTime: device,
      );
      expect(clock.offset, const Duration(hours: 1));
      expect(
        clock.now(deviceNow: device),
        device.add(const Duration(hours: 1)),
      );
    });

    test('countdown parts split days, hours, minutes and seconds', () {
      const Duration value = Duration(
        days: 6,
        hours: 23,
        minutes: 59,
        seconds: 58,
      );
      final CountdownParts parts = CountdownParts.fromDuration(value);
      expect(parts.days, 6);
      expect(parts.hours, 23);
      expect(parts.minutes, 59);
      expect(parts.seconds, 58);
      expect(parts.isZero, isFalse);
      expect(parts.toString(), '6:23:59:58');
      expect(CountdownParts.twoDigits(7), '07');
      expect(CountdownParts.twoDigits(12), '12');

      final CountdownParts zero = CountdownParts.fromDuration(
        const Duration(seconds: -5),
      );
      expect(zero.isZero, isTrue);
      expect(CountdownParts.fromDuration(Duration.zero).toString(), '0:0:0:0');
    });

    test('a ticking second updates one part at a time', () {
      final CountdownParts before = CountdownParts.fromDuration(
        const Duration(hours: 1, seconds: 2),
      );
      final CountdownParts after = CountdownParts.fromDuration(
        const Duration(hours: 1, seconds: 1),
      );
      expect(before.seconds, 2);
      expect(after.seconds, 1);
      expect(before.hours, after.hours);
      expect(before.minutes, after.minutes);
      expect(before.days, after.days);
    });
  });
}
