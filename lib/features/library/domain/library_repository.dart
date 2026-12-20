import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/library_section.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';

/// The saved library, exposed as a reactive stream so every screen updates
/// the moment anything changes. A cloud sync can sit behind this contract
/// without the interface changing.
abstract interface class LibraryRepository {
  Stream<List<LibraryEntry>> watchAll();

  LibraryEntry? entry(AnimeRef animeRef);

  Future<void> add(AnimeSummary anime, LibrarySection section);

  Future<void> move(AnimeRef animeRef, LibrarySection section);

  Future<void> remove(AnimeRef animeRef);

  /// Replaces the stored snapshot with fresher details, keeping its place.
  Future<void> refreshSnapshot(AnimeSummary anime);

  /// Inserts a remotely fetched entry, preserving its timestamps.
  Future<void> importRemote(LibraryEntry entry);

  /// Adds [anime] to the library, or moves it to «أُشاهده».
  Future<void> markWatching(AnimeSummary anime);
}

/// The watch progress, exposed as a reactive stream.
abstract interface class WatchProgressRepository {
  Stream<List<WatchProgress>> watchAll();

  WatchProgress? progress(EpisodeRef episodeRef);

  List<WatchProgress> progressFor(AnimeRef animeRef);

  /// The episode to continue from: the last unfinished one, otherwise the
  /// episode after the last watched one.
  WatchProgress? continueEpisode(AnimeRef animeRef, {int? totalEpisodes});

  Future<void> save(WatchProgress progress);

  /// Inserts a remotely fetched progress, preserving its timestamps.
  Future<void> importRemote(WatchProgress progress);

  Future<void> markWatched(EpisodeRef episodeRef);

  Future<void> markUnwatched(EpisodeRef episodeRef);

  /// Removes one episode's progress locally (for a remote deletion).
  Future<void> remove(EpisodeRef episodeRef);
}
