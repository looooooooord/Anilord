/// Change limits for the public profile fields, shared by the client and
/// mirrored by the Firestore rules.
///
/// The timestamps are written by the server (request.time); the client only
/// reads them to show the lock and the live countdown.
library;

/// The display name can change once every 24 hours.
const Duration kDisplayNameCooldownLimit = Duration(hours: 24);

/// The username can change once every 7 days.
const Duration kUsernameCooldownLimit = Duration(days: 7);

/// The first moment [lastChangedAt] allows another change, or null when a
/// change is allowed now. A missing timestamp means the field was never
/// changed (first-time setting during registration is not a change).
DateTime? changeAllowedAt(
  DateTime? lastChangedAt, {
  required Duration cooldown,
  DateTime? now,
}) {
  if (lastChangedAt == null) return null;
  final DateTime next = lastChangedAt.toUtc().add(cooldown);
  final DateTime current = (now ?? DateTime.now()).toUtc();
  return next.isAfter(current) ? next : null;
}

DateTime? nextDisplayNameChangeAt(DateTime? lastChangedAt, {DateTime? now}) =>
    changeAllowedAt(
      lastChangedAt,
      cooldown: kDisplayNameCooldownLimit,
      now: now,
    );

DateTime? nextUsernameChangeAt(DateTime? lastChangedAt, {DateTime? now}) =>
    changeAllowedAt(
      lastChangedAt,
      cooldown: kUsernameCooldownLimit,
      now: now,
    );

/// How much time is left until [nextAllowedAt], never negative.
Duration remainingChangeDelay(DateTime nextAllowedAt, DateTime now) {
  final Duration left = nextAllowedAt.toUtc().difference(now.toUtc());
  return left.isNegative ? Duration.zero : left;
}

/// A one-time correction between the device clock and server time.
///
/// Send messages in UTC with the offset applied.
class ServerClock {
  const ServerClock({this.offset = Duration.zero});

  /// Builds the correction from one server timestamp and the device time at
  /// which it was received.
  factory ServerClock.fromServerTimestamp(
    DateTime serverTime, {
    DateTime? deviceTime,
  }) {
    final DateTime device = (deviceTime ?? DateTime.now()).toUtc();
    return ServerClock(offset: serverTime.toUtc().difference(device));
  }

  final Duration offset;

  DateTime now({DateTime? deviceNow}) =>
      (deviceNow ?? DateTime.now()).toUtc().add(offset);
}

/// The four parts of the change-limit countdown.
class CountdownParts {
  const CountdownParts({
    required this.days,
    required this.hours,
    required this.minutes,
    required this.seconds,
  });

  factory CountdownParts.fromDuration(Duration duration) {
    final int total = duration.isNegative ? 0 : duration.inSeconds;
    return CountdownParts(
      days: total ~/ Duration.secondsPerDay,
      hours: (total ~/ Duration.secondsPerHour) % 24,
      minutes: (total ~/ Duration.secondsPerMinute) % 60,
      seconds: total % 60,
    );
  }

  final int days;
  final int hours;
  final int minutes;
  final int seconds;

  bool get isZero => days == 0 && hours == 0 && minutes == 0 && seconds == 0;

  /// Two-digit display for one part, e.g. `07`.
  static String twoDigits(int value) =>
      value < 10 ? '0$value' : value.toString();

  @override
  bool operator ==(Object other) =>
      other is CountdownParts &&
      other.days == days &&
      other.hours == hours &&
      other.minutes == minutes &&
      other.seconds == seconds;

  @override
  int get hashCode => Object.hash(days, hours, minutes, seconds);

  @override
  String toString() => '$days:$hours:$minutes:$seconds';
}
