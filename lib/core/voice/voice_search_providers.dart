import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/voice/voice_search_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The speech engine used by the voice search sheet. Tests replace it.
final voiceEngineProvider = Provider<VoiceEngine>((Ref ref) {
  return SpeechToTextEngine();
});

/// The recognition locales installed on this device.
///
/// The lookup asks for no permission, so the search field can decide whether to
/// show a microphone as soon as it is built. An empty list means the device has
/// no recognition service: the microphone is then never shown.
final voiceLocalesProvider = FutureProvider<List<VoiceLocale>>((Ref ref) async {
  final VoiceEngine engine = ref.watch(voiceEngineProvider);
  return engine.locales();
});

/// The language chosen for voice search, as a locale identifier.
///
/// `null` means «لغة التطبيق»: follow the app language. The choice is a
/// device-level setting, never synced.
final voiceLocalePreferenceProvider =
    NotifierProvider<VoiceLocalePreference, String?>(VoiceLocalePreference.new);

class VoiceLocalePreference extends Notifier<String?> {
  @override
  String? build() {
    try {
      return ref
          .read(sharedPreferencesProvider)
          .getString(StorageKeys.voiceLocale);
    } on Object {
      return null;
    }
  }

  Future<void> select(String? localeId) async {
    if (localeId == state) return;
    state = localeId;
    try {
      if (localeId == null) {
        await ref
            .read(sharedPreferencesProvider)
            .remove(StorageKeys.voiceLocale);
      } else {
        await ref
            .read(sharedPreferencesProvider)
            .setString(StorageKeys.voiceLocale, localeId);
      }
    } on Object {
      // The choice stays in memory when storage is unavailable.
    }
  }
}

/// The short list of languages offered as one-tap chips: the app language,
/// Arabic, English and Japanese when the device has them, each represented by
/// its best installed variant.
List<VoiceLocale> sensibleVoiceLocales(
  List<VoiceLocale> all, {
  required String appLanguageCode,
}) {
  int rank(VoiceLocale locale) {
    if (locale.languageCode == appLanguageCode) return 0;
    return switch (locale.languageCode) {
      'ar' => 1,
      'en' => 2,
      'ja' => 3,
      _ => 9,
    };
  }

  final List<VoiceLocale> ordered = <VoiceLocale>[...all]
    ..sort((VoiceLocale a, VoiceLocale b) {
      final int byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) return byRank;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  final Set<String> seen = <String>{};
  return <VoiceLocale>[
    for (final VoiceLocale locale in ordered)
      // Only the app language, Arabic, English and Japanese are offered as
      // one-tap chips; everything installed stays behind «المزيد».
      if (locale.languageCode != appLanguageCode &&
          rank(locale) < 9 &&
          seen.add(locale.languageCode))
        locale,
  ];
}

/// The locale a session starts with.
///
/// The saved choice wins while it is still installed; otherwise the app
/// language's installed variant is used, and any installed locale is the last
/// resort so the sheet still works after a language is removed from the device.
VoiceLocale? resolveVoiceLocale({
  required List<VoiceLocale> locales,
  required String? preferredId,
  required String appLanguageCode,
  String? deviceLocaleId,
}) {
  if (locales.isEmpty) return null;

  VoiceLocale? matchLanguage(String languageCode) {
    final List<VoiceLocale> same = <VoiceLocale>[
      for (final VoiceLocale locale in locales)
        if (locale.languageCode == languageCode) locale,
    ];
    if (same.isEmpty) return null;
    // Prefer the device's own variant, then the first installed one.
    if (deviceLocaleId != null) {
      for (final VoiceLocale locale in same) {
        if (locale.id.toLowerCase() == deviceLocaleId.toLowerCase()) {
          return locale;
        }
        if (locale.id.toLowerCase().replaceAll('-', '_') ==
            deviceLocaleId.toLowerCase().replaceAll('-', '_')) {
          return locale;
        }
      }
    }
    same.sort((VoiceLocale a, VoiceLocale b) => a.id.compareTo(b.id));
    return same.first;
  }

  if (preferredId != null) {
    for (final VoiceLocale locale in locales) {
      if (locale.id.toLowerCase() == preferredId.toLowerCase()) return locale;
    }
    final String preferredLanguage = preferredId
        .split(RegExp('[-_]'))
        .first
        .toLowerCase();
    final VoiceLocale? fallback = matchLanguage(preferredLanguage);
    if (fallback != null) return fallback;
  }
  return matchLanguage(appLanguageCode) ?? locales.first;
}
