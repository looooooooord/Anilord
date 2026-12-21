import 'dart:async';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_models.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_repository.dart';
import 'package:hive_ce/hive.dart';

const int _retentionDays = 400;
const int _streakThresholdSeconds = 300;

class HiveWatchStatsRepository implements WatchStatsRepository {
  HiveWatchStatsRepository(this._box) {
    _daily = _readDaily();
    _totals = _readTotals();
    _seen = <String>{...?(_box.get('seen_episodes') as List?)?.cast<String>()};
    _emit();
  }

  final Box<dynamic> _box;

  final StreamController<List<DailyWatchStats>> _dailyController =
      StreamController<List<DailyWatchStats>>.broadcast();
  final StreamController<WatchStatsTotals> _totalsController =
      StreamController<WatchStatsTotals>.broadcast();

  Map<String, DailyWatchStats> _daily = <String, DailyWatchStats>{};
  WatchStatsTotals _totals = const WatchStatsTotals();
  Set<String> _seen = <String>{};

  @override
  Stream<List<DailyWatchStats>> watchDaily() async* {
    yield _sortedDaily();
    yield* _dailyController.stream;
  }

  @override
  Stream<WatchStatsTotals> watchTotals() async* {
    yield _totals;
    yield* _totalsController.stream;
  }

  @override
  Future<void> recordSeconds({
    required DateTime at,
    required int seconds,
    required AnimeRef animeRef,
    required String title,
    required String coverUrl,
    required List<String> genres,
  }) async {
    if (seconds <= 0) return;
    final DateTime day = DateTime(at.year, at.month, at.day);
    final String key = _dayKey(day);
    final DailyWatchStats existing =
        _daily[key] ?? DailyWatchStats(date: day, hourSeconds: _zeroHours());
    final Map<String, AnimeWatchTime> anime = Map<String, AnimeWatchTime>.from(
      existing.animeSeconds,
    );
    final AnimeWatchTime prev =
        anime[animeRef.opaque] ??
        AnimeWatchTime(animeRef: animeRef, title: title, coverUrl: coverUrl);
    anime[animeRef.opaque] = prev.copyWith(
      title: title.isNotEmpty ? title : prev.title,
      coverUrl: coverUrl.isNotEmpty ? coverUrl : prev.coverUrl,
      seconds: prev.seconds + seconds,
    );

    final Map<String, int> genresMap = Map<String, int>.from(
      existing.genreSeconds,
    );
    final String? primary = genres.isNotEmpty ? genres.first : null;
    if (primary != null) {
      genresMap[primary] = (genresMap[primary] ?? 0) + seconds;
    }

    final List<int> hours = List<int>.from(
      existing.hourSeconds.isEmpty ? _zeroHours() : existing.hourSeconds,
    );
    while (hours.length < 24) {
      hours.add(0);
    }
    hours[at.hour] += seconds;

    final DailyWatchStats updated = existing.copyWith(
      watchedSeconds: existing.watchedSeconds + seconds,
      animeSeconds: anime,
      genreSeconds: genresMap,
      hourSeconds: hours,
    );
    _daily[key] = updated;

    // Totals aggregate (all-time, incl. folded).
    final Map<String, AnimeWatchTime> totalAnime =
        Map<String, AnimeWatchTime>.from(_totals.animeSeconds);
    final AnimeWatchTime totalPrev =
        totalAnime[animeRef.opaque] ??
        AnimeWatchTime(animeRef: animeRef, title: title, coverUrl: coverUrl);
    totalAnime[animeRef.opaque] = totalPrev.copyWith(
      title: title.isNotEmpty ? title : totalPrev.title,
      coverUrl: coverUrl.isNotEmpty ? coverUrl : totalPrev.coverUrl,
      seconds: totalPrev.seconds + seconds,
    );
    final Map<String, int> totalGenres = Map<String, int>.from(
      _totals.genreSeconds,
    );
    if (primary != null) {
      totalGenres[primary] = (totalGenres[primary] ?? 0) + seconds;
    }
    final List<int> totalHours = List<int>.from(
      _totals.hourSeconds.isEmpty ? _zeroHours() : _totals.hourSeconds,
    );
    while (totalHours.length < 24) {
      totalHours.add(0);
    }
    totalHours[at.hour] += seconds;

    // Streak update if day crosses threshold.
    int currentStreak = _totals.currentStreak;
    int longestStreak = _totals.longestStreak;
    DateTime lastWatchDay = _totals.lastWatchDay ?? day;
    if (updated.watchedSeconds >= _streakThresholdSeconds) {
      final DateTime previousDay = day.subtract(const Duration(days: 1));
      if (_totals.lastWatchDay == null) {
        currentStreak = 1;
      } else {
        final DateTime last = DateTime(
          _totals.lastWatchDay!.year,
          _totals.lastWatchDay!.month,
          _totals.lastWatchDay!.day,
        );
        if (last == day) {
          // already counted
        } else if (last == previousDay) {
          currentStreak += 1;
        } else {
          currentStreak = 1;
        }
      }
      lastWatchDay = day;
      if (currentStreak > longestStreak) longestStreak = currentStreak;
    } else {
      lastWatchDay = _totals.lastWatchDay ?? day;
    }

    _totals = _totals.copyWith(
      totalWatchedSeconds: _totals.totalWatchedSeconds + seconds,
      currentStreak: currentStreak,
      longestStreak: longestStreak,
      lastWatchDay: lastWatchDay,
      animeSeconds: totalAnime,
      genreSeconds: totalGenres,
      hourSeconds: totalHours,
    );

    _trimRetention();
    await _persist();
    _emit();
  }

