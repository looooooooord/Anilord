/// When the episode will end, and how to say it.
library;

/// The wall-clock time the episode reaches its end at the current speed.
///
/// Only the states that actually move the answer are inputs: seeking, changing
/// the speed and pausing. It is never computed per frame.
DateTime? playerEndTime({
  required DateTime now,
  required Duration position,
  required Duration duration,
  required double speed,
  required bool playing,
}) {
  if (duration <= Duration.zero) return null;
  final Duration remaining = duration - position;
  if (remaining <= Duration.zero) return now;
  final double rate = speed <= 0 ? 1 : speed;
  return now.add(
    Duration(microseconds: (remaining.inMicroseconds / rate).round()),
  );
}

/// The next whole minute after [time], for a clock that ticks on the minute.
DateTime nextMinute(DateTime time) =>
    DateTime(time.year, time.month, time.day, time.hour, time.minute + 1);
