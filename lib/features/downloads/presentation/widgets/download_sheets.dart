import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_options_sheet.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_selection_sheet.dart';

Future<T?> _sheet<T>(
  BuildContext context,
  String title,
  List<Widget> children, {
  String? subtitle,
}) {
  return AppSheets.show<T>(
    context,
    title: title,
    subtitle: subtitle,
    children: children,
  );
}

Widget _option(
  BuildContext context, {
  required IconData icon,
  required String label,
  required VoidCallback onTap,
  bool destructive = false,
}) {
  final ThemeData theme = Theme.of(context);
  final ColorScheme scheme = theme.colorScheme;
  final Color color = destructive ? scheme.error : scheme.onSurface;

  return InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.sm + AppSpacing.xxs,
        AppSpacing.lg,
        AppSpacing.sm + AppSpacing.xxs,
      ),
      child: Row(
        children: <Widget>[
          Icon(
            icon,
            size: 19,
            color: destructive ? scheme.error : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyLarge?.copyWith(color: color),
            ),
          ),
        ],
      ),
    ),
  );
}

Future<DownloadService> _serviceOf(WidgetRef ref) =>
    ref.read(downloadServiceProvider.future);

/// «فيلم» for a film, the episode line for a series.
String downloadLineLabel(AppLocalizations l10n, DownloadItem item) =>
    item.anime.type == AnimeType.movie
    ? l10n.typeMovie
    : l10n.downloadEpisodeLine(item.episodeNumber, item.quality);

void showDownloadProgressHint(BuildContext context, DownloadItem item) {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final AppNumbers numbers = appNumbersOf(context);
  AppToast.show(
    context,
    '${numbers.text(downloadLineLabel(l10n, item))}'
    ' • ${numbers.percent(item.progress.clamp(0, 1))}',
  );
}

/// Shown while an item downloads: pause or cancel it.
Future<void> showActiveDownloadSheet(
  BuildContext context,
  WidgetRef ref,
  DownloadItem item,
) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  await _sheet<void>(
    context,
    downloadLineLabel(l10n, item),
    <Widget>[
      _option(
        context,
        icon: PhosphorIconsRegular.pause,
        label: l10n.downloadPause,
        onTap: () {
          Navigator.of(context).pop();
          unawaited(
            _serviceOf(ref).then((DownloadService s) => s.pause(item.id)),
          );
        },
      ),
      _option(
        context,
        icon: PhosphorIconsRegular.x,
        label: l10n.downloadCancel,
        destructive: true,
        onTap: () {
          Navigator.of(context).pop();
          unawaited(
            _serviceOf(ref).then((DownloadService s) => s.cancel(item.id)),
          );
        },
      ),
    ],
    subtitle: item.anime.title,
  );
}

/// Shown for a paused, queued or waiting item.
Future<void> showDownloadItemSheet(
  BuildContext context,
  WidgetRef ref,
  DownloadItem item,
) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  await _sheet<void>(
    context,
    downloadLineLabel(l10n, item),
    <Widget>[
      _option(
        context,
        icon: PhosphorIconsRegular.play,
        label: l10n.downloadResume,
        onTap: () {
          Navigator.of(context).pop();
          unawaited(
            _serviceOf(ref).then((DownloadService s) => s.resume(item.id)),
          );
        },
      ),
      if (item.status == DownloadStatus.queued || item.status.isWaiting)
        _option(
          context,
          icon: PhosphorIconsRegular.arrowLineUp,
          label: l10n.downloadStartNow,
          onTap: () {
            Navigator.of(context).pop();
            unawaited(
              _serviceOf(ref).then((DownloadService s) => s.moveToFront(item.id)),
            );
          },
        ),
      _option(
        context,
        icon: PhosphorIconsRegular.trash,
        label: l10n.downloadCancel,
        destructive: true,
        onTap: () {
          Navigator.of(context).pop();
          unawaited(
            _serviceOf(ref).then((DownloadService s) => s.cancel(item.id)),
          );
        },
      ),
    ],
    subtitle: item.anime.title,
  );
}

