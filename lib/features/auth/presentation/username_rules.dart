/// Pure username rules shared by registration, Google completion and profile
/// edit. No Flutter/UI dependencies so they can be unit-tested directly.
library;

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
const Duration kUsernameChangeCooldown = Duration(days: 7);

/// One display-name change per this window.
const Duration kDisplayNameChangeCooldown = Duration(hours: 24);

/// The first moment another display name can be chosen, or null when one can.
DateTime? displayNameChangeAllowedAt(DateTime? changedAt, {DateTime? now}) {
  if (changedAt == null) return null;
  final DateTime next = changedAt.add(kDisplayNameChangeCooldown);
  return next.isAfter(now ?? DateTime.now()) ? next : null;
}

/// The first moment another handle can be chosen, or null when one can be.
DateTime? usernameChangeAllowedAt(DateTime? changedAt, {DateTime? now}) {
  if (changedAt == null) return null;
  final DateTime next = changedAt.add(kUsernameChangeCooldown);
  return next.isAfter(now ?? DateTime.now()) ? next : null;
}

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
  return date.isAfter(today) ? DateTime(today.year - age - 1, today.month, today.day) : date;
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

/// Generates 3–5 available-looking suggestion candidates from the typed name
/// and the display name. Callers must verify availability before showing.
List<String> suggestUsernames(String typed, String displayName) {
  final String base = normalizeUsername(typed.isNotEmpty ? typed : displayName);
  final String seed = base.isEmpty
      ? 'user'
      : base.replaceAll(RegExp(r'[^a-z0-9]'), '');
  final String safe = seed.isEmpty ? 'user' : seed;
  final String trimmed = safe.length > 12 ? safe.substring(0, 12) : safe;
  final int year = DateTime.now().year % 100;
      final List<String> candidates = <String>[
    '${trimmed}_$year',
    '$trimmed.$year',
    '$trimmed${year + 1}',
    '${trimmed}_official'.replaceAll('official', 'me'),
    'the_$trimmed',
  ];
  // Deduplicate, trim to length, filter invalid, keep up to 5.
  final Set<String> seen = <String>{};
  final List<String> result = <String>[];
  for (final String c in candidates) {
    final String n = normalizeUsername(c);
    if (n.length < 3 || n.length > 20) continue;
    if (!isValidUsernameFormat(n)) continue;
    if (isReservedUsername(n)) continue;
    if (seen.contains(n)) continue;
    seen.add(n);
    result.add(n);
    if (result.length >= 5) break;
  }
  // Ensure at least 3.
  int i = 0;
  while (result.length < 3) {
    i++;
    final String cand = '$trimmed$i';
    final String n = normalizeUsername(cand);
    if (n.length >= 3 && n.length <= 20 && isValidUsernameFormat(n) && !isReservedUsername(n) && !seen.contains(n)) {
      seen.add(n);
      result.add(n);
    }
    if (i > 20) break;
  }
  return result.take(5).toList(growable: false);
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