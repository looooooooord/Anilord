// ignore_for_file: prefer_initializing_formals

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/stream_resolver.dart';
import 'package:anilord/features/downloads/data/download_diagnostics.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/downloads/domain/download_preferences.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

/// The typed reasons a download action can fail, each with one short message.
enum DownloadActionFailure {
  offline,
  noLinks,
  noSpace,
  permission,
  sourceUnavailable,
  exists,
  unknown,
}

extension DownloadActionFailureX on DownloadActionFailure {
  String message(AppLocalizations l10n) => switch (this) {
    DownloadActionFailure.offline => l10n.downloadOffline,
    DownloadActionFailure.noLinks => l10n.downloadNoLinks,
    DownloadActionFailure.noSpace => l10n.downloadStorageFull,
    DownloadActionFailure.permission => l10n.downloadPermissionNeeded,
    DownloadActionFailure.sourceUnavailable => l10n.downloadSourceUnavailable,
    DownloadActionFailure.exists => l10n.downloadExists,
    DownloadActionFailure.unknown => l10n.actionFailed,
  };

  DownloadStartError get startError => switch (this) {
    DownloadActionFailure.offline => DownloadStartError.offline,
    DownloadActionFailure.noLinks => DownloadStartError.noLinks,
    DownloadActionFailure.noSpace => DownloadStartError.noSpace,
    DownloadActionFailure.permission => DownloadStartError.permission,
    DownloadActionFailure.sourceUnavailable => DownloadStartError.sourceUnavailable,
    DownloadActionFailure.exists => DownloadStartError.exists,
    DownloadActionFailure.unknown => DownloadStartError.unknown,
  };
}

/// Thrown by the coordinator with the precise cause of a failed action.
class DownloadActionException implements Exception {
  const DownloadActionException(this.failure);

  final DownloadActionFailure failure;

  @override
  String toString() => 'DownloadActionException(${failure.name})';
}

/// The one coordinator every download entry point routes through.
///
/// It accepts a lightweight episode reference (the handle a feed or a card
/// already carries), resolves the missing details lazily, and never depends on
/// a widget context, so the work finishes even when the popup that started it
/// closes first.
class DownloadCoordinator {
  DownloadCoordinator({
    required Future<List<Episode>> Function(AnimeRef anime) loadEpisodes,
    required Future<List<ResolvedServer>> Function(EpisodeRef ref) checkServers,
    required Future<DownloadService> Function() service,
    required DownloadPreferences Function() preferences,
    Future<bool> Function()? isOnline,
    bool Function()? hasStoragePermission,
  }) : _loadEpisodes = loadEpisodes,
       _checkServers = checkServers,
       _service = service,
       _preferences = preferences,
       _isOnline = isOnline,
       _hasStoragePermission = hasStoragePermission;

  final Future<List<Episode>> Function(AnimeRef anime) _loadEpisodes;
  final Future<List<ResolvedServer>> Function(EpisodeRef ref) _checkServers;
  final Future<DownloadService> Function() _service;
  final DownloadPreferences Function() _preferences;
  final Future<bool> Function()? _isOnline;
  final bool Function()? _hasStoragePermission;

  /// Fetches the full episode when the reference is only a summary. A feed
  /// handle that matches no row falls back to the same handle, which is enough
  /// for the engine to resolve the episode.
  Future<Episode> resolveEpisode({
    required EpisodeRef episodeRef,
    required AnimeRef animeRef,
    required int episodeNumber,
    String? episodeTitle,
    Duration? duration,
  }) async {
    List<Episode> episodes;
    try {
      episodes = await _loadEpisodes(animeRef);
    } on Object {
      throw const DownloadActionException(
        DownloadActionFailure.sourceUnavailable,
      );
    }
    for (final Episode episode in episodes) {
      if (episode.ref.opaque == episodeRef.opaque) {
        return episode.duration == null && duration != null
            ? episode.copyWith(duration: duration)
            : episode;
      }
    }
    for (final Episode episode in episodes) {
      if (episode.number == episodeNumber) {
        return episode.duration == null && duration != null
            ? episode.copyWith(duration: duration)
            : episode;
      }
    }
    return Episode(
      ref: episodeRef,
      number: episodeNumber,
      title: episodeTitle,
      duration: duration,
    );
  }

  /// Resolves a whole title's episode list for the multi-episode paths.
  Future<List<Episode>> resolveEpisodes(AnimeRef animeRef) async {
    try {
      return await _loadEpisodes(animeRef);
    } on Object {
      throw const DownloadActionException(
        DownloadActionFailure.sourceUnavailable,
      );
    }
  }

  Future<bool> get online async {
    final Future<bool> Function()? check = _isOnline;
    if (check == null) {
      try {
        final List<ConnectivityResult> results = await Connectivity()
            .checkConnectivity();
        return results.any((ConnectivityResult r) => r != ConnectivityResult.none);
      } on Object {
        return true;
      }
    }
    try {
      return await check();
    } on Object {
      return true;
    }
  }

  /// Tap: starts the quick download with the default quality from Settings.
  /// Throws [DownloadActionException] with the precise cause on failure.
  Future<DownloadStart> quickDownload({
    required AnimeSummary anime,
    required EpisodeRef episodeRef,
    required int episodeNumber,
    String? episodeTitle,
    Duration? duration,
    String? fileName,
  }) async {
    final String neutralId = episodeRef.opaque;
    try {
      if (!await online) {
        throw const DownloadActionException(DownloadActionFailure.offline);
      }
      if (_hasStoragePermission != null && !_hasStoragePermission()) {
        throw const DownloadActionException(DownloadActionFailure.permission);
      }
      final Episode episode = await resolveEpisode(
        episodeRef: episodeRef,
        animeRef: anime.ref,
        episodeNumber: episodeNumber,
        episodeTitle: episodeTitle,
        duration: duration,
      );
      List<ResolvedServer> servers;
      try {
        servers = await _checkServers(episode.ref);
      } on Object {
        throw const DownloadActionException(
          DownloadActionFailure.sourceUnavailable,
        );
      }
      if (servers.isEmpty) {
        throw const DownloadActionException(DownloadActionFailure.noLinks);
      }
      final DownloadService service = await _service();
      final DownloadPreferences prefs = _preferences();
      final DownloadStart started = await service.start(
        anime: anime,
        episode: episode,
        quality: prefs.quality,
        fileName: fileName,
      );
      switch (started) {
        case DownloadStart.started:
        case DownloadStart.exists:
          return started;
        case DownloadStart.insufficientSpace:
          throw const DownloadActionException(DownloadActionFailure.noSpace);
        case DownloadStart.failed:
          throw const DownloadActionException(
            DownloadActionFailure.sourceUnavailable,
          );
      }
    } on DownloadActionException catch (error) {
      DownloadDiagnostics.instance.recordStartError(
        neutralId,
        error.failure.startError,
      );
      rethrow;
    } on Object {
      DownloadDiagnostics.instance.recordStartError(
        neutralId,
        DownloadStartError.unknown,
      );
      throw const DownloadActionException(DownloadActionFailure.unknown);
    }
  }

  /// Long press: resolves the lightweight reference and hands the full
  /// episode to the options popup.
  Future<Episode> prepareOptions({
    required EpisodeRef episodeRef,
    required AnimeRef animeRef,
    required int episodeNumber,
    String? episodeTitle,
    Duration? duration,
  }) => resolveEpisode(
    episodeRef: episodeRef,
    animeRef: animeRef,
    episodeNumber: episodeNumber,
    episodeTitle: episodeTitle,
    duration: duration,
  );
}
