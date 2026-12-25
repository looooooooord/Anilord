import 'dart:async';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_navigator.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/downloads/data/download_coordinator.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_options_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The two gestures of a download button, decoupled from widgets so the flow
/// (lazy resolution, loading state, closing popup, precise errors) is testable.
class DownloadEpisodeActions {
  DownloadEpisodeActions({
    required this.resolve,
    required this.quickDownload,
    required this.openOptions,
    required this.onLoading,
    required this.onError,
    required this.onStarted,
    required this.onExists,
  });

  final Future<Episode> Function() resolve;
  final Future<DownloadStart> Function(Episode episode) quickDownload;
  final Future<void> Function(Episode episode) openOptions;
  final void Function() onLoading;
  final void Function(DownloadActionFailure failure) onError;
  final void Function() onStarted;
  final void Function() onExists;

  /// Tap: quick download with the defaults.
  Future<DownloadStart?> tap() async {
    onLoading();
    try {
      final Episode episode = await resolve();
      final DownloadStart started = await quickDownload(episode);
      if (started == DownloadStart.exists) {
        onExists();
      } else {
        onStarted();
      }
      return started;
    } on DownloadActionException catch (error) {
      onError(error.failure);
      return null;
    } on Object {
      onError(DownloadActionFailure.unknown);
      return null;
    }
  }

  /// Long press: resolve lazily, then open the options popup. The popup opens
  /// through a callback that owns its own context, so closing the first popup
  /// during the async work never breaks the action.
  Future<void> longPress() async {
    onLoading();
    try {
      final Episode episode = await resolve();
      await openOptions(episode);
    } on DownloadActionException catch (error) {
      onError(error.failure);
    } on Object {
      onError(DownloadActionFailure.unknown);
    }
  }
}

DownloadEpisodeActions buildEpisodeActions({
  required BuildContext context,
  required WidgetRef ref,
  required AnimeSummary anime,
  required EpisodeRef episodeRef,
  required int episodeNumber,
  String? episodeTitle,
  Duration? duration,
}) {
  final ProviderContainer container = ProviderScope.containerOf(
    context,
    listen: false,
  );
  final AppLocalizations l10n = AppLocalizations.of(context);
  final DownloadCoordinator coordinator = container.read(
    downloadCoordinatorProvider,
  );
  BuildContext? liveContext() {
    if (context.mounted) return context;
    final BuildContext? app = appNavigatorKey.currentContext;
    return app != null && app.mounted ? app : null;
  }
  void toast(String message, {bool error = false}) {
    final BuildContext? live = liveContext();
    if (live == null) return;
    if (error) {
      AppToast.error(live, message);
    } else {
      AppToast.show(live, message);
    }
  }

  Future<Episode> resolve() => coordinator.prepareOptions(
    episodeRef: episodeRef,
    animeRef: anime.ref,
    episodeNumber: episodeNumber,
    episodeTitle: episodeTitle,
    duration: duration,
  );

  return DownloadEpisodeActions(
    resolve: resolve,
    quickDownload: (Episode episode) => coordinator.quickDownload(
      anime: anime,
      episodeRef: episode.ref,
      episodeNumber: episode.number,
      episodeTitle: episode.title,
      duration: episode.duration,
    ),
    openOptions: (Episode episode) async {
      final BuildContext? live = liveContext();
      if (live == null) return;
      await showDownloadOptionsSheet(
        live,
        anime: anime,
        episodes: <Episode>[episode],
      );
    },
    onLoading: () => toast(l10n.downloadPreparing),
    onError: (DownloadActionFailure failure) =>
        toast(failure.message(l10n), error: true),
    onStarted: () => toast(l10n.downloadStarted),
    onExists: () => toast(l10n.downloadExists),
  );
}

/// Tap gesture of any download button: quick download with the defaults.
Future<void> downloadEpisodeTap({
  required BuildContext context,
  required WidgetRef ref,
  required AnimeSummary anime,
  required EpisodeRef episodeRef,
  required int episodeNumber,
  String? episodeTitle,
  Duration? duration,
}) async {
  final DownloadEpisodeActions actions = buildEpisodeActions(
    context: context,
    ref: ref,
    anime: anime,
    episodeRef: episodeRef,
    episodeNumber: episodeNumber,
    episodeTitle: episodeTitle,
    duration: duration,
  );
  await actions.tap();
}

/// Long-press gesture of any download button: the options popup.
Future<void> downloadEpisodeOptions({
  required BuildContext context,
  required WidgetRef ref,
  required AnimeSummary anime,
  required EpisodeRef episodeRef,
  required int episodeNumber,
  String? episodeTitle,
  Duration? duration,
}) async {
  final DownloadEpisodeActions actions = buildEpisodeActions(
    context: context,
    ref: ref,
    anime: anime,
    episodeRef: episodeRef,
    episodeNumber: episodeNumber,
    episodeTitle: episodeTitle,
    duration: duration,
  );
  await actions.longPress();
}

/// Opens the options popup for full episodes (multi-select, download all).
Future<void> openDownloadOptions(
  BuildContext context,
  AnimeSummary anime,
  List<Episode> episodes,
) async {
  if (episodes.isEmpty) return;
  await showDownloadOptionsSheet(context, anime: anime, episodes: episodes);
}
