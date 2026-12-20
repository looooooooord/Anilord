import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The age the adult catalogue unlocks at.
const int kAdultAge = 18;

/// Every word a source uses for adult work, already normalized.
const Set<String> kAdultWords = <String>{
  'ecchi',
  'hentai',
  'adult',
  'erotica',
  '18',
  'للكبار',
  'ايتشي',
  'هنتاي',
  'اباحي',
};

/// Folds a genre or a title into the one shape the words are compared in:
/// lowercase, no diacritics, no punctuation and no spaces, so `18+`, `+18`
/// and `١٨` in a tag and `إيتشي` / `ايتشي` in another all meet.
String normalizeContentWord(String raw) {
  final StringBuffer out = StringBuffer();
  for (final int code in raw.toLowerCase().runes) {
    // Arabic diacritics carry no meaning for a keyword.
    if (code >= 0x064B && code <= 0x0652) continue;
    switch (code) {
      case 0x0623: // أ
      case 0x0625: // إ
      case 0x0622: // آ
        out.writeCharCode(0x0627);
      case 0x0649: // ى
        out.writeCharCode(0x064A);
      case 0x0629: // ة
        out.writeCharCode(0x0647);
      default:
        final bool isWord =
            (code >= 0x30 && code <= 0x39) || // digits
            (code >= 0x61 && code <= 0x7A) || // a-z
            (code >= 0x0660 && code <= 0x0669) || // ٠-٩
            (code >= 0x0621 && code <= 0x064A); // Arabic letters
        if (isWord) out.writeCharCode(code);
    }
  }
  return out.toString();
}

/// Whether any of these genres or tags marks the work as adult.
bool hasAdultGenre(Iterable<String> genres) {
  for (final String genre in genres) {
    if (kAdultWords.contains(normalizeContentWord(genre))) return true;
  }
  return false;
}

/// Whether the title itself carries an adult word, the only signal left when a
/// source publishes no genres at all.
bool hasAdultTitle(String title) {
  final String normalized = normalizeContentWord(title);
  for (final String word in kAdultWords) {
    // «18» alone is too common in titles to match on its own.
    if (word == '18') continue;
    if (normalized.contains(word)) return true;
  }
  return false;
}

/// The one place that decides what an account may be shown.
///
/// It is pure so every surface can ask the same question and the answers stay
/// testable without a widget: a list filters itself, a details route asks
/// [allows] before it opens.
@immutable
class ContentGate {
  const ContentGate({required this.hidesAdult});

  /// The gate for an account that may see everything.
  static const ContentGate open = ContentGate(hidesAdult: false);

  final bool hidesAdult;

  /// Whether this work must stay hidden for this account.
  bool hides({required List<String> genres, required String title}) {
    if (!hidesAdult) return false;
    if (hasAdultGenre(genres)) return true;
    // Only reach for the title when the source published no genres; a known
    // non-adult genre is trusted over a suspicious title.
    return genres.isEmpty && hasAdultTitle(title);
  }

  bool hidesSummary(AnimeSummary summary) =>
      hides(genres: summary.genres, title: summary.title);

  /// Removes the hidden works, keeping the order of what is left.
  List<AnimeSummary> filter(Iterable<AnimeSummary> items) => <AnimeSummary>[
    for (final AnimeSummary item in items)
      if (!hidesSummary(item)) item,
  ];

  /// Whether a details page may open.
  bool allows({required List<String> genres, required String title}) =>
      !hides(genres: genres, title: title);
}

/// The stored choice: off for everyone until they turn it on.
final adultContentPreferenceProvider =
    NotifierProvider<AdultContentController, bool>(AdultContentController.new);

class AdultContentController extends Notifier<bool> {
  @override
  bool build() =>
      ref.read(sharedPreferencesProvider).getBool(StorageKeys.adultContent) ??
      false;

  Future<void> setEnabled(bool value) async {
    state = value;
    await ref
        .read(sharedPreferencesProvider)
        .setBool(StorageKeys.adultContent, value);
  }
}

/// Whether the account's permanent birth date reaches 18. Guests have no age,
/// so it is false for them too.
final adultUnlockedProvider = Provider<bool>((Ref ref) {
  final AppUser? user = ref.watch(authControllerProvider).asData?.value;
  if (user == null || user.isGuest) return false;
  final DateTime? birthDate = user.birthDate;
  if (birthDate != null) {
    return ageFromBirthDate(birthDate) >= kAdultAge;
  }
  return (user.age ?? 0) >= kAdultAge;
});

/// What the app actually applies. A synced value that says on is ignored for
/// an account that is under 18 or has no age at all.
final adultContentEnabledProvider = Provider<bool>(
  (Ref ref) =>
      ref.watch(adultUnlockedProvider) &&
      ref.watch(adultContentPreferenceProvider),
);

/// The gate every list and every details route asks.
final contentGateProvider = Provider<ContentGate>(
  (Ref ref) => ContentGate(hidesAdult: !ref.watch(adultContentEnabledProvider)),
);
