import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';

/// How a size reads in the interface: whole gigabytes, one decimal for the
/// smaller units, and the localized unit beside it — through [AppNumbers].
String formatFileSize(AppLocalizations l10n, AppNumbers numbers, int bytes) {
  if (bytes <= 0) return '';
  const int kb = 1024;
  const int mb = kb * 1024;
  const int gb = mb * 1024;
  if (bytes >= gb) {
    final double value = bytes / gb;
    return l10n.sizeGb(
      numbers.decimal(value, fractionDigits: value >= 10 ? 0 : 1),
    );
  }
  if (bytes >= mb) {
    final double value = bytes / mb;
    return l10n.sizeMb(
      numbers.decimal(value, fractionDigits: value >= 100 ? 0 : 1),
    );
  }
  final double value = bytes / kb;
  return l10n.sizeKb(
    numbers.decimal(value, fractionDigits: value >= 100 ? 0 : 1),
  );
}

/// «23:40» for a length the sheet can compare at a glance.
String formatClock(Duration? duration, AppNumbers numbers) {
  if (duration == null || duration <= Duration.zero) return '';
  final int total = duration.inSeconds;
  final int hours = total ~/ 3600;
  final int minutes = (total % 3600) ~/ 60;
  final String mm = numbers.integer(minutes).padLeft(2, '0');
  return hours > 0
      ? '${numbers.integer(hours)}:$mm'
      : '${numbers.integer(minutes)}:'
            '${numbers.integer(total % 60).padLeft(2, '0')}';
}
