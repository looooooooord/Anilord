import 'dart:async';
import 'dart:collection';

import 'package:shared_preferences/shared_preferences.dart';

/// Detects the generic images a source serves instead of a real cover.
///
/// Three signals are tracked per source:
///  * known placeholder URL patterns (a generic "no image" path or file);
///  * the same URL reused by many unrelated titles (a shared placeholder);
///  * a decoded image that is tiny or blank.
///
/// The patterns are documented in the README without naming any source in
/// user-facing text. Everything here is synchronous and safe to call while a
/// card builds: it only reads a small, bounded in-memory map.
///
/// Every learned set is bounded: the oldest entries are evicted first, so a
/// long session cannot grow this structure without limit. Only the failed
/// URLs are kept across sessions, capped, and all of it is cleared on sign-out
/// or a cache clear.
class CoverPlaceholderDetector {
  CoverPlaceholderDetector._();

  static final CoverPlaceholderDetector instance = CoverPlaceholderDetector._();

  /// URL fragments that never point at a real cover, per source id. The key
  /// `*` applies to every source.
  static const Map<String, List<String>> knownPatterns = <String, List<String>>{
    '*': <String>[
      'placeholder',
      'no-image',
      'no_image',
      'noimage',
      'no-cover',
      'no_cover',
      'nocover',
      'default-cover',
      'default_cover',
      'defaultcover',
      'default.jpg',
      'default.png',
      'blank.',
      'blank-',
      'dummy',
      'transparent.',
      '1x1.',
      'pixel.gif',
      'spacer.',
      '/404.',
      'not-found.',
      'notfound.',
      'unavailable.',
    ],
    // A catalogue that publishes episode stills on its image host.
    'catalogue': <String>[
      'episode-placeholder',
      'no_episode',
      'noepisode',
      'default-episode',
    ],
    // Cartoon catalogues that reuse one shared thumbnail for every episode.
    'cartoon': <String>[
      'thumbnails/default',
      'thumbnails/blank',
      'thumbnails/no-thumb',
      'thumbnails/nothumb',
    ],
  };

  /// How many distinct titles must share one URL before it counts as a generic
  /// placeholder served in place of real artwork.
  static const int repeatedThreshold = 4;

  /// Size caps for every learned collection.
  static const int maxFailedUrls = 512;
  static const int maxTinyOrBlankUrls = 256;
  static const int maxTrackedUrls = 256;
  static const int maxTitlesPerUrl = 32;
  static const int persistedFailedLimit = 200;

  /// SharedPreferences key for the persisted failed-URL list (internal, never
  /// shown and never synced as a setting).
  static const String failedPreferenceKey = 'diagnostics.coverFailed.v1';

  // LinkedHashMaps are in access order: the oldest entry is first.
  final LinkedHashMap<String, LinkedHashSet<String>> _titlesByUrl =
      LinkedHashMap<String, LinkedHashSet<String>>();
  final LinkedHashSet<String> _failed = LinkedHashSet<String>();
  final LinkedHashSet<String> _tinyOrBlank = LinkedHashSet<String>();
  SharedPreferences? _preferences;
  Timer? _persistTimer;

  /// Binds the preference store and loads the small persisted failed list.
  void bind(SharedPreferences preferences) {
    _preferences = preferences;
    try {
      final List<String>? stored = preferences.getStringList(
        failedPreferenceKey,
      );
      if (stored == null) return;
      for (final String url in stored.take(persistedFailedLimit)) {
        if (url.isEmpty) continue;
        _failed.add(url);
      }
      _trimFailed();
    } on Object {
      // A broken list is ignored; the session still learns fresh failures.
    }
  }

  /// True when [url] is empty or matches a known placeholder pattern for
  /// [sourceId].
  bool isPlaceholder(String? url, {String? sourceId, String? animeKey}) {
    final String clean = _clean(url);
    if (clean.isEmpty) return true;
    final String lower = clean.toLowerCase();
    for (final String pattern in knownPatterns['*']!) {
      if (lower.contains(pattern)) return true;
    }
    final String? family = _familyOf(sourceId);
    if (family != null) {
      for (final String pattern in knownPatterns[family]!) {
        if (lower.contains(pattern)) return true;
      }
    }
    return false;
  }

