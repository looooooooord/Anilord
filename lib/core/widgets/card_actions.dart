import 'dart:async';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/navigation/navigation_guard.dart';
import 'package:anilord/core/router/app_navigator.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/utils/copy_title.dart';
import 'package:anilord/core/widgets/app_title_text.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/core/widgets/app_toast_failure.dart';
import 'package:anilord/core/widgets/card_actions_sheet.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_options_sheet.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_selection_sheet.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/library_repository.dart';
import 'package:anilord/features/library/domain/library_section.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/library/presentation/library_labels.dart';
import 'package:anilord/features/library/presentation/widgets/library_sheet.dart';
import 'package:anilord/features/player/domain/player_launch.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// The medium tap that opens every card sheet, shared so it feels identical on
/// every surface.
Future<void> cardLongPressHaptic() => HapticFeedback.mediumImpact();

/// The actions of a freshly released episode card.
Future<void> showLatestEpisodeActions(
  BuildContext context,
  WidgetRef ref,
  LatestEpisode item,
) {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final LibraryEntry? saved = _saved(ref, item.animeRef);
  final bool watched = _isWatched(ref, item.episodeRef.opaque);

  return showCardActions(
    context,
    title: item.animeTitle,
    coverUrl: item.coverUrl,
    subtitle: l10n.episodeBadge(item.episodeNumber),
    actions: <CardAction>[
      CardAction(
        icon: AppIcons.playFill,
        label: l10n.watchNow,
        onSelected: () => _watch(context, item),
      ),
      CardAction(
        icon: AppIcons.info,
        label: l10n.detailsAction,
        onSelected: () => _openDetails(context, item.anime),
      ),
      CardAction(
        icon: saved == null ? AppIcons.plus : saved.section.activeIcon,
        label: l10n.addToLibrary,
        trailing: saved?.section.label(l10n),
        onSelected: () => _library(context, ref, item.anime, saved),
      ),
      CardAction(
        icon: AppIcons.downloadSimple,
        label: l10n.downloadAction,
        onSelected: () => _download(
          context,
          ref,
          item.anime,
          only: item.episodeRef,
          onlyNumber: item.episodeNumber,
        ),
      ),
      CardAction(
        icon: watched ? AppIcons.eyeSlash : AppIcons.eye,
        label: watched ? l10n.markUnwatched : l10n.markWatchedAction,
        onSelected: () => _markWatched(ref, item, watched: !watched),
      ),
      CardAction(
        icon: AppIcons.copy,
        label: l10n.copyTitleAction,
        onSelected: () => copyAnimeTitle(context, item.animeTitle),
      ),
      CardAction(
        icon: AppIcons.shareNetwork,
        label: l10n.shareAction,
        onSelected: () => _share(l10n, item.animeTitle),
      ),
    ],
  );
}

/// The actions of an anime card on Explore, search results and the hero.
Future<void> showAnimeCardActions(
  BuildContext context,
  WidgetRef ref,
  AnimeSummary anime,
) {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final LibraryEntry? saved = _saved(ref, anime.ref);

  return showCardActions(
    context,
    title: anime.title,
    coverUrl: anime.coverUrl.isEmpty ? (anime.bannerUrl ?? '') : anime.coverUrl,
    actions: <CardAction>[
      CardAction(
        icon: AppIcons.info,
        label: l10n.detailsAction,
        onSelected: () => _openDetails(context, anime),
      ),
      CardAction(
        icon: saved == null ? AppIcons.plus : saved.section.activeIcon,
        label: l10n.addToLibrary,
        trailing: saved?.section.label(l10n),
        onSelected: () => _library(context, ref, anime, saved),
      ),
      CardAction(
        icon: AppIcons.downloadSimple,
        label: l10n.downloadAction,
        onSelected: () => _download(context, ref, anime),
      ),
      CardAction(
        icon: AppIcons.copy,
        label: l10n.copyTitleAction,
        onSelected: () => copyAnimeTitle(context, anime.title),
      ),
      CardAction(
        icon: AppIcons.shareNetwork,
        label: l10n.shareAction,
        onSelected: () => _share(l10n, anime.title),
      ),
    ],
  );
}

/// The hero poster: open the title, start it, or save it.
Future<void> showHeroActions(
  BuildContext context,
  WidgetRef ref,
  AnimeSummary anime,
) {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final LibraryEntry? saved = _saved(ref, anime.ref);

  return showCardActions(
    context,
    title: anime.title,
    coverUrl: anime.coverUrl,
    actions: <CardAction>[
      CardAction(
        icon: AppIcons.info,
        label: l10n.detailsAction,
        onSelected: () => _openDetails(context, anime),
      ),
      CardAction(
        icon: AppIcons.playFill,
        label: l10n.watchNow,
        onSelected: () => _openDetails(context, anime),
      ),
      CardAction(
        icon: saved == null ? AppIcons.plus : saved.section.activeIcon,
        label: l10n.addToLibrary,
        trailing: saved?.section.label(l10n),
        onSelected: () => _library(context, ref, anime, saved),
      ),
    ],
  );
}

