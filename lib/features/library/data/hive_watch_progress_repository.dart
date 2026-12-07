import 'dart:async';

import 'package:hive_ce/hive.dart';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/features/library/domain/library_repository.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/privacy/domain/incognito.dart';

Map<String, Object?> _asMap(Object? value) => value is Map
    ? value.map<String, Object?>(
        (Object? key, Object? value) =>
            MapEntry<String, Object?>(key.toString(), value),
      )
    : const <String, Object?>{};

/// Stores watch progress in one Hive box, keyed by the episode handle.
class HiveWatchProgressRepository implements WatchProgressRepository {
  HiveWatchProgressRepository(this._box) {
    _progress = _read();
    _listen();
  }

  final Box<dynamic> _box;

  final StreamController<List<WatchProgress>> _changes =
      StreamController<List<WatchProgress>>.broadcast();

  StreamSubscription<BoxEvent>? _watch;
  List<WatchProgress> _progress = const <WatchProgress>[];
  bool _closed = false;

  @override
  Stream<List<WatchProgress>> watchAll() async* {
    yield _progress;
    yield* _changes.stream;
  }

  @override
  WatchProgress? progress(EpisodeRef episodeRef) {
    final Object? value = _box.get(episodeRef.opaque);
    if (value is! Map) return null;
    return WatchProgress.fromJson(_asMap(value));
  }

  @override
  List<WatchProgress> progressFor(AnimeRef animeRef) {
    final List<WatchProgress> result = <WatchProgress>[
      for (final WatchProgress item in _progress)
        if (item.animeRef == animeRef) item,
    ];
    result.sort(
      (WatchProgress a, WatchProgress b) => b.updatedAt.compareTo(a.updatedAt),
    );
    return result;
  }

  @override
  WatchProgress? continueEpisode(AnimeRef animeRef, {int? totalEpisodes}) {
    final List<WatchProgress> items = progressFor(animeRef);
    if (items.isEmpty) return null;

    for (final WatchProgress item in items) {
      if (!item.isWatched) return item;
    }

    final WatchProgress last = items.first;
    final int next = last.episodeNumber + 1;
    if (totalEpisodes != null && next > totalEpisodes) return null;

    return WatchProgress(
      animeRef: animeRef,
      episodeRef: EpisodeRef(
        sourceId: animeRef.sourceId,
        animeKey: animeRef.key,
        key: '$next',
        animePath: animeRef.path,
      ),
      episodeNumber: next,
      positionMs: 0,
      durationMs: 0,
      isWatched: false,
      updatedAt: DateTime.now(),
    );
  }

  @override
  Future<void> importRemote(WatchProgress progress) async {
    await HistoryRecorder.guard(() async {
      await _box.put(progress.episodeRef.opaque, progress.toJson());
      _emit();
    });
  }

  @override
  Future<void> save(WatchProgress progress) async {
    await HistoryRecorder.guard(() async {
      await _box.put(
        progress.episodeRef.opaque,
        progress.copyWith(updatedAt: DateTime.now()).toJson(),
      );
      _emit();
    });
  }

  @override
  Future<void> markWatched(EpisodeRef episodeRef) =>
      _mark(episodeRef, isWatched: true);

  @override
  Future<void> markUnwatched(EpisodeRef episodeRef) =>
      _mark(episodeRef, isWatched: false);

  Future<void> _mark(EpisodeRef episodeRef, {required bool isWatched}) async {
    if (HistoryRecorder.blocked()) return;
    final WatchProgress? existing = progress(episodeRef);
    final WatchProgress updated = existing != null
        ? existing.copyWith(isWatched: isWatched, updatedAt: DateTime.now())
        : WatchProgress(
            animeRef: episodeRef.anime,
            episodeRef: episodeRef,
            episodeNumber: int.tryParse(episodeRef.key) ?? 0,
            positionMs: 0,
            durationMs: 0,
            isWatched: isWatched,
            updatedAt: DateTime.now(),
          );
    await _box.put(episodeRef.opaque, updated.toJson());
    _emit();
  }

  void _listen() {
    _watch?.cancel();
    if (_closed) return;
    _watch = _box.watch().listen(
      (BoxEvent _) => _emit(),
      onDone: _listen,
    );
  }

  void _emit() {
    if (_closed) return;
    _progress = _read();
    if (_changes.hasListener) _changes.add(_progress);
  }

  List<WatchProgress> _read() {
    final List<WatchProgress> items = <WatchProgress>[
      for (final Object? value in _box.values)
        if (value is Map) WatchProgress.fromJson(_asMap(value)),
    ];
    items.sort(
      (WatchProgress a, WatchProgress b) => b.updatedAt.compareTo(a.updatedAt),
    );
    return items;
  }

  void dispose() {
    _closed = true;
    _watch?.cancel();
    _changes.close();
  }
}
