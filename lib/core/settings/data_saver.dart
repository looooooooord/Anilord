import 'dart:async';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// When the app should behave as if data is expensive.
enum DataSaverMode {
  off,
  mobile,
  always;

  static DataSaverMode fromName(String? name) => values.firstWhere(
    (DataSaverMode mode) => mode.name == name,
    orElse: () => DataSaverMode.off,
  );
}

@immutable
class DataSaverState {
  const DataSaverState({this.mode = DataSaverMode.off, this.onMobile = false});

  final DataSaverMode mode;
  final bool onMobile;

  /// Whether every costly choice is reduced right now.
  bool get active =>
      mode == DataSaverMode.always ||
      (mode == DataSaverMode.mobile && onMobile);

  DataSaverState copyWith({DataSaverMode? mode, bool? onMobile}) =>
      DataSaverState(
        mode: mode ?? this.mode,
        onMobile: onMobile ?? this.onMobile,
      );
}

final dataSaverProvider = NotifierProvider<DataSaverController, DataSaverState>(
  DataSaverController.new,
);

/// Persists the choice and keeps the current connection kind beside it.
///
/// The connection is read once at start-up and again whenever the app comes
/// back; the value is only consulted while the mode is «عند استخدام بيانات
/// الهاتف», so an unknown state simply means the saver stays off.
class DataSaverController extends Notifier<DataSaverState> {
  StreamSubscription<List<ConnectivityResult>>? _watch;

  @override
  DataSaverState build() {
    final DataSaverMode mode = DataSaverMode.fromName(
      ref.read(sharedPreferencesProvider).getString(StorageKeys.dataSaverMode),
    );
    final state = DataSaverState(mode: mode);
    if (mode == DataSaverMode.mobile) {
      unawaited(_listen());
      unawaited(refresh());
    }
    return state;
  }

  Future<void> setMode(DataSaverMode mode) async {
    state = state.copyWith(mode: mode);
    await ref
        .read(sharedPreferencesProvider)
        .setString(StorageKeys.dataSaverMode, mode.name);
    if (mode == DataSaverMode.mobile) {
      unawaited(_listen());
      await refresh();
    } else {
      await _watch?.cancel();
      _watch = null;
    }
  }

  /// Reads the current connection once; called on start-up and on resume.
  Future<void> refresh() async {
    try {
      final List<ConnectivityResult> result = await Connectivity()
          .checkConnectivity();
      final bool mobile = result.contains(ConnectivityResult.mobile);
      if (state.onMobile != mobile) {
        state = state.copyWith(onMobile: mobile);
      }
    } on Object {
      // Without the plugin the saver keeps its last known answer.
    }
  }

  Future<void> _listen() async {
    if (_watch != null) return;
    try {
      _watch = Connectivity().onConnectivityChanged.listen((
        List<ConnectivityResult> result,
      ) {
        final bool mobile = result.contains(ConnectivityResult.mobile);
        if (state.onMobile != mobile) {
          state = state.copyWith(onMobile: mobile);
        }
      });
    } on Object {
      _watch = null;
    }
  }
}

/// The single flag every costly choice reads.
final dataSaverActiveProvider = Provider<bool>(
  (ref) => ref.watch(dataSaverProvider).active,
);