/// Shown for a completed item: play it offline or delete it.
Future<void> showCompletedDownloadSheet(
  BuildContext context,
  WidgetRef ref,
  DownloadItem item,
) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final bool? action = await _sheet<bool>(
    context,
    downloadLineLabel(l10n, item),
    <Widget>[
      _option(
        context,
        icon: PhosphorIconsRegular.playCircle,
        label: l10n.downloadPlay,
        onTap: () => Navigator.of(context).pop(true),
      ),
      _option(
        context,
        icon: PhosphorIconsRegular.trash,
        label: l10n.downloadDelete,
        destructive: true,
        onTap: () => Navigator.of(context).pop(false),
      ),
    ],
    subtitle: item.anime.title,
  );
  if (!context.mounted) return;

  if (action == true) {
    await context.push<void>(
      '/watch/${item.episodeRef.opaque}?offline=1',
      extra: item,
    );
    return;
  }
  if (action == false) {
    final bool deleted = await _deleteWithUndo(context, ref, item);
    if (!deleted) return;
  }
}

/// The menu behind the round download action of the details page.
Future<void> showEpisodeDownloadMenu(
  BuildContext context,
  AnimeSummary anime,
  List<Episode> episodes,
  int? resumeNumber,
) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  if (episodes.isEmpty) return;

  final int start = episodes.indexWhere(
    (Episode episode) =>
        episode.number >= (resumeNumber ?? episodes.first.number),
  );
  final int from = start < 0 ? 0 : start;
  final List<Episode> remaining = episodes.sublist(from);

  final int? pick = await _sheet<int>(context, l10n.downloadAction, <Widget>[
    if (remaining.isNotEmpty)
      _option(
        context,
        icon: PhosphorIconsRegular.downloadSimple,
        label: l10n.downloadNext,
        onTap: () => Navigator.of(context).pop(1),
      ),
    if (remaining.length >= 3)
      _option(
        context,
        icon: PhosphorIconsRegular.downloadSimple,
        label: l10n.downloadNextThree,
        onTap: () => Navigator.of(context).pop(3),
      ),
    if (remaining.length >= 5)
      _option(
        context,
        icon: PhosphorIconsRegular.downloadSimple,
        label: l10n.downloadNextFive,
        onTap: () => Navigator.of(context).pop(5),
      ),
    if (remaining.length > 1)
      _option(
        context,
        icon: PhosphorIconsRegular.downloadSimple,
        label: l10n.downloadRemaining,
        onTap: () => Navigator.of(context).pop(remaining.length),
      ),
    _option(
      context,
      icon: PhosphorIconsRegular.listChecks,
      label: l10n.downloadSelectEpisodes,
      onTap: () => Navigator.of(context).pop(-1),
    ),
  ], subtitle: anime.title);
  if (pick == null || !context.mounted) return;
  if (pick < 0) {
    await showDownloadSelectionSheet(
      context,
      anime,
      episodes,
      resumeNumber: resumeNumber,
    );
    return;
  }
  unawaited(_enqueue(context, anime, remaining.take(pick).toList()));
}

/// A film has one file, so it goes straight to its download options instead of
/// an episode picker.
Future<void> showMovieDownloadMenu(
  BuildContext context,
  AnimeSummary anime,
  Episode episode,
) => _enqueue(context, anime, <Episode>[episode]);

/// Confirms and starts the whole visible range of episodes.
Future<void> showDownloadAllRange(
  BuildContext context,
  AnimeSummary anime,
  List<Episode> episodes,
) async {
  if (episodes.isEmpty) return;
  final AppLocalizations l10n = AppLocalizations.of(context);

  final bool? confirmed = await AppSheets.dialog<bool>(
    context,
    title: l10n.downloadAllTitle,
    message: l10n.downloadAllBody(episodes.length),
    secondaryLabel: l10n.cancel,
    secondaryValue: false,
    primaryLabel: l10n.downloadAll,
    primaryValue: true,
  );
  if (confirmed != true || !context.mounted) return;
  unawaited(_enqueue(context, anime, episodes));
}

/// Opens the download options of the chosen episodes; the popup itself queues
/// them with the quality and names the user confirms.
Future<void> _enqueue(
  BuildContext context,
  AnimeSummary anime,
  List<Episode> episodes,
) async {
  await showDownloadOptionsSheet(
    context,
    anime: anime,
    episodes: episodes,
  );
}

/// Deletes one download and offers a short undo that restores it.
Future<bool> _deleteWithUndo(
  BuildContext context,
  WidgetRef ref,
  DownloadItem item,
) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final DownloadService service = await ref.read(
    downloadServiceProvider.future,
  );
  await service.delete(item.id);
  if (!context.mounted) return false;

  AppToast.show(
    context,
    l10n.downloadDeleted,
    actionLabel: l10n.downloadUndo,
    onAction: () => unawaited(
      service.start(
        anime: item.anime,
        episode: Episode(
          ref: item.episodeRef,
          number: item.episodeNumber,
          title: item.episodeTitle,
        ),
      ),
    ),
  );
  return true;
}