/// A saved library title: details, another shelf, removal with an undo, the
/// download picker and selection.
Future<void> showLibraryCardActions(
  BuildContext context,
  WidgetRef ref,
  LibraryEntry entry, {
  VoidCallback? onSelect,
}) {
  final AppLocalizations l10n = AppLocalizations.of(context);

  return showCardActions(
    context,
    title: entry.snapshot.title,
    coverUrl: entry.snapshot.coverUrl.isEmpty
        ? (entry.snapshot.bannerUrl ?? '')
        : entry.snapshot.coverUrl,
    subtitle: entry.section.label(l10n),
    actions: <CardAction>[
      CardAction(
        icon: AppIcons.info,
        label: l10n.detailsAction,
        onSelected: () => _openDetails(context, entry.snapshot),
      ),
      CardAction(
        icon: AppIcons.arrowsLeftRight,
        label: l10n.moveToSection,
        onSelected: () => showLibrarySheet(context, entry.snapshot),
      ),
      CardAction(
        icon: AppIcons.trash,
        label: l10n.removeFromLibrary,
        destructive: true,
        onSelected: () => _removeFromLibrary(context, ref, entry),
      ),
      CardAction(
        icon: AppIcons.downloadSimple,
        label: l10n.downloadAction,
        onSelected: () => _download(context, ref, entry.snapshot),
      ),
      if (onSelect != null)
        CardAction(
          icon: AppIcons.checkSquare,
          label: l10n.selectAction,
          onSelected: onSelect,
        ),
      CardAction(
        icon: AppIcons.copy,
        label: l10n.copyTitleAction,
        onSelected: () => copyAnimeTitle(context, entry.snapshot.title),
      ),
    ],
  );
}

/// One downloaded episode: play it, delete the file, or open the title.
Future<void> showDownloadRowActions(
  BuildContext context,
  DownloadItem item, {
  required Future<void> Function(DownloadItem item) onDelete,
}) {
  final AppLocalizations l10n = AppLocalizations.of(context);

  return showCardActions(
    context,
    title: item.anime.title,
    coverUrl: item.anime.coverUrl,
    subtitle: l10n.episodeBadge(item.episodeNumber),
    actions: <CardAction>[
      CardAction(
        icon: AppIcons.playFill,
        label: l10n.play,
        onSelected: () => context.push<void>(
          '/watch/${item.episodeRef.opaque}',
          extra: PlayerLaunch(
            anime: item.anime,
            episodeRef: item.episodeRef,
            episodeNumber: item.episodeNumber,
          ),
        ),
      ),
      CardAction(
        icon: AppIcons.trash,
        label: l10n.deleteDownloadAction,
        destructive: true,
        onSelected: () => onDelete(item),
      ),
      CardAction(
        icon: AppIcons.info,
        label: l10n.detailsAction,
        onSelected: () => _openDetails(context, item.anime),
      ),
    ],
  );
}

// ---------------------------------------------------------------------------
// The actions themselves. Each one is guarded: a failure is a toast, never a
// crash, and none of them keeps the page hostage.

LibraryEntry? _saved(WidgetRef ref, AnimeRef animeRef) {
  final List<LibraryEntry> entries =
      ref.read(libraryEntriesProvider).asData?.value ?? const <LibraryEntry>[];
  for (final LibraryEntry entry in entries) {
    if (entry.animeRef == animeRef) return entry;
  }
  return null;
}

bool _isWatched(WidgetRef ref, String episodeKey) {
  final List<WatchProgress> items =
      ref.read(watchProgressProvider).asData?.value ?? const <WatchProgress>[];
  for (final WatchProgress item in items) {
    if (item.episodeRef.opaque == episodeKey) return item.isWatched;
  }
  return false;
}

void _openDetails(BuildContext context, AnimeSummary anime) {
  AppNavigation.pushOnce(context, '/anime/${anime.ref.opaque}', extra: anime);
}

void _watch(BuildContext context, LatestEpisode item) {
  AppNavigation.pushOnce(
    context,
    '/watch/${item.episodeRef.opaque}',
    extra: PlayerLaunch(
      anime: item.anime,
      episodeRef: item.episodeRef,
      episodeNumber: item.episodeNumber,
    ),
  );
}

