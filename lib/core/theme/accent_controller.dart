import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/theme/accent_theme.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final accentThemeProvider =
    NotifierProvider<AccentThemeController, AccentTheme>(
  AccentThemeController.new,
);

class AccentThemeController extends Notifier<AccentTheme> {
  @override
  AccentTheme build() {
    final String? stored = _preferences()?.getString(StorageKeys.accentTheme);
    return AccentCatalog.byId(stored);
  }

  SharedPreferences? _preferences() {
    try {
      return ref.read(sharedPreferencesProvider);
    } on Object {
      return null;
    }
  }

  Future<void> select(AccentTheme theme) async {
    if (theme.id == state.id) return;
    state = theme;
    await _preferences()?.setString(StorageKeys.accentTheme, theme.id);
  }
}
