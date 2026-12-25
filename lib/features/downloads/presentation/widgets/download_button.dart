import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/downloads/presentation/download_actions.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_sheets.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_state_icon.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The trailing button of an episode tile: the shared download mark, with the
/// menu of the state it is in behind a tap.
class DownloadButton extends ConsumerWidget {
  const DownloadButton({
    required this.anime,
    required this.episode,
    this.size = 34,
    super.key,
  });

  final AnimeSummary anime;
  final Episode episode;
  final double size;

  DownloadItem? _item(List<DownloadItem> items) {
    for (final DownloadItem item in items) {
      if (item.episodeRef == episode.ref) return item;
    }
    return null;
  }

  /// Tap: quick download with the defaults from Settings.
  Future<void> _start(BuildContext context, WidgetRef ref) async {
    await downloadEpisodeTap(
      context: context,
      ref: ref,
      anime: anime,
      episodeRef: episode.ref,
      episodeNumber: episode.number,
      episodeTitle: episode.title,
      duration: episode.duration,
    );
  }

  /// Long press: the options popup with qualities and the editable name.
  Future<void> _options(BuildContext context, WidgetRef ref) async {
    await downloadEpisodeOptions(
      context: context,
      ref: ref,
      anime: anime,
      episodeRef: episode.ref,
      episodeNumber: episode.number,
      episodeTitle: episode.title,
      duration: episode.duration,
    );
  }

  VoidCallback? _onTap(
    BuildContext context,
    WidgetRef ref,
    DownloadItem? item,
  ) {
    if (item == null) return null;
    switch (item.status) {
      case DownloadStatus.downloading:
      case DownloadStatus.preparing:
      case DownloadStatus.queued:
        return () => showActiveDownloadSheet(context, ref, item);
      case DownloadStatus.waitingForWifi:
        return () => showDownloadItemSheet(context, ref, item);
      case DownloadStatus.paused:
        return () async {
          final DownloadService service = await ref.read(
            downloadServiceProvider.future,
          );
          await service.resume(item.id);
        };
      case DownloadStatus.completed:
        return () => showCompletedDownloadSheet(context, ref, item);
      case DownloadStatus.failed:
      case DownloadStatus.cancelled:
        return null;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<DownloadItem> items =
        ref.watch(downloadItemsProvider).asData?.value ??
        const <DownloadItem>[];
    final DownloadItem? item = _item(items);
    final AppLocalizations l10n = AppLocalizations.of(context);

    return DownloadStateIcon(
      item: item,
      size: size,
      idleTooltip: l10n.downloadAction,
      busyTooltip: l10n.downloadPreparing,
      completedTooltip: l10n.downloadOfflineReady,
      pausedTooltip: l10n.downloadPaused,
      waitingTooltip: l10n.downloadWaitingWifi,
      failedTooltip: l10n.downloadRetry,
      onIdle: () => _start(context, ref),
      onRetry: () => _start(context, ref),
      onLongPress: () => _options(context, ref),
      onTap: _onTap(context, ref, item),
    );
  }
}
