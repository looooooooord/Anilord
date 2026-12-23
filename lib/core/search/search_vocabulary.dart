import 'dart:convert';

import 'package:anilord/core/sources/support/title_normalization.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A small, persistent, LRU-evicted vocabulary of titles seen by the app.
class SearchVocabulary {
  SearchVocabulary(this._prefs, this._profileKey);

  final SharedPreferences _prefs;
  final String _profileKey;
  static const int capacity = 2000;

  final Map<String, String> _entries = <String, String>{};

  String get _storageKey => 'search.vocab.$_profileKey';

  void load() {
    _entries.clear();
    final String? raw = _prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is List) {
        for (final Object? item in decoded) {
          if (item is String && item.trim().isNotEmpty) {
            _entries[foldTitle(item)] = item.trim();
            if (_entries.length >= capacity) break;
          }
        }
      }
    } on Object {
      // Ignore a broken vocabulary.
    }
  }

  void addTitles(Iterable<String> titles) {
    for (final String title in titles) {
      final String trimmed = title.trim();
      if (trimmed.isEmpty) continue;
      final String key = foldTitle(trimmed);
      if (key.isEmpty) continue;
      _entries.remove(key);
      _entries[key] = trimmed;
      while (_entries.length > capacity) {
        _entries.remove(_entries.keys.first);
      }
    }
    _persist();
  }

  String? suggest(String query, {bool hasStrongResults = false}) {
    final String normalized = foldTitle(query);
    if (normalized.length < 3) return null;
    if (hasStrongResults) return null;
    if (_entries.containsKey(normalized)) return null;
    final List<String> tokens = normalized.split(' ');
    if (tokens.length == 1 && tokens.first.length < 4) return null;

    double best = 0;
    String? bestTitle;
    for (final MapEntry<String, String> entry in _entries.entries) {
      final double score = titleSimilarity(normalized, entry.key);
      if (score > best) {
        best = score;
        bestTitle = entry.value;
      }
    }
    if (bestTitle == null) return null;
    if (best < 0.72 || best > 0.96) return null;
    return bestTitle;
  }

  Future<void> _persist() async {
    try {
      await _prefs.setString(
        _storageKey,
        jsonEncode(_entries.values.toList(growable: false)),
      );
    } on Object {
      // Persistence is best-effort.
    }
  }
}
