import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/failures/anime_failure.dart';

/// The typed causes behind a failed action.
///
/// Each one has exactly one short message; the technical detail never reaches
/// the screen and goes to the diagnostics log instead.
enum AppToastFailure { offline, timeout, sourceDown, permission, quota, notFound, unknown }

/// Reads the failure a toast should show from any error, with the details
/// folded into one neutral category.
AppToastFailure toastFailureFrom(Object error) {
  final AnimeFailure failure = animeFailureFrom(error);
  return switch (failure) {
    NetworkFailure() => AppToastFailure.offline,
    SourceUnavailableFailure() || NoServersFailure() =>
      AppToastFailure.sourceDown,
    NotFoundFailure() => AppToastFailure.notFound,
    RestrictedContentFailure() => AppToastFailure.permission,
    RequestCancelledFailure() || UnexpectedFailure() => AppToastFailure.unknown,
  };
}

/// The one short message for a failure category.
String toastFailureMessage(AppLocalizations l10n, AppToastFailure failure) =>
    switch (failure) {
      AppToastFailure.offline => l10n.toastOffline,
      AppToastFailure.timeout => l10n.toastTimeout,
      AppToastFailure.sourceDown => l10n.toastSourceDown,
      AppToastFailure.permission => l10n.toastPermission,
      AppToastFailure.quota => l10n.toastQuota,
      AppToastFailure.notFound => l10n.toastNotFound,
      AppToastFailure.unknown => l10n.toastUnknown,
    };
