import 'package:anilord/core/voice/voice_search_providers.dart';
import 'package:anilord/core/voice/voice_search_service.dart';
import 'package:anilord/core/voice/voice_search_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

const List<VoiceLocale> _installed = <VoiceLocale>[
  VoiceLocale(id: 'ar_EG', name: 'العربية (مصر)'),
  VoiceLocale(id: 'ar_SA', name: 'العربية (السعودية)'),
  VoiceLocale(id: 'de_DE', name: 'Deutsch (Deutschland)'),
  VoiceLocale(id: 'en_GB', name: 'English (United Kingdom)'),
  VoiceLocale(id: 'en_US', name: 'English (United States)'),
  VoiceLocale(id: 'ja_JP', name: '日本語 (日本)'),
];

void main() {
  test('the short list keeps the sensible languages, one per language', () {
    final List<VoiceLocale> short = sensibleVoiceLocales(
      _installed,
      appLanguageCode: 'ar',
    );
    expect(short.map((VoiceLocale l) => l.languageCode), <String>['en', 'ja']);
    expect(short.first.id, 'en_GB');
  });

  test('the app language keeps its own default chip, not a second one', () {
    final List<VoiceLocale> short = sensibleVoiceLocales(
      _installed,
      appLanguageCode: 'de',
    );
    // «لغة التطبيق» is the default chip; the list names the other sensible
    // languages, and no language appears twice.
    expect(short.map((VoiceLocale l) => l.languageCode), isNot(contains('de')));
    expect(short.map((VoiceLocale l) => l.languageCode), contains('ar'));
    expect(
      short.map((VoiceLocale l) => l.languageCode).toSet().length,
      short.length,
    );
  });

  test('the saved choice wins while it is still installed', () {
    final VoiceLocale? locale = resolveVoiceLocale(
      locales: _installed,
      preferredId: 'ja_JP',
      appLanguageCode: 'ar',
    );
    expect(locale?.id, 'ja_JP');
  });

  test(
    'a saved language without its exact variant falls back to the language',
    () {
      final VoiceLocale? locale = resolveVoiceLocale(
        locales: _installed,
        preferredId: 'ja-JP-u-ca-japanese',
        appLanguageCode: 'ar',
      );
      expect(locale?.id, 'ja_JP');
    },
  );

  test('an Arabic app prefers the installed device variant', () {
    final VoiceLocale? locale = resolveVoiceLocale(
      locales: _installed,
      preferredId: null,
      appLanguageCode: 'ar',
      deviceLocaleId: 'ar_SA',
    );
    expect(locale?.id, 'ar_SA');
  });

  test(
    'a gone language falls back to the app language, then to any locale',
    () {
      expect(
        resolveVoiceLocale(
          locales: _installed,
          preferredId: 'fr_FR',
          appLanguageCode: 'ar',
        )?.languageCode,
        'ar',
      );
      expect(
        resolveVoiceLocale(
          locales: _installed,
          preferredId: 'fr_FR',
          appLanguageCode: 'fr',
        ),
        isNotNull,
      );
      expect(
        resolveVoiceLocale(
          locales: const <VoiceLocale>[],
          preferredId: null,
          appLanguageCode: 'ar',
        ),
        isNull,
      );
    },
  );

  test(
    'Arabic transcripts use the shared normalisation, others pass as is',
    () {
      const VoiceLocale arabic = VoiceLocale(id: 'ar_SA', name: 'ar');
      const VoiceLocale english = VoiceLocale(id: 'en_US', name: 'en');
      expect(normalizeVoiceTranscript('  أحلامُ  ', arabic), 'احلام');
      expect(normalizeVoiceTranscript('  Naruto  ', english), 'Naruto');
      expect(normalizeVoiceTranscript('   ', english), '');
    },
  );

  test('engine errors map to the sheet vocabulary', () {
    expect(
      mapSpeechError('error_permission').kind,
      VoiceErrorKind.permissionDenied,
    );
    expect(mapSpeechError('error_network').kind, VoiceErrorKind.noConnection);
    expect(mapSpeechError('error_no_match').kind, VoiceErrorKind.noSpeech);
    expect(mapSpeechError('error_busy').kind, VoiceErrorKind.busy);
    expect(
      mapSpeechError('error_language_not_supported').kind,
      VoiceErrorKind.unavailable,
    );
    expect(mapSpeechError('error_unknown (7)').kind, VoiceErrorKind.other);
  });

  test('sound levels are mapped into 0..1', () {
    expect(normalizeVoiceLevel(-2), 0);
    expect(normalizeVoiceLevel(10), 1);
    expect(normalizeVoiceLevel(4), closeTo(0.5, 0.001));
  });
}
