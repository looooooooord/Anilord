import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/system/night_mode.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The three appearances Anilord supports. The true black canvas is a separate
/// switch that only applies on top of the dark palette.
enum AppThemeMode { system, light, dark }

extension AppThemeModeX on AppThemeMode {
  /// The Material switch used to choose between the light and dark palettes.
  ThemeMode get themeMode => switch (this) {
    AppThemeMode.system => ThemeMode.system,
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.dark => ThemeMode.dark,
  };

  static AppThemeMode fromName(String? name) {
    // «black» was the earlier combined dark+AMOLED choice; it now means the
    // dark appearance with the black canvas switched on.
    if (name == 'black') return AppThemeMode.dark;
    return AppThemeMode.values.firstWhere(
      (mode) => mode.name == name,
      orElse: () => AppThemeMode.system,
    );
  }
}

final themeControllerProvider = NotifierProvider<ThemeController, AppThemeMode>(
  ThemeController.new,
);

/// Owns the active appearance and persists it across launches.
class ThemeController extends Notifier<AppThemeMode> {
  @override
  AppThemeMode build() {
    final String? stored = ref
        .read(sharedPreferencesProvider)
        .getString(StorageKeys.themeMode);
    return AppThemeModeX.fromName(stored);
  }

  Future<void> select(AppThemeMode mode) async {
    if (mode == state) return;
    state = mode;
    await ref
        .read(sharedPreferencesProvider)
        .setString(StorageKeys.themeMode, mode.name);
    await syncNativeNightMode(mode.name);
  }
}

final amoledModeProvider = NotifierProvider<AmoledModeController, bool>(
  AmoledModeController.new,
);

/// Whether the dark palette uses a true black canvas, for AMOLED screens.
class AmoledModeController extends Notifier<bool> {
  @override
  bool build() {
    final SharedPreferences preferences = ref.read(sharedPreferencesProvider);
    final bool? stored = preferences.getBool(StorageKeys.amoledBlack);
    if (stored != null) return stored;
    // Legacy sessions stored the black canvas as a theme name.
    return preferences.getString(StorageKeys.themeMode) == 'black';
  }

  Future<void> setEnabled(bool enabled) async {
    if (enabled == state) return;
    state = enabled;
    await ref
        .read(sharedPreferencesProvider)
        .setBool(StorageKeys.amoledBlack, enabled);
  }
}
