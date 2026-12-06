import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/settings/app_settings.dart';

/// The digits Anilord shows. Text inputs, verification codes and PIN entries
/// are never converted; only the numbers the interface prints.
enum AppDigits {
  western,
  arabicIndic;

  static AppDigits fromName(String? name) => values.firstWhere(
    (AppDigits digits) => digits.name == name,
    orElse: () => AppDigits.western,
  );
}

/// The one formatter every visible number goes through.
///
/// It owns both dimensions independently: the language decides the words of a
/// compact number («ألف», «K»), the digits option decides the glyphs. Grouping
/// separators follow the digits, so a Western number in the Arabic interface
/// still reads `1,234.5` and an Arabic-Indic one reads `١٬٢٣٤٫٥`.
@immutable
class AppNumbers {
  const AppNumbers({required this.languageCode, this.digits = AppDigits.western});

  final String languageCode;
  final AppDigits digits;

  /// Builds the formatter from the two persisted choices, for code that runs
  /// outside a widget tree (notification builders, share texts).
  factory AppNumbers.fromPreferences(SharedPreferences preferences) {
    final String? language = preferences.getString(StorageKeys.locale);
    return AppNumbers(
      languageCode: language == 'en' ? 'en' : 'ar',
      digits: AppDigits.fromName(preferences.getString(StorageKeys.digits)),
    );
  }

  bool get _eastern => digits == AppDigits.arabicIndic;

  String get _digitLocale => _eastern ? 'ar' : 'en';

  static const String _westernDigits = '0123456789';
  static const String _arabicDigits = '٠١٢٣٤٥٦٧٨٩';

  /// Renders an already-built label with the chosen digits: plural templates,
  /// percentages and share texts all pass through here.
  String text(String value) {
    if (_eastern) {
      return value
          .replaceAllMapped(
            RegExp('[0-9]'),
            (Match match) => _arabicDigits[int.parse(match[0]!)],
          )
          .replaceAll(',', '٬')
          .replaceAll('.', '٫');
    }
    final StringBuffer buffer = StringBuffer();
    for (final int rune in value.runes) {
      final int index = _arabicDigits.runes.toList().indexOf(rune);
      buffer.write(index < 0 ? String.fromCharCode(rune) : _westernDigits[index]);
    }
    return buffer
        .toString()
        .replaceAll('٬', ',')
        .replaceAll('٫', '.');
  }

  /// A whole number with grouping, e.g. `1,204` or `١٬٢٠٤`.
  String integer(num value) => text(
    NumberFormat.decimalPattern(_digitLocale).format(value.round()),
  );

  /// A fixed-decimal number, e.g. a rating `8.4` or another `٨٫٤`.
  String decimal(num value, {int fractionDigits = 1}) => text(
    NumberFormat.decimalPatternDigits(
      locale: _digitLocale,
      decimalDigits: fractionDigits,
    ).format(value),
  );

  /// `1.2K` / `3.4M` in English, `1.2 ألف` / `3.4 مليون` in Arabic — always
  /// with the digits option applied.
  String compact(num value) => text(
    NumberFormat.compact(locale: languageCode == 'en' ? 'en' : 'ar')
        .format(value),
  );

  /// A count: exact under 1000, compact from there up.
  String count(num value) =>
      value.abs() >= 1000 ? compact(value) : integer(value);

  /// `42%` / `٤٢٪` from a 0–1 fraction.
  String percent(double fraction, {int fractionDigits = 0}) =>
      '${decimal(fraction * 100, fractionDigits: fractionDigits)}%';

  /// A clock label in the language's 24-hour convention.
  String clock(DateTime time) =>
      text(DateFormat.Hm(languageCode == 'en' ? 'en' : 'ar').format(time));

  /// A localized date; the digits follow the same option.
  String date(DateTime date, {String pattern = 'yMMMd'}) => text(
    DateFormat(pattern, languageCode == 'en' ? 'en' : 'ar').format(date),
  );

  /// `1:05:32`, or `05:32` under an hour, with the chosen digits and no
  /// grouping in the seconds. Padding happens on ASCII, then the digits map.
  String duration(Duration duration) {
    final Duration safe = duration.isNegative ? Duration.zero : duration;
    final String hours = safe.inHours.toString().padLeft(2, '0');
    final String minutes = (safe.inMinutes % 60).toString().padLeft(2, '0');
    final String seconds = (safe.inSeconds % 60).toString().padLeft(2, '0');
    // Pad before mapping: an Arabic-Indic digit is still one code unit here.
    return text(
      safe.inHours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds',
    );
  }

  /// `12.5 MB/s` style labels: the value is formatted, the unit is the
  /// caller's localized word.
  String withUnit(num value, String unit, {int fractionDigits = 1}) =>
      '${decimal(value, fractionDigits: fractionDigits)} $unit';
}

/// The live formatter for the current language and digits option. Every
/// screen watches this, so switching applies at once.
final appNumbersProvider = Provider<AppNumbers>((Ref ref) {
  final AppSettings settings = ref.watch(appSettingsProvider);
  final Locale locale = ref.watch(localeControllerProvider);
  return AppNumbers(
    languageCode: locale.languageCode,
    digits: settings.digits,
  );
});

/// The formatter for callers that only hold a [BuildContext].
AppNumbers appNumbersOf(BuildContext context) {
  try {
    return ProviderScope.containerOf(
      context,
      listen: false,
    ).read(appNumbersProvider);
  } on Object {
    // A widget rendered outside the app scope (an isolated widget test) still
    // formats correctly: it falls back to the current locale's default digits.
    return AppNumbers(
      languageCode: Localizations.maybeLocaleOf(context)?.languageCode ?? 'ar',
    );
  }
}
