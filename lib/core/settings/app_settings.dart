import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/utils/preferences.dart';

/// How the catalogues and the library lay their titles out.
enum AnimeCardLayout { list, grid }

/// How tightly list rows sit. Grid mode keeps its own rhythm.
enum ListDensity {
  comfortable,
  compact;

  static ListDensity fromName(String? name) => values.firstWhere(
    (ListDensity density) => density.name == name,
    orElse: () => ListDensity.comfortable,
  );
}

/// The app-wide text scale offered in the settings.
enum AppTextScale {
  small(0.9),
  normal(1),
  large(1.15);

  const AppTextScale(this.factor);

  final double factor;

  static AppTextScale fromName(String? name) => values.firstWhere(
    (AppTextScale scale) => scale.name == name,
    orElse: () => AppTextScale.normal,
  );
}

@immutable
class AppSettings {
  const AppSettings({
    this.cardLayout = AnimeCardLayout.list,
    this.textScale = AppTextScale.normal,
    this.digits = AppDigits.western,
    this.density = ListDensity.comfortable,
  });

  final AnimeCardLayout cardLayout;
  final AppTextScale textScale;

  /// «الأرقام»: the glyphs every visible number is printed with.
  final AppDigits digits;

  /// «كثافة العرض»: the vertical rhythm of list rows.
  final ListDensity density;

  AppSettings copyWith({
    AnimeCardLayout? cardLayout,
    AppTextScale? textScale,
    AppDigits? digits,
    ListDensity? density,
  }) {
    return AppSettings(
      cardLayout: cardLayout ?? this.cardLayout,
      textScale: textScale ?? this.textScale,
      digits: digits ?? this.digits,
      density: density ?? this.density,
    );
  }
}

final appSettingsProvider =
    NotifierProvider<AppSettingsController, AppSettings>(
      AppSettingsController.new,
    );

/// Owns the layout and type-size choices and persists them across launches.
class AppSettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    // A widget test can pump a surface without wiring storage; the defaults
    // then apply instead of taking the whole screen down.
    final SharedPreferences? preferences = _preferences();
    if (preferences == null) return const AppSettings();
    return AppSettings(
      cardLayout:
          preferences.getString(StorageKeys.cardLayout) ==
              AnimeCardLayout.grid.name
          ? AnimeCardLayout.grid
          : AnimeCardLayout.list,
      textScale: AppTextScale.fromName(
        preferences.getString(StorageKeys.textScale),
      ),
      digits: AppDigits.fromName(preferences.getString(StorageKeys.digits)),
      density: ListDensity.fromName(preferences.getString(StorageKeys.density)),
    );
  }

  SharedPreferences? _preferences() {
    try {
      return ref.read(sharedPreferencesProvider);
    } on Object {
      return null;
    }
  }

  /// Returns every layout/digit choice to its default and clears the keys.
  Future<void> reset() async {
    state = const AppSettings();
    final SharedPreferences? preferences = _preferences();
    if (preferences == null) return;
    await preferences.remove(StorageKeys.cardLayout);
    await preferences.remove(StorageKeys.textScale);
    await preferences.remove(StorageKeys.digits);
    await preferences.remove(StorageKeys.density);
  }

  Future<void> setCardLayout(AnimeCardLayout layout) async {
    if (layout == state.cardLayout) return;
    state = state.copyWith(cardLayout: layout);
    await _preferences()?.setString(StorageKeys.cardLayout, layout.name);
  }

  Future<void> setTextScale(AppTextScale scale) async {
    if (scale == state.textScale) return;
    state = state.copyWith(textScale: scale);
    await _preferences()?.setString(StorageKeys.textScale, scale.name);
  }

  Future<void> setDigits(AppDigits digits) async {
    if (digits == state.digits) return;
    state = state.copyWith(digits: digits);
    await _preferences()?.setString(StorageKeys.digits, digits.name);
  }

  Future<void> setDensity(ListDensity density) async {
    if (density == state.density) return;
    state = state.copyWith(density: density);
    await _preferences()?.setString(StorageKeys.density, density.name);
  }
}
