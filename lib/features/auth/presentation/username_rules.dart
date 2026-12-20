/// Pure username rules shared by registration, Google completion and profile
/// edit. No Flutter/UI dependencies so they can be unit-tested directly.
library;

import 'package:anilord/features/auth/domain/change_limits.dart';

const Set<String> kReservedUsernames = <String>{
  'admin',
  'anilord',
  'support',
  'official',
  'moderator',
  'staff',
  'system',
  'root',
  'help',
  'administrator',
  'mod',
  'owner',
  'info',
  'contact',
  'service',
  'null',
  'undefined',
  'anilordapp',
  'helpdesk',
  'security',
  'team',
  'mail',
  'webmaster',
  'api',
  'dev',
  'developer',
};

/// Short strings that are refused inside a handle, in Arabic and English:
/// a handle is a public name, so insults are kept out of it.
const List<String> kBlockedUsernameParts = <String>[
  // English
  'fuck',
  'shit',
  'bitch',
  'cunt',
  'dick',
  'porn',
  'sex',
  'nazi',
  'hitler',
  'rape',
  'slut',
  'whore',
  'kys',
  // Arabic
  'كس',
  'شرموط',
  'شرموطة',
  'عاهر',
  'عاهرة',
  'زب',
  'طيز',
  'خرا',
  'خراء',
  'قحب',
  'قحبة',
  'منيوك',
  'متناك',
  'زاني',
  'زانية',
  'كلب',
  'حمار',
  'غبي',
];

/// Whether [username] (normalized) carries a blocked word.
bool containsBlockedWord(String username) =>
    kBlockedUsernameParts.any(username.contains);

/// The minimum age an account may have, in years.
const int kMinimumAge = 13;

/// One handle change per this window, enforced here and in Firestore rules.
const Duration kUsernameChangeCooldown = kUsernameCooldownLimit;

/// The first moment another handle can be chosen, or null when one can be.
DateTime? usernameChangeAllowedAt(DateTime? changedAt, {DateTime? now}) =>
    nextUsernameChangeAt(changedAt, now: now);

/// Whether [age] (in whole years) reaches the minimum.
bool isOldEnough(int age) => age >= kMinimumAge;

/// The age in whole years at [now].
int ageFromBirthDate(DateTime birthDate, {DateTime? now}) {
  final DateTime today = now ?? DateTime.now();
  int age = today.year - birthDate.year;
  if (today.month < birthDate.month ||
      (today.month == birthDate.month && today.day < birthDate.day)) {
    age--;
  }
  return age < 0 ? 0 : age;
}

/// A birth date for someone [age] years old: today's month and day, in that
/// year. The age picker works in whole years, so this keeps it exact.
DateTime birthDateFromAge(int age, {DateTime? now}) {
  final DateTime today = now ?? DateTime.now();
  final DateTime date = DateTime(today.year - age, today.month, today.day);
  return date.isAfter(today)
      ? DateTime(today.year - age - 1, today.month, today.day)
      : date;
}

/// Normalizes raw input: trim + lowercase.
String normalizeUsername(String raw) => raw.trim().toLowerCase();

/// Returns true when [username] (already normalized) is structurally valid:
/// 3–20 chars, starts with a letter, only a–z, 0–9, `_`, `.`.
bool isValidUsernameFormat(String username) {
  if (username.length < 3 || username.length > 20) return false;
  if (!RegExp(r'^[a-z]').hasMatch(username)) return false;
  if (!RegExp(r'^[a-z][a-z0-9._]*$').hasMatch(username)) return false;
  if (username.contains('..') || username.contains('__')) return false;
  if (username.endsWith('.') || username.endsWith('_')) return false;
  return true;
}

/// Whether [username] (normalized) is a reserved name.
bool isReservedUsername(String username) =>
    kReservedUsernames.contains(username.toLowerCase());

