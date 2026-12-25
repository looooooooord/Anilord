/// Parses a source-provided duration field into an [Duration].
///
/// Accepts clock strings (`h:mm:ss` / `mm:ss`), plain seconds and plain
/// minutes. A bare number below 600 is read as minutes (an episode is not a
/// few seconds long), anything above as seconds.
Duration? parseSourceDuration(Object? raw) {
  if (raw == null) return null;
  if (raw is Duration) return raw > Duration.zero ? raw : null;
  if (raw is num) {
    final double value = raw.toDouble();
    if (value <= 0) return null;
    return value < 600
        ? Duration(seconds: (value * 60).round())
        : Duration(seconds: value.round());
  }
  final String text = raw.toString().trim();
  if (text.isEmpty) return null;
  final RegExp clock = RegExp(r'^(\d+):(\d{1,2})(?::(\d{1,2}))?$');
  final RegExpMatch? match = clock.firstMatch(text);
  if (match != null) {
    final int a = int.parse(match.group(1)!);
    final int b = int.parse(match.group(2)!);
    final int? c = match.group(3) == null ? null : int.parse(match.group(3)!);
    final int seconds = c == null ? a * 60 + b : a * 3600 + b * 60 + c;
    return seconds > 0 ? Duration(seconds: seconds) : null;
  }
  final num? number = num.tryParse(text);
  return number == null ? null : parseSourceDuration(number);
}
