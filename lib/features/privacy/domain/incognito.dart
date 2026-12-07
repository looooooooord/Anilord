import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/utils/preferences.dart';

/// The one switch every history writer reads.
///
/// It is a plain static so a repository that has no `Ref` — a Hive box opened
/// in `main`, a background worker — can ask it without a widget tree. The
/// controller is the only thing that writes it, and it mirrors the stored
/// preference, so the answer is the same everywhere in the process.
abstract final class IncognitoGate {
  static bool _active = false;

  static bool get isActive => _active;

  /// Called once by the controller, and by the tests.
  static void setActive(bool value) => _active = value;
}

/// Runs a history write only when incognito is off. Everything that records
/// something about watching goes through here, so there is one gate and no
/// scattered conditions.
abstract final class HistoryRecorder {
  static bool get recording => !IncognitoGate.isActive;

  /// Returns null when the write was suppressed.
  static Future<T?> guard<T>(Future<T> Function() write) async {
    if (!recording) return null;
    return write();
  }

  /// For a synchronous write that must not happen at all.
  static bool blocked() => !recording;
}

/// Device-level, never synced: turning it off on one phone leaves the other
/// alone.
class IncognitoController extends Notifier<bool> {
  @override
  bool build() {
    final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
    final bool active = prefs.getBool(StorageKeys.incognito) ?? false;
    IncognitoGate.setActive(active);
    return active;
  }

  Future<void> set(bool value) async {
    state = value;
    IncognitoGate.setActive(value);
    await ref
        .read(sharedPreferencesProvider)
        .setBool(StorageKeys.incognito, value);
  }

  Future<void> toggle() => set(!state);
}

final incognitoProvider = NotifierProvider<IncognitoController, bool>(
  IncognitoController.new,
);
