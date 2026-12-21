/// The status of a title, normalised from every source's own wording.
enum AnimeStatus {
  ongoing,
  completed,
  upcoming,
  paused,
  unknown;

  /// Maps a raw label — Arabic or English, as published by a source.
  static AnimeStatus fromRaw(String? raw) {
    if (raw == null) return AnimeStatus.unknown;
    final value = raw.toLowerCase().trim();
    if (value.isEmpty) return AnimeStatus.unknown;
    // «غير مكتمل» contains «مكتمل», so the unfinished wording is read first.
    if (value.contains('غير مكتمل') || value.contains('not complete')) {
      return AnimeStatus.ongoing;
    }
    if (value.contains('مكتمل') ||
        value.contains('complete') ||
        value.contains('finished') ||
        value.contains('ended')) {
      return AnimeStatus.completed;
    }
    if (value.contains('مستمر') ||
        value.contains('حالي') ||
        value.contains('ongoing') ||
        value.contains('airing') ||
        value.contains('releasing')) {
      return AnimeStatus.ongoing;
    }
    if (value.contains('قادم') ||
        value.contains('قريب') ||
        value.contains('upcoming') ||
        value.contains('not yet') ||
        value.contains('unaired')) {
      return AnimeStatus.upcoming;
    }
    if (value.contains('متوقف') ||
        value.contains('paused') ||
        value.contains('hiatus') ||
        value.contains('stopped')) {
      return AnimeStatus.paused;
    }
    return AnimeStatus.unknown;
  }

  String? toJson() => name;

  static AnimeStatus fromJson(Object? value) => values.firstWhere(
    (status) => status.name == value,
    orElse: () => AnimeStatus.unknown,
  );
}

/// The kind of a title, normalised from every source's own wording.
enum AnimeType {
  tv,
  movie,
  ova,
  ona,
  special,
  unknown;

  static AnimeType fromRaw(String? raw) {
    if (raw == null) return AnimeType.unknown;
    final value = raw.toLowerCase().trim();
    if (value.isEmpty) return AnimeType.unknown;
    if (value.contains('فيلم') ||
        value.contains('movie') ||
        value.contains('film')) {
      return AnimeType.movie;
    }
    if (value.contains('ova') ||
        value.contains('أوفا') ||
        value.contains('اوفا')) {
      return AnimeType.ova;
    }
    if (value.contains('ona') ||
        value.contains('أونا') ||
        value.contains('اونا')) {
      return AnimeType.ona;
    }
    if (value.contains('special') ||
        value.contains('خاصة') ||
        value.contains('خاصه') ||
        value.contains('حلقة خاصة') ||
        value.trim() == 'خاص') {
      return AnimeType.special;
    }
    if (value.contains('مسلسل') || value.contains('series') || value == 'tv') {
      return AnimeType.tv;
    }
    if (value.contains('tv')) return AnimeType.tv;
    return AnimeType.unknown;
  }

  String? toJson() => name;

  static AnimeType fromJson(Object? value) => values.firstWhere(
    (type) => type.name == value,
    orElse: () => AnimeType.unknown,
  );
}

/// The order a catalogue page is requested in.
enum AnimeSort { newest, topRated, alphabetical }

extension AnimeSortX on AnimeSort {
  int get rank => switch (this) {
    AnimeSort.newest => 0,
    AnimeSort.topRated => 1,
    AnimeSort.alphabetical => 2,
  };
}

/// The container of a playable stream.
enum VideoFormat {
  hls,
  mp4,
  dash,
  other;

  /// Guesses the container from a URL and its quality label.
  static VideoFormat fromUrl(String url, {String? hint}) {
    final value = (hint ?? url).toLowerCase();
    if (value.contains('.m3u8') || value.contains('hls')) return hls;
    if (value.contains('.mpd') || value.contains('dash')) return dash;
    if (value.contains('.mp4') || value.contains('.m4v')) return mp4;
    return other;
  }
}