  /// Records that [url] was seen on a title. Returns true when the URL is now
  /// known to be a generic placeholder shared across unrelated titles.
  bool register(String? url, {String? sourceId, String? animeKey}) {
    final String clean = _clean(url);
    if (clean.isEmpty) return true;
    if (animeKey != null && animeKey.isNotEmpty) {
      final String key = '$sourceId|$clean';
      LinkedHashSet<String>? titles = _titlesByUrl.remove(key);
      titles ??= LinkedHashSet<String>();
      titles.add(animeKey);
      while (titles.length > maxTitlesPerUrl) {
        titles.remove(titles.first);
      }
      _titlesByUrl[key] = titles;
      while (_titlesByUrl.length > maxTrackedUrls) {
        _titlesByUrl.remove(_titlesByUrl.keys.first);
      }
      if (titles.length >= repeatedThreshold) return true;
    }
    return isPlaceholder(clean, sourceId: sourceId);
  }

  /// True when a previous load of [url] failed (404, decode error, retries).
  bool hasFailed(String? url) => _failed.contains(_clean(url));

  /// Marks [url] as a URL that failed to load. Returns true when it is now
  /// treated as missing.
  bool markFailed(String? url) {
    final String clean = _clean(url);
    if (clean.isEmpty) return true;
    if (_failed.remove(clean)) {
      _failed.add(clean);
    } else {
      _failed.add(clean);
      _trimFailed();
      _schedulePersist();
    }
    return true;
  }

  /// Records decoded dimensions; an image under [tinyDimension] pixels in
  /// either direction, or with zero area, is not a usable cover.
  bool registerDecodedSize(
    String? url, {
    required int width,
    required int height,
    int tinyDimension = 40,
  }) {
    final String clean = _clean(url);
    if (clean.isEmpty) return true;
    final bool tiny =
        width <= 0 ||
        height <= 0 ||
        width < tinyDimension ||
        height < tinyDimension;
    if (tiny) {
      if (_tinyOrBlank.remove(clean)) {
        _tinyOrBlank.add(clean);
      } else {
        _tinyOrBlank.add(clean);
        while (_tinyOrBlank.length > maxTinyOrBlankUrls) {
          _tinyOrBlank.remove(_tinyOrBlank.first);
        }
      }
    }
    return tiny;
  }

  /// True when [url] is known to be a placeholder by any signal.
  bool isKnownBad(String? url, {String? sourceId, String? animeKey}) {
    final String clean = _clean(url);
    if (clean.isEmpty) return true;
    if (_failed.contains(clean) || _tinyOrBlank.contains(clean)) return true;
    if (isPlaceholder(clean, sourceId: sourceId, animeKey: animeKey)) {
      return true;
    }
    final Set<String>? titles = _titlesByUrl['$sourceId|$clean'];
    return titles != null && titles.length >= repeatedThreshold;
  }

  /// Clears the learned signals and the persisted failed list. Called on
  /// sign-out, account change, cache clear and between tests.
  void reset() {
    _persistTimer?.cancel();
    _persistTimer = null;
    _titlesByUrl.clear();
    _failed.clear();
    _tinyOrBlank.clear();
    final SharedPreferences? preferences = _preferences;
    if (preferences != null) {
      unawaited(
        preferences.remove(failedPreferenceKey).catchError((Object _) => false),
      );
    }
  }

  void _trimFailed() {
    while (_failed.length > maxFailedUrls) {
      _failed.remove(_failed.first);
    }
  }

  void _schedulePersist() {
    if (_preferences == null) return;
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(seconds: 2), () {
      _persistTimer = null;
      final SharedPreferences? preferences = _preferences;
      if (preferences == null) return;
      final List<String> keep = _failed
          .toList(growable: false)
          .reversed
          .take(persistedFailedLimit)
          .toList(growable: false)
          .reversed
          .toList(growable: false);
      unawaited(
        preferences
            .setStringList(failedPreferenceKey, keep)
            .catchError((Object _) => false),
      );
    });
  }

  /// Current collection sizes for the hidden diagnostics log.
  Map<String, int> get sizes => <String, int>{
    'failed': _failed.length,
    'tinyOrBlank': _tinyOrBlank.length,
    'trackedUrls': _titlesByUrl.length,
  };

  String _clean(String? url) => url == null ? '' : url.trim();

  String? _familyOf(String? sourceId) {
    if (sourceId == null) return null;
    if (sourceId.startsWith('cartoon-')) return 'cartoon';
    if (sourceId.startsWith('catalogue')) return 'catalogue';
    return null;
  }
}
