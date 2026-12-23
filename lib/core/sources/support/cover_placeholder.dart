/// Detects the generic images a source serves instead of a real cover.
///
/// Three signals are tracked per source:
///  * known placeholder URL patterns (a generic "no image" path or file);
///  * the same URL reused by many unrelated titles (a shared placeholder);
///  * a decoded image that is tiny or blank.
///
/// The patterns are documented in the README without naming any source in
/// user-facing text. Everything here is synchronous and safe to call while a
/// card builds: it only reads a small in-memory map.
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

  final Map<String, Set<String>> _titlesByUrl = <String, Set<String>>{};
  final Set<String> _failed = <String>{};
  final Set<String> _tinyOrBlank = <String>{};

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
      final Set<String> titles = _titlesByUrl.putIfAbsent(
        '$sourceId|$clean',
        () => <String>{},
      );
      titles.add(animeKey);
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
    _failed.add(clean);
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
    if (tiny) _tinyOrBlank.add(clean);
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

  /// Clears the learned signals; tests use it between cases.
  void reset() {
    _titlesByUrl.clear();
    _failed.clear();
    _tinyOrBlank.clear();
  }

  String _clean(String? url) => url == null ? '' : url.trim();

  String? _familyOf(String? sourceId) {
    if (sourceId == null) return null;
    if (sourceId.startsWith('cartoon-')) return 'cartoon';
    if (sourceId.startsWith('catalogue')) return 'catalogue';
    return null;
  }
}
