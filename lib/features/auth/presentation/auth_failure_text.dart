import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/auth/domain/auth_failure.dart';

/// The one friendly line shown for a failure.
String authFailureMessage(
  AppLocalizations l10n,
  AuthFailure failure, {
  AppNumbers? numbers,
}) =>
    switch (failure) {
      AuthInvalidCredentialsFailure() => l10n.authErrorInvalidCredentials,
      AuthEmailInUseFailure() => l10n.authErrorEmailInUse,
      AuthUsernameTakenFailure() => l10n.authErrorUsernameTaken,
      AuthWeakPasswordFailure() => l10n.authErrorWeakPassword,
      AuthNetworkFailure() => l10n.authErrorNetwork,
      AuthUserNotFoundFailure() => l10n.authErrorUserNotFound,
      AuthUnknownFailure() => l10n.authErrorUnknown,
      AuthGoogleSignInFailure() => l10n.authErrorGoogleSignIn,
      AuthGoogleConfigurationFailure() => l10n.authErrorGoogleConfig,
      AuthGoogleNetworkFailure() => l10n.authErrorGoogleNetwork,
      AuthGoogleMissingTokenFailure() => l10n.authErrorGoogleToken,
      // A cancelled flow is silent: the caller checks for it, and this string
      // is never shown.
      AuthGoogleCancelledFailure() => '',
      AuthUsernameCooldownFailure(nextAllowed: final DateTime next) =>
        l10n.authErrorUsernameCooldown(
          _formatDate(
            numbers ??
                AppNumbers(
                  languageCode: l10n.localeName == 'en' ? 'en' : 'ar',
                ),
            next,
          ),
        ),
      AuthDisplayNameCooldownFailure(nextAllowed: final DateTime next) =>
        l10n.authErrorDisplayNameCooldown(
          _formatDate(
            numbers ??
                AppNumbers(
                  languageCode: l10n.localeName == 'en' ? 'en' : 'ar',
                ),
            next,
          ),
        ),
      AuthAgeRestrictedFailure() => l10n.authErrorAgeRestricted,
      AuthAccountExistsWithDifferentCredentialFailure() =>
        l10n.authErrorDifferentCredential,
      AuthEmailNotVerifiedFailure() => l10n.authErrorEmailNotVerified,
      AuthPlayServicesFailure() => l10n.authErrorPlayServices,
      AuthTooManyRequestsFailure() => l10n.authErrorTooManyRequests,
      AuthOperationNotAllowedFailure() =>
        l10n.authErrorOperationNotAllowed,
      AuthUserDisabledFailure() => l10n.authErrorUserDisabled,
            AuthRequiresRecentLoginFailure() => l10n.authErrorRequiresRecentLogin,
      AuthPermissionDeniedFailure() => l10n.authErrorPermissionDenied,
      AuthWrongPasswordFailure() => l10n.authErrorWrongPassword,
      AuthExpiredLinkFailure() => l10n.authErrorExpiredLink,
    };

String _formatDate(AppNumbers numbers, DateTime date) {
  try {
    return numbers.date(date, pattern: 'yMd');
  } on Object {
    return numbers.text(date.toIso8601String().substring(0, 10));
  }
}

/// Shows a small floating message above the form, using the active theme.
/// An empty message means the failure is silent (a cancelled flow).
void showAuthMessage(BuildContext context, String message) {
  if (message.isEmpty) return;
  AppToast.error(context, message);
}
