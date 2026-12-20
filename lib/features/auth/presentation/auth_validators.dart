import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';

/// Localizes a [usernameInvalidReason] result (or 'taken' for an unavailable
/// username) into the active language.
String usernameReasonMessage(AppLocalizations l10n, String reason) {
  switch (reason) {
    case 'empty':
      return l10n.authUsernameRequired;
    case 'tooShort':
      return l10n.usernameTooShort;
    case 'tooLong':
      return l10n.usernameTooLong;
    case 'mustStartWithLetter':
      return l10n.usernameMustStartWithLetter;
    case 'invalidChars':
      return l10n.usernameInvalidChars;
    case 'reserved':
      return l10n.usernameReserved;
    case 'repeatedSeparators':
      return l10n.usernameRepeatedSeparators;
    case 'trailingSeparator':
      return l10n.usernameTrailingSeparator;
    case 'blocked':
      return l10n.usernameBlocked;
    case 'taken':
    case 'مأخوذ':
      return l10n.usernameTaken;
    default:
      return reason;
  }
}

final RegExp _email = RegExp(
  r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$",
);

/// The canonical form used for sign-in, registration and password reset.
String normalizeEmailAddress(String value) => value.trim().toLowerCase();

String? validateEmail(AppLocalizations l10n, String? value) {
  final String text = normalizeEmailAddress(value ?? '');
  if (text.isEmpty) return l10n.authEmailRequired;
  if (!_email.hasMatch(text)) return l10n.authEmailInvalid;
  return null;
}

/// Minimum rules for a new password: 8+ characters with a letter and a digit.
/// Symbols are shown in the live checklist, not required by Firebase.
String? validateStrongPassword(AppLocalizations l10n, String? value) {
  final String text = value ?? '';
  if (text.isEmpty) return l10n.authPasswordRequired;
  final bool valid =
      text.length >= 8 &&
      RegExp('[A-Za-z]').hasMatch(text) &&
      RegExp('[0-9]').hasMatch(text) &&
      RegExp('[^A-Za-z0-9]').hasMatch(text);
  return valid ? null : l10n.authPasswordTooShort;
}

String? validatePassword(AppLocalizations l10n, String? value) {
  final String text = value ?? '';
  if (text.isEmpty) return l10n.authPasswordRequired;
  if (text.length < 6) return l10n.authPasswordTooShort;
  return null;
}


String? validateDisplayName(AppLocalizations l10n, String? value) {
  final String text = value?.trim() ?? '';
  if (text.isEmpty) return l10n.authDisplayNameRequired;
  if (text.length < 2) return l10n.authDisplayNameTooShort;
  if (text.length > 30) return l10n.authDisplayNameTooLong;
  if (containsBlockedWord(text.toLowerCase())) {
    return l10n.usernameBlocked;
  }
  return null;
}

String? validateUsername(AppLocalizations l10n, String? value) {
  final String text = normalizeUsername(value ?? '');
  if (text.isEmpty) return l10n.authUsernameRequired;
  if (!isValidUsername(text)) return l10n.authUsernameInvalid;
  return null;
}

String? validateConfirmPassword(
  AppLocalizations l10n,
  String? value, {
  required String password,
}) {
  if ((value ?? '').isEmpty) return l10n.authPasswordRequired;
  if (value != password) return l10n.authPasswordMismatch;
  return null;
}
