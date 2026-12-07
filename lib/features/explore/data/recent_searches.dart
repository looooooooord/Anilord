import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/privacy/domain/incognito.dart';

/// The last queries the user submitted, newest first, capped at ten.
class RecentSearchesController extends Notifier<List<String>> {
  static const int _limit = 10;

  @override
  List<String> build() => _read();

  List<String> _read() {
    final List<String>? stored = ref
        .read(sharedPreferencesProvider)
        .getStringList(StorageKeys.recentSearches);
    return List<String>.unmodifiable(
      (stored ?? const <String>[])
          .where((String value) => value.trim().isNotEmpty)
          .take(_limit),
    );
  }

  Future<void> _write(List<String> values) async {
    state = List<String>.unmodifiable(values);
    final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
    await prefs.setStringList(StorageKeys.recentSearches, values);
  }

  /// Saves a submitted query; a duplicate moves to the top.
  Future<void> record(String raw) async {
    final String query = raw.trim();
    if (query.isEmpty || HistoryRecorder.blocked()) return;
    final List<String> next = <String>[
      query,
      for (final String item in state)
        if (item.toLowerCase() != query.toLowerCase()) item,
    ].take(_limit).toList(growable: false);
    await _write(next);
  }

  Future<void> remove(String query) async {
    await _write(<String>[
      for (final String item in state)
        if (item != query) item,
    ]);
  }

  Future<void> clear() async {
    await _write(const <String>[]);
  }

  /// Puts the list back exactly as it was, for the «تراجع» toast.
  Future<void> restore(List<String> values) => _write(values);

  /// Everything stored right now, for a clear that can be undone.
  List<String> get snapshot => state;
}

final recentSearchesProvider =
    NotifierProvider<RecentSearchesController, List<String>>(
  RecentSearchesController.new,
);
