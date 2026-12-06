import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/utils/preferences.dart';

/// Arabic is Anilord's default language; English is the only alternative.
const Locale defaultLocale = Locale('ar');

final localeControllerProvider = NotifierProvider<LocaleController, Locale>(
  LocaleController.new,
);

/// Owns the active language and persists it across launches.
class LocaleController extends Notifier<Locale> {
  @override
  Locale build() {
    // A surface pumped without storage (widget tests) keeps the default.
    try {
      return _resolve(
        ref.read(sharedPreferencesProvider).getString(StorageKeys.locale),
      );
    } on Object {
      return defaultLocale;
    }
  }

  SharedPreferences? get _preferences {
    try {
      return ref.read(sharedPreferencesProvider);
    } on Object {
      return null;
    }
  }

  Future<void> select(Locale locale) async {
    if (locale == state) return;
    state = locale;
    await _preferences?.setString(StorageKeys.locale, locale.languageCode);
  }

  static Locale _resolve(String? languageCode) {
    for (final Locale locale in AppLocalizations.supportedLocales) {
      if (locale.languageCode == languageCode) return locale;
    }
    return defaultLocale;
  }
}