  @override
  Future<bool> markEpisodeWatched(String episodeKey, {DateTime? day}) async {
    if (_seen.contains(episodeKey)) return false;
    _seen.add(episodeKey);
    final DateTime d = day ?? DateTime.now();
    final DateTime midnight = DateTime(d.year, d.month, d.day);
    final String key = _dayKey(midnight);
    final DailyWatchStats existing =
        _daily[key] ??
        DailyWatchStats(date: midnight, hourSeconds: _zeroHours());
    _daily[key] = existing.copyWith(episodes: existing.episodes + 1);
    _totals = _totals.copyWith(uniqueEpisodes: _totals.uniqueEpisodes + 1);
    await _persist();
    _emit();
    return true;
  }

  @override
  Future<void> importRemote(DailyWatchStats remote) async {
    final String key = _dayKey(remote.date);
    final DailyWatchStats? existing = _daily[key];
    // Every field matters: a day can gain an episode without gaining a
    // second, and comparing the watched time alone dropped that episode.
    if (existing != null && _sameDay(existing, remote)) return;
    _daily[key] = remote;
    _recomputeTotalsFromDaily();
    await _persist();
    _emit();
  }

  static bool _sameDay(DailyWatchStats a, DailyWatchStats b) {
    if (a.watchedSeconds != b.watchedSeconds || a.episodes != b.episodes) {
      return false;
    }
    if (a.animeSeconds.length != b.animeSeconds.length) return false;
    for (final MapEntry<String, AnimeWatchTime> entry
        in a.animeSeconds.entries) {
      if (b.animeSeconds[entry.key] != entry.value) return false;
    }
    if (a.genreSeconds.length != b.genreSeconds.length) return false;
    for (final MapEntry<String, int> entry in a.genreSeconds.entries) {
      if (b.genreSeconds[entry.key] != entry.value) return false;
    }
    for (int hour = 0; hour < 24; hour++) {
      final int first = hour < a.hourSeconds.length ? a.hourSeconds[hour] : 0;
      final int second = hour < b.hourSeconds.length ? b.hourSeconds[hour] : 0;
      if (first != second) return false;
    }
    return true;
  }

