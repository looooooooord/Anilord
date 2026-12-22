import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/features/notifications/domain/alert_rules.dart';

/// The one body line used by the shade card and the in-app centre.
///
/// Episodes say «الحلقة N متوفرة الآن 🎉🎉» and movies say «فيلم متوفر الآن 🎉🎉».
String episodeAlertBody({
  required EpisodeAlert alert,
  required AppLocalizations l10n,
  required AppNumbers numbers,
}) {
  final String line = alert.isMovie
      ? l10n.movieAvailableBanner
      : l10n.episodeAvailableBanner(alert.episodeNumber);
  return numbers.text(line);
}
