import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/theme/app_text_styles.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
    await initializeDateFormatting('ar_EG');
    await initializeDateFormatting('en_US');
  });

  group('AppNumbers', () {
    const AppNumbers western = AppNumbers(languageCode: 'ar');
    const AppNumbers eastern = AppNumbers(
      languageCode: 'ar',
      digits: AppDigits.arabicIndic,
    );

    test('prints whole numbers in the chosen digits', () {
      expect(western.integer(1204), '1,204');
      expect(eastern.integer(1204), '١٬٢٠٤');
      expect(western.decimal(8.44), '8.4');
      expect(eastern.decimal(8.44), '٨٫٤');
    });

    test('compact numbers follow the language words and the digits', () {
      expect(western.compact(1200), '1.2\u00a0ألف');
      expect(eastern.compact(3400000), '٣٫٤\u00a0مليون');
      expect(
        const AppNumbers(languageCode: 'en').compact(1200),
        '1.2K',
      );
      expect(
        const AppNumbers(
          languageCode: 'en',
          digits: AppDigits.arabicIndic,
        ).compact(3400000),
        '٣٫٤M',
      );
    });

    test('counts stay exact below a thousand and compact above', () {
      expect(western.count(999), '999');
      expect(western.count(1000), '1\u00a0ألف');
      expect(eastern.count(1500), '١٫٥\u00a0ألف');
    });

    test('percent, duration and clock labels are localized', () {
      expect(western.percent(0.42), '42%');
      expect(eastern.percent(0.42), '٤٢%');
      expect(western.duration(const Duration(hours: 1, seconds: 32)), '01:00:32');
      expect(eastern.duration(const Duration(minutes: 5, seconds: 7)), '٠٥:٠٧');
      expect(western.clock(DateTime(2026, 1, 1, 21, 5)), '21:05');
      expect(eastern.clock(DateTime(2026, 1, 1, 21, 5)), '٢١:٠٥');
    });

    test('dates take the chosen digits', () {
      final String date = eastern.date(DateTime(2026, 12, 6), pattern: 'yMd');
      expect(date.contains(RegExp('[0-9]')), isFalse);
      expect(date, isNotEmpty);
    });

    test('text() localizes digits inside an already-built label', () {
      expect(eastern.text('الحلقة 12 من 24'), 'الحلقة ١٢ من ٢٤');
      expect(western.text('الحلقة ١٢'), 'الحلقة 12');
    });
  });

  test('AppTextStyles.numeric uses the tabular cut', () {
    final style = AppTextStyles.numeric(const TextStyle(fontSize: 14));
    expect(style.fontFamily, 'AnilordNumeric');
    expect(style.fontFeatures, isNotEmpty);
    for (final String weight in <String>[
      'Regular',
      'Medium',
      'SemiBold',
      'Bold',
    ]) {
      expect(
        File('assets/fonts/AnilordNumeric-$weight.ttf').existsSync(),
        isTrue,
        reason: 'the numeric cut is bundled for every weight',
      );
    }
    final String pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec.contains('family: AnilordNumeric'), isTrue);
  });

  test('no screen formats a number outside AppNumbers', () {
    final List<String> offenders = <String>[];
    final List<FileSystemEntity> files = Directory('lib').listSync(
      recursive: true,
      followLinks: false,
    );
    final Set<String> allowed = <String>{
      'lib/core/format/app_numbers.dart',
      // A developer log line and the HLS protocol are not interface text.
      'lib/features/downloads/data/download_service.dart',
      'lib/features/downloads/data/hls_playlist.dart',
    };
    final RegExp banned = RegExp(
      r'toStringAsFixed\(|NumberFormat\.|DateFormat\(',
    );
    for (final FileSystemEntity entity in files) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final String path = entity.path;
      if (path.contains('/l10n/generated/')) continue;
      if (allowed.contains(path)) continue;
      final String source = entity.readAsStringSync();
      if (banned.hasMatch(source)) offenders.add(path);
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'Every visible number and date must go through AppNumbers. '
          'Use appNumbersProvider/appNumbersOf(context).',
    );
  });
}