  void _recomputeTotalsFromDaily() {
    int totalSeconds = 0;
    int episodes = 0;
    final Map<String, AnimeWatchTime> anime = <String, AnimeWatchTime>{};
    final Map<String, int> genres = <String, int>{};
    final List<int> hours = List<int>.filled(24, 0);
    for (final DailyWatchStats day in _daily.values) {
      totalSeconds += day.watchedSeconds;
      episodes += day.episodes;
      for (final MapEntry<String, AnimeWatchTime> e
          in day.animeSeconds.entries) {
        final AnimeWatchTime prev =
            anime[e.key] ??
            AnimeWatchTime(
              animeRef: e.value.animeRef,
              title: e.value.title,
              coverUrl: e.value.coverUrl,
            );
        anime[e.key] = prev.copyWith(seconds: prev.seconds + e.value.seconds);
      }
      for (final MapEntry<String, int> e in day.genreSeconds.entries) {
        genres[e.key] = (genres[e.key] ?? 0) + e.value;
      }
      for (int h = 0; h < 24; h++) {
        if (h < day.hourSeconds.length) hours[h] += day.hourSeconds[h];
      }
    }
    // Days older than the retention window are folded into the stored totals,
    // so the fresh sum is a floor: totals never shrink after an import.
    final Map<String, AnimeWatchTime> mergedAnime =
        Map<String, AnimeWatchTime>.from(_totals.animeSeconds);
    for (final MapEntry<String, AnimeWatchTime> entry in anime.entries) {
      final AnimeWatchTime? kept = mergedAnime[entry.key];
      if (kept == null || kept.seconds < entry.value.seconds) {
        mergedAnime[entry.key] = entry.value;
      }
    }
    final Map<String, int> mergedGenres = Map<String, int>.from(
      _totals.genreSeconds,
    );
    for (final MapEntry<String, int> entry in genres.entries) {
      final int kept = mergedGenres[entry.key] ?? 0;
      if (kept < entry.value) mergedGenres[entry.key] = entry.value;
    }
    final List<int> mergedHours = List<int>.from(
      _totals.hourSeconds.isEmpty ? _zeroHours() : _totals.hourSeconds,
    );
    while (mergedHours.length < 24) {
      mergedHours.add(0);
    }
    for (int h = 0; h < 24; h++) {
      if (mergedHours[h] < hours[h]) mergedHours[h] = hours[h];
    }
    final int mergedSeconds = totalSeconds > _totals.totalWatchedSeconds
        ? totalSeconds
        : _totals.totalWatchedSeconds;
    final int mergedEpisodes = episodes > _totals.uniqueEpisodes
        ? episodes
        : _totals.uniqueEpisodes;
    // Streak from days with >= 5 minutes.
    final List<DateTime> qualifying =
        _daily.values
            .where(
              (DailyWatchStats d) =>
                  d.watchedSeconds >= _streakThresholdSeconds,
            )
            .map(
              (DailyWatchStats d) =>
                  DateTime(d.date.year, d.date.month, d.date.day),
            )
            .toList()
          ..sort();
    int currentStreak = 0;
    int longestStreak = _totals.longestStreak;
    DateTime? lastDay;
    if (qualifying.isNotEmpty) {
      lastDay = qualifying.last;
      currentStreak = 1;
      for (int i = qualifying.length - 2; i >= 0; i--) {
        if (qualifying[i + 1].difference(qualifying[i]).inDays == 1) {
          currentStreak++;
        } else {
          break;
        }
      }
      if (currentStreak > longestStreak) longestStreak = currentStreak;
    }
    _totals = _totals.copyWith(
      totalWatchedSeconds: mergedSeconds,
      uniqueEpisodes: mergedEpisodes,
      animeSeconds: mergedAnime,
      genreSeconds: mergedGenres,
      hourSeconds: mergedHours,
      currentStreak: qualifying.isEmpty ? 0 : currentStreak,
      longestStreak: longestStreak,
      lastWatchDay: lastDay,
    );
  }