/// Full structural + reserved + blocklist check.
bool isValidUsername(String username) {
  final String n = normalizeUsername(username);
  if (!isValidUsernameFormat(n)) return false;
  if (isReservedUsername(n)) return false;
  if (containsBlockedWord(n)) return false;
  return true;
}

/// Short reason for an invalid username, or null when structurally fine.
/// Used by the live status line.
String? usernameInvalidReason(String raw) {
  final String text = normalizeUsername(raw);
  if (text.isEmpty) return 'empty';
  if (text.length < 3) return 'tooShort';
  if (text.length > 20) return 'tooLong';
  if (!RegExp(r'^[a-z]').hasMatch(text)) return 'mustStartWithLetter';
  if (!RegExp(r'^[a-z][a-z0-9._]*$').hasMatch(text)) return 'invalidChars';
  if (text.contains('..') || text.contains('__')) return 'repeatedSeparators';
  if (text.endsWith('.') || text.endsWith('_')) return 'trailingSeparator';
  if (isReservedUsername(text)) return 'reserved';
  if (containsBlockedWord(text)) return 'blocked';
  return null;
}

String _stemFrom(String raw) {
  String value = raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  if (value.isEmpty) value = 'user';
  if (!RegExp(r'^[a-z]').hasMatch(value)) value = 'user$value';
  if (value.length > 15) value = value.substring(0, 15);
  return value;
}

String _clipUsername(String value) {
  String clipped = value.length > 20 ? value.substring(0, 20) : value;
  clipped = clipped.replaceAll(RegExp(r'[._]+$'), '');
  return clipped;
}

/// Deterministic available-looking candidates from the typed name and the
/// display name: base + number, underscore variant, shortened and extended
/// variants. Callers must verify each candidate before showing it.
List<String> suggestUsernames(
  String typed,
  String displayName, {
  DateTime? now,
}) {
  final String primary = normalizeUsername(typed);
  final String fallback = normalizeUsername(displayName);
  final String stem = _stemFrom(primary.isNotEmpty ? primary : fallback);
  final String short = stem.length > 7 ? stem.substring(0, 6) : stem;
  final DateTime clock = now ?? DateTime.now();
  final String twoDigitYear = (clock.year % 100).toString().padLeft(2, '0');
  final String fourDigitYear = clock.year.toString();
  final List<String> rawCandidates = <String>[
    '${stem}_$twoDigitYear',
    '$stem.$twoDigitYear',
    '$stem$fourDigitYear',
    '${short}_$twoDigitYear',
    'the_$stem',
    '${stem}_${twoDigitYear}1',
    '${stem}_real',
    '$short$fourDigitYear',
  ];
  final Set<String> seen = <String>{};
  final List<String> result = <String>[];
  for (final String raw in rawCandidates) {
    final String candidate = normalizeUsername(_clipUsername(raw));
    if (candidate == primary) continue;
    if (!isValidUsername(candidate)) continue;
    if (!RegExp(r'^[a-z][a-z0-9._]*$').hasMatch(candidate)) continue;
    if (candidate.contains('..') || candidate.contains('__')) continue;
    if (candidate.endsWith('.') || candidate.endsWith('_')) continue;
    if (!seen.add(candidate)) continue;
    result.add(candidate);
    if (result.length >= 6) break;
  }
  return result;
}

/// Input formatter logic: convert uppercase to lowercase; drop disallowed chars.
String formatUsernameInput(String input) {
  final StringBuffer out = StringBuffer();
  for (final int cp in input.runes) {
    final String ch = String.fromCharCode(cp);
    if (RegExp(r'[A-Z]').hasMatch(ch)) {
      out.write(ch.toLowerCase());
    } else if (RegExp(r'[a-z0-9._]').hasMatch(ch)) {
      out.write(ch);
    }
    // drop others
  }
  String s = out.toString();
  if (s.length > 20) s = s.substring(0, 20);
  return s;
}
