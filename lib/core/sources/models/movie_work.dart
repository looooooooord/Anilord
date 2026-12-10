import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';

/// A work is a movie only when its own type says so. Specials, OVAs and
/// unknown titles keep the series layout, so a mis-tagged title is never
/// silently turned into a film.
bool isMovieWork(AnimeSummary summary) => summary.type == AnimeType.movie;

/// A work is upcoming only when its own status says so. An empty episode list
/// is never read as «قريباً».
bool isUpcomingWork(AnimeSummary summary) =>
    summary.status == AnimeStatus.upcoming;

/// A short or one-off work: an OVA, an ONA special or a special episode.
bool isSpecialWork(AnimeSummary summary) =>
    summary.type == AnimeType.ova || summary.type == AnimeType.special;

/// The name a movie is saved, shared and notified under.
String movieName(String title) => '$title 🍿';

/// «1 س 45 د» for a film's runtime, in the reader's digits.
String movieRuntimeLabel(
  AppLocalizations l10n,
  AppNumbers numbers,
  Duration runtime,
) {
  final int minutes = runtime.inMinutes;
  final int hours = minutes ~/ 60;
  final int rest = minutes % 60;
  if (hours <= 0) return numbers.text(l10n.movieRuntimeMinutes(rest));
  return numbers.text(l10n.movieRuntimeHours(hours, rest));
}

/// How much of the film is left, for the resume line under its button.
String movieRemainingLabel(
  AppLocalizations l10n,
  AppNumbers numbers,
  Duration runtime,
  double watchedFraction,
) {
  final int left = (runtime.inMinutes * (1 - watchedFraction)).round();
  return numbers.text(l10n.movieRemaining(left.clamp(1, runtime.inMinutes)));
}