  @override
  Future<void> backfillFromProgress(
    List<Map<String, Object?>> progressEntries,
  ) async {
    if (_totals.backfilled) return;
    for (final Map<String, Object?> entry in progressEntries) {
      final String episodeKey = entry['episodeKey'] as String? ?? '';
      final bool watched = entry['isWatched'] == true;
      final double fraction = (entry['fraction'] as num?)?.toDouble() ?? 0;
      if (episodeKey.isEmpty) continue;
      if (!watched && fraction < 0.5) continue;
      if (_seen.contains(episodeKey)) continue;
      _seen.add(episodeKey);
      _totals = _totals.copyWith(uniqueEpisodes: _totals.uniqueEpisodes + 1);

      final int seconds = (entry['seconds'] as num?)?.toInt() ?? 0;
      if (seconds > 0) {
        final DateTime day =
            DateTime.tryParse(entry['updatedAt'] as String? ?? '') ??
            DateTime.now();
        final DateTime midnight = DateTime(day.year, day.month, day.day);
        final String key = _dayKey(midnight);
        final DailyWatchStats existing =
            _daily[key] ??
            DailyWatchStats(date: midnight, hourSeconds: _zeroHours());
        final AnimeRef animeRef = AnimeRef.fromJson(
          (entry['animeRef'] as Map?)?.cast<String, Object?>() ??
              const <String, Object?>{},
        );
        final Map<String, AnimeWatchTime> anime =
            Map<String, AnimeWatchTime>.from(existing.animeSeconds);
        final AnimeWatchTime prev =
            anime[animeRef.opaque] ??
            AnimeWatchTime(
              animeRef: animeRef,
              title: entry['title'] as String? ?? '',
              coverUrl: entry['coverUrl'] as String? ?? '',
            );
        anime[animeRef.opaque] = prev.copyWith(
          title: (entry['title'] as String?)?.isNotEmpty == true
              ? entry['title'] as String
              : prev.title,
          coverUrl: (entry['coverUrl'] as String?)?.isNotEmpty == true
              ? entry['coverUrl'] as String
              : prev.coverUrl,
          seconds: prev.seconds + seconds,
        );
        final List<int> hours = List<int>.from(
          existing.hourSeconds.isEmpty ? _zeroHours() : existing.hourSeconds,
        );
        while (hours.length < 24) {
          hours.add(0);
        }
        final int hour = day.hour;
        hours[hour] += seconds;
        _daily[key] = existing.copyWith(
          watchedSeconds: existing.watchedSeconds + seconds,
          episodes: existing.episodes + 1,
          animeSeconds: anime,
          hourSeconds: hours,
        );

        // totals
        final Map<String, AnimeWatchTime> totalAnime =
            Map<String, AnimeWatchTime>.from(_totals.animeSeconds);
        final AnimeWatchTime totalPrev =
            totalAnime[animeRef.opaque] ??
            AnimeWatchTime(
              animeRef: animeRef,
              title: entry['title'] as String? ?? '',
              coverUrl: entry['coverUrl'] as String? ?? '',
            );
        totalAnime[animeRef.opaque] = totalPrev.copyWith(
          seconds: totalPrev.seconds + seconds,
        );
        final List<int> totalHours = List<int>.from(
          _totals.hourSeconds.isEmpty ? _zeroHours() : _totals.hourSeconds,
        );
        while (totalHours.length < 24) {
          totalHours.add(0);
        }
        totalHours[hour] += seconds;
        _totals = _totals.copyWith(
          totalWatchedSeconds: _totals.totalWatchedSeconds + seconds,
          animeSeconds: totalAnime,
          hourSeconds: totalHours,
        );
      }
    }
    _totals = _totals.copyWith(backfilled: true);
    await _persist();
    _emit();
  }