Future<void> _library(
  BuildContext context,
  WidgetRef ref,
  AnimeSummary anime,
  LibraryEntry? saved,
) async {
  if (saved != null) {
    await _removeFromLibrary(context, ref, saved);
    return;
  }
  final AppLocalizations l10n = AppLocalizations.of(context);
  final LibraryRepository repository = ref.read(libraryRepositoryProvider);
  const LibrarySection section = LibrarySection.watching;
  try {
    await repository.add(anime, section);
    if (context.mounted) {
      AppToast.success(context, l10n.libraryAddedTo(section.label(l10n)));
    }
  } on Object {
    if (context.mounted) {
      AppToast.error(context, l10n.librarySaveFailed);
    }
  }
}

Future<void> _removeFromLibrary(
  BuildContext context,
  WidgetRef ref,
  LibraryEntry entry,
) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final LibraryRepository repository = ref.read(libraryRepositoryProvider);
  try {
    await repository.remove(entry.animeRef);
    if (!context.mounted) return;
    AppToast.undo(
      context,
      l10n.libraryRemoved,
      actionLabel: l10n.undo,
      onAction: () => unawaited(repository.add(entry.snapshot, entry.section)),
    );
  } on Object {
    if (context.mounted) AppToast.error(context, l10n.actionFailed);
  }
}

Future<void> _markWatched(
  WidgetRef ref,
  LatestEpisode item, {
  required bool watched,
}) async {
  final WatchProgressRepository repository = ref.read(
    watchProgressRepositoryProvider,
  );
  final List<WatchProgress> items =
      ref.read(watchProgressProvider).asData?.value ?? const <WatchProgress>[];
  WatchProgress? existing;
  for (final WatchProgress progress in items) {
    if (progress.episodeRef.opaque == item.episodeRef.opaque) {
      existing = progress;
      break;
    }
  }
  final WatchProgress base =
      existing ??
      WatchProgress(
        animeRef: item.animeRef,
        episodeRef: item.episodeRef,
        episodeNumber: item.episodeNumber,
        positionMs: 0,
        durationMs: 0,
        isWatched: false,
        updatedAt: DateTime.now(),
        animeTitle: item.animeTitle,
        coverUrl: item.coverUrl,
      );
  final int duration = base.durationMs;
  await repository.save(
    base.copyWith(
      isWatched: watched,
      positionMs: watched ? (duration > 0 ? duration : base.positionMs) : 0,
      updatedAt: DateTime.now(),
    ),
  );
}

/// Reads the episode list only when the download is actually asked for, so a
/// long press never spends a request.
Future<void> _download(
  BuildContext context,
  WidgetRef ref,
  AnimeSummary anime, {
  EpisodeRef? only,
  int? onlyNumber,
}) async {
  // Keep the work alive after the popup closes: fall back to the app
  // navigator's context if the originating one is no longer mounted.
  BuildContext host() =>
      context.mounted ? context : (appNavigatorKey.currentContext ?? context);
  final AppLocalizations l10n = AppLocalizations.of(host());
  try {
    final List<Episode> episodes = await ref.read(
      animeEpisodesProvider(anime.ref).future,
    );
    final BuildContext live = host();
    if (!live.mounted) return;
    if (only != null) {
      Episode? match;
      for (final Episode episode in episodes) {
        if (episode.ref.opaque == only.opaque) {
          match = episode;
          break;
        }
      }
      // The feed's handle can differ from the one the episode list returns;
      // the number is the one thing both always carry.
      if (match == null && onlyNumber != null) {
        for (final Episode episode in episodes) {
          if (episode.number == onlyNumber) {
            match = episode;
            break;
          }
        }
      }
      // The feed can publish an episode its own list no longer carries, and
      // the list can come back empty while the feed still works. The feed's
      // reference is enough to queue the download, so it is the last resort.
      final Episode chosen =
          match ?? Episode(ref: only, number: onlyNumber ?? 0);
      await showDownloadOptionsSheet(
        host(),
        anime: anime,
        episodes: <Episode>[chosen],
      );
      return;
    }
    if (episodes.isEmpty) {
      AppToast.error(host(), l10n.actionFailed);
      return;
    }
    await showDownloadSelectionSheet(host(), anime, episodes);
  } on Object catch (error) {
    final BuildContext live = host();
    if (live.mounted) {
      AppToast.error(
        live,
        toastFailureMessage(l10n, toastFailureFrom(error)),
      );
    }
  }
}

Future<void> _share(AppLocalizations l10n, String title) async {
  try {
    await SharePlus.instance.share(
      ShareParams(text: l10n.shareText(isolatedTitle(title))),
    );
  } on Object {
    // Sharing is an extra; the app stays where it is.
  }
}
