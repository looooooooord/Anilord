/// Episode numbers as a person types them.
library;

const int _arabicIndicZero = 0x0660;
const int _arabicIndicNine = 0x0669;
const int _extendedArabicZero = 0x06F0;
const int _extendedArabicNine = 0x06F9;

/// Reads [raw] as an episode number, taking both Arabic-Indic digit sets
/// (٠١٢… and ۰۱۲…) as their Latin values and ignoring spaces and dashes.
/// Returns null when [raw] holds anything else.
int? parseEpisodeNumber(String raw) {
  final StringBuffer digits = StringBuffer();
  for (final int code in raw.runes) {
    if (code >= 0x30 && code <= 0x39) {
      digits.writeCharCode(code);
    } else if (code >= _arabicIndicZero && code <= _arabicIndicNine) {
      digits.writeCharCode(0x30 + code - _arabicIndicZero);
    } else if (code >= _extendedArabicZero && code <= _extendedArabicNine) {
      digits.writeCharCode(0x30 + code - _extendedArabicZero);
    } else if (code == 0x20 || code == 0x2D || code == 0x0640) {
      continue;
    } else {
      return null;
    }
  }
  if (digits.isEmpty || digits.length > 6) return null;
  return int.tryParse(digits.toString());
}