  @override
  int currentStreakNow() {
    final DateTime today = _midnight(DateTime.now());
    final DateTime? last = _totals.lastWatchDay;
    if (last == null) return 0;
    final DateTime lastMid = _midnight(last);
    if (lastMid == today ||
        lastMid == today.subtract(const Duration(days: 1))) {
      return _totals.currentStreak;
    }
    return 0;
  }

  List<DailyWatchStats> _sortedDaily() {
    final List<DailyWatchStats> items = _daily.values.toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return items;
  }

  void _trimRetention() {
    if (_daily.length <= _retentionDays) return;
    final List<String> keys = _daily.keys.toList()..sort();
    final int removeCount = _daily.length - _retentionDays;
    for (int i = 0; i < removeCount; i++) {
      final DailyWatchStats old = _daily.remove(keys[i])!;
      // Fold into totals (seconds already counted in totalWatchedSeconds?
      // We add anime/genre/hour if not already; total seconds already includes all recorded,
      // so only need ensure aggregate maps include old days' detail.)
      final Map<String, AnimeWatchTime> totalAnime =
          Map<String, AnimeWatchTime>.from(_totals.animeSeconds);
      for (final MapEntry<String, AnimeWatchTime> e
          in old.animeSeconds.entries) {
        final AnimeWatchTime prev =
            totalAnime[e.key] ??
            AnimeWatchTime(
              animeRef: e.value.animeRef,
              title: e.value.title,
              coverUrl: e.value.coverUrl,
            );
        totalAnime[e.key] = prev.copyWith(
          seconds: prev.seconds + e.value.seconds,
        );
      }
      final Map<String, int> totalGenres = Map<String, int>.from(
        _totals.genreSeconds,
      );
      for (final MapEntry<String, int> e in old.genreSeconds.entries) {
        totalGenres[e.key] = (totalGenres[e.key] ?? 0) + e.value;
      }
      final List<int> totalHours = List<int>.from(
        _totals.hourSeconds.isEmpty ? _zeroHours() : _totals.hourSeconds,
      );
      while (totalHours.length < 24) {
        totalHours.add(0);
      }
      for (int h = 0; h < 24; h++) {
        if (h < old.hourSeconds.length) totalHours[h] += old.hourSeconds[h];
      }
      _totals = _totals.copyWith(
        animeSeconds: totalAnime,
        genreSeconds: totalGenres,
        hourSeconds: totalHours,
      );
    }
  }

  Future<void> _persist() async {
    await _box.put('daily', <String, Object?>{
      for (final MapEntry<String, DailyWatchStats> e in _daily.entries)
        e.key: e.value.toJson(),
    });
    await _box.put('totals', _totals.toJson());
    await _box.put('seen_episodes', _seen.toList());
  }

  void _emit() {
    _dailyController.add(_sortedDaily());
    _totalsController.add(_totals);
  }

  Map<String, DailyWatchStats> _readDaily() {
    final Object? raw = _box.get('daily');
    if (raw is! Map) return <String, DailyWatchStats>{};
    final Map<String, DailyWatchStats> result = <String, DailyWatchStats>{};
    for (final MapEntry<Object?, Object?> entry in raw.entries) {
      if (entry.value is Map) {
        result[entry.key.toString()] = DailyWatchStats.fromJson(
          (entry.value as Map).cast<String, Object?>(),
        );
      }
    }
    return result;
  }

  WatchStatsTotals _readTotals() {
    final Object? raw = _box.get('totals');
    if (raw is! Map) return const WatchStatsTotals();
    return WatchStatsTotals.fromJson(raw.cast<String, Object?>());
  }

  String _dayKey(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  DateTime _midnight(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  List<int> _zeroHours() => List<int>.filled(24, 0);

  void dispose() {
    _dailyController.close();
    _totalsController.close();
  }
}
