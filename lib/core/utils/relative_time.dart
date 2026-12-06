import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';

/// One localized, grammatically correct «time ago» label.
///
/// Everything shorter than a week uses the plural keys in the ARB files, so
/// Arabic gets its full zero/one/two/few/many/other range; older dates fall
/// back to a short localized date.
String relativeReleaseTime(
  BuildContext context,
  AppLocalizations l10n,
  DateTime releasedAt,
  DateTime now,
  AppNumbers numbers,
) {
  final Duration age = now.difference(releasedAt);
  if (age.isNegative) return l10n.timeJustNow;
  if (age.inMinutes < 1) return l10n.timeJustNow;
  if (age.inMinutes < 60) {
    return numbers.text(l10n.timeMinuteAgo(age.inMinutes));
  }
  if (age.inHours < 24 && now.day == releasedAt.day) {
    return numbers.text(l10n.timeHourAgo(age.inHours));
  }
  if (age.inHours < 48) return l10n.timeYesterday;
  if (age.inDays < 7) return numbers.text(l10n.timeDayAgo(age.inDays));

  return numbers.date(releasedAt);
}

/// Ticks once a minute (and immediately on subscription) so every «time ago»
/// label on screen stays true without its own timer.
final minuteTickProvider = StreamProvider.autoDispose<DateTime>((ref) async* {
  yield DateTime.now();
  yield* Stream<void>.periodic(
    const Duration(minutes: 1),
  ).map((void _) => DateTime.now());
});
