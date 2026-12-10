import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/theme/app_density.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/card_actions.dart';
import 'package:anilord/core/widgets/app_network_image.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/core/widgets/feedback_states.dart';
import 'package:anilord/core/widgets/selection_mode.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/downloads/domain/download_queue.dart';
import 'package:anilord/features/player/domain/player_launch.dart';
import 'package:anilord/features/settings/data/cache_manager.dart';

/// The downloaded episodes: what is running now and what is ready offline.
class DownloadsScreen extends ConsumerStatefulWidget {
  const DownloadsScreen({super.key});

  @override
  ConsumerState<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends ConsumerState<DownloadsScreen> {
  int _segment = 0;

  /// The finished episodes picked for a bulk delete, by download id.
  final Set<String> _selected = <String>{};

  bool get _selecting => _selected.isNotEmpty;

  /// The cross on a running download stops it and drops its files — it never
  /// queues the episode again, which is what made the button look dead.
  Future<void> _cancel(DownloadItem item) async {
    final DownloadService service = await ref.read(
      downloadServiceProvider.future,
    );
    await service.cancel(item.id);
  }

  /// Deleting a finished episode still offers the short undo, which is the one
  /// place a download is started again from this page.
  Future<void> _delete(DownloadItem item) async {
    final DownloadService service = await ref.read(
      downloadServiceProvider.future,
    );
    await service.delete(item.id);
    if (!mounted) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    AppToast.show(
      context,
      l10n.downloadDeleted,
      actionLabel: l10n.downloadUndo,
      onAction: () => service.start(
        anime: item.anime,
        episode: Episode(
          ref: item.episodeRef,
          number: item.episodeNumber,
          title: item.episodeTitle,
        ),
      ),
    );
  }

  void _toggleSelected(DownloadItem item) {
    setState(() {
      if (!_selected.remove(item.id)) _selected.add(item.id);
    });
  }

  void _startSelection(DownloadItem item) {
    setState(() => _selected.add(item.id));
  }

  void _clearSelection() {
    if (_selected.isEmpty) return;
    setState(_selected.clear);
  }

  void _selectSegment(int value) {
    if (value == _segment) return;
    _clearSelection();
    setState(() => _segment = value);
  }

  Future<void> _deleteSelected() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await AppSheets.dialog<bool>(
      context,
      title: l10n.deleteSelectedTitle,
      message: l10n.deleteSelectedBody(_selected.length),
      secondaryLabel: l10n.cancel,
      secondaryValue: false,
      primaryLabel: l10n.downloadDelete,
      primaryValue: true,
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    final DownloadService service = await ref.read(
      downloadServiceProvider.future,
    );
    final List<String> ids = <String>[..._selected];
    for (final String id in ids) {
      await service.delete(id);
    }
    if (!mounted) return;
    _clearSelection();
    AppToast.show(context, l10n.downloadDeleted);
  }

  Widget _selectionHeader(
    ThemeData theme,
    ColorScheme scheme,
    AppLocalizations l10n,
  ) {
    return Row(
      children: <Widget>[
        IconButton(
          onPressed: _clearSelection,
          tooltip: l10n.cancel,
          icon: const Icon(PhosphorIconsRegular.x, size: 22),
        ),
        Expanded(
          child: Text(
            l10n.selectionCount(_selected.length),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        IconButton(
          onPressed: _deleteSelected,
          tooltip: l10n.downloadDelete,
          icon: const Icon(PhosphorIconsRegular.trash, size: 21),
          color: scheme.error,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<List<DownloadItem>> async = ref.watch(
      downloadItemsProvider,
    );
    final List<DownloadItem> items =
        async.asData?.value ?? const <DownloadItem>[];

    final List<DownloadItem> active = <DownloadItem>[
      for (final DownloadItem item in items)
        if (!item.isCompleted) item,
    ];
    final List<DownloadItem> completed = <DownloadItem>[
      for (final DownloadItem item in items)
        if (item.isCompleted) item,
    ];
    active.sort(
      (DownloadItem a, DownloadItem b) =>
          a.episodeNumber.compareTo(b.episodeNumber),
    );

    final bool anyActive = active.any(
      (DownloadItem item) => item.status.isRunning || item.status.isWaiting,
    );
    final bool anyPaused = active.any(
      (DownloadItem item) =>
          item.status == DownloadStatus.paused || item.status.isWaiting,
    );
    final bool anyFailed = active.any(
      (DownloadItem item) => item.status == DownloadStatus.failed,
    );

    return PopScope(
      // The back gesture leaves selection mode before it leaves the page.
      canPop: !_selecting,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) _clearSelection();
      },
      child: Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.xs,
                AppSpacing.xs,
                AppSpacing.xs,
                0,
              ),
              child: _selecting
                  ? _selectionHeader(theme, scheme, l10n)
                  : Row(
                children: <Widget>[
                  IconButton(
                    onPressed: () => context.pop(),
                    tooltip: l10n.backLabel,
                    icon: Icon(
                      Directionality.of(context) == TextDirection.rtl
                          ? PhosphorIconsRegular.caretRight
                          : PhosphorIconsRegular.caretLeft,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      l10n.downloadsTitle,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (anyActive)
                    IconButton(
                      onPressed: () async {
                        final DownloadService service = await ref.read(
                          downloadServiceProvider.future,
                        );
                        await service.pauseAll();
                        if (!context.mounted) return;
                        _message(l10n.downloadPausedAll);
                      },
                      tooltip: l10n.downloadsPauseAll,
                      icon: const Icon(PhosphorIconsRegular.pauseCircle),
                    ),
                  if (anyPaused)
                    IconButton(
                      onPressed: () async {
                        final DownloadService service = await ref.read(
                          downloadServiceProvider.future,
                        );
                        await service.resumeAll();
                      },
                      tooltip: l10n.downloadsResumeAll,
                      icon: const Icon(PhosphorIconsRegular.playCircle),
                    ),
                  if (anyFailed)
                    IconButton(
                      onPressed: () async {
                        final DownloadService service = await ref.read(
                          downloadServiceProvider.future,
                        );
                        await service.retryAll();
                      },
                      tooltip: l10n.downloadRetryAll,
                      icon: const Icon(PhosphorIconsRegular.arrowClockwise),
                    ),
                ],
              ),
            ),
            const _StorageSummary(),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.md,
              ),
              child: _Segments(
                selected: _segment,
                onChanged: _selectSegment,
                labels: <String>[
                  l10n.downloadsTabActive,
                  l10n.downloadsTabCompleted,
                ],
              ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: AppDurations.fast,
                switchInCurve: AppCurves.standard,
                switchOutCurve: AppCurves.standard,
                child: _segment == 0
                    ? _ActiveList(
                        key: const ValueKey<String>('active'),
                        items: active,
                        onDelete: _cancel,
                      )
                    : _CompletedList(
                        key: const ValueKey<String>('completed'),
                        items: completed,
                        onDelete: _delete,
                        selected: _selected,
                        selecting: _selecting,
                        onToggle: _toggleSelected,
                        onSelectMode: _startSelection,
                      ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  void _message(String text) => AppToast.show(context, text);
}


class _StorageSummary extends ConsumerWidget {
  const _StorageSummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final int used = ref.watch(downloadBytesProvider).asData?.value ?? 0;
    final int free = ref.watch(downloadsFreeSpaceProvider).asData?.value ?? 0;
    final int total = used + free;

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Container(
        padding: const EdgeInsetsDirectional.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: theme.brightness == Brightness.dark
              ? scheme.surfaceContainerHigh
              : scheme.surfaceContainerLow,
          borderRadius: AppRadii.largeShape,
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.16),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  PhosphorIconsRegular.hardDrives,
                  size: 17,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    l10n.downloadsStorageSummary(
                      formatBytes(context, used),
                      formatBytes(context, free),
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            ClipRRect(
              borderRadius: AppRadii.pillShape,
              child: LinearProgressIndicator(
                value: total > 0 ? (used / total).clamp(0, 1) : 0,
                minHeight: 3,
                backgroundColor: scheme.surfaceContainerHighest,
                color: scheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A bar that glides to each new value instead of restarting from zero, so a
/// download moves in one continuous sweep.
class _SmoothProgress extends StatelessWidget {
  const _SmoothProgress({
    required this.value,
    required this.color,
    required this.track,
  });

  final double value;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) {
    final double target = value.clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target),
      duration: const Duration(milliseconds: 420),
      curve: Curves.linear,
      builder: (BuildContext context, double progress, Widget? child) =>
          ClipRRect(
            borderRadius: AppRadii.pillShape,
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              backgroundColor: track,
              color: color,
            ),
          ),
    );
  }
}

class _Segments extends StatelessWidget {
  const _Segments({
    required this.selected,
    required this.onChanged,
    required this.labels,
  });

  final int selected;
  final ValueChanged<int> onChanged;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: AppRadii.pillShape,
      ),
      child: Row(
        children: <Widget>[
          for (int index = 0; index < labels.length; index++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(index),
                child: AnimatedContainer(
                  duration: AppDurations.fast,
                  curve: AppCurves.standard,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected == index
                        ? scheme.surface
                        : Colors.transparent,
                    borderRadius: AppRadii.pillShape,
                  ),
                  child: Text(
                    labels[index],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: selected == index
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                      fontWeight: selected == index
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ActiveList extends ConsumerWidget {
  const _ActiveList({required this.items, required this.onDelete, super.key});

  final List<DownloadItem> items;
  final Future<void> Function(DownloadItem) onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (items.isEmpty) {
      return AppEmptyState(
        icon: PhosphorIconsRegular.downloadSimple,
        message: l10n.downloadsEmptyActive,
      );
    }
    return ListView.separated(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.xl,
      ),
      itemCount: items.length,
      separatorBuilder: (BuildContext context, int index) =>
          const SizedBox(height: AppSpacing.md),
      itemBuilder: (BuildContext context, int index) =>
          _ActiveRow(item: items[index], onDelete: onDelete),
    );
  }
}

class _ActiveRow extends ConsumerWidget {
  const _ActiveRow({required this.item, required this.onDelete});

  final DownloadItem item;
  final Future<void> Function(DownloadItem) onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final double ratio = MediaQuery.devicePixelRatioOf(context);
    final bool running = item.status == DownloadStatus.downloading;
    final bool failed = item.status == DownloadStatus.failed;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.small),
          child: SizedBox(
            width: 46,
            height: 66,
            child: AppNetworkImage(
              url: item.anime.coverUrl,
              radius: 0,
              cacheWidth: (46 * ratio).round(),
              cacheHeight: (66 * ratio).round(),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                item.anime.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.anime.type == AnimeType.movie
                    ? l10n.typeMovie
                    : l10n.downloadEpisodeLine(item.episodeNumber, item.quality),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              _SmoothProgress(
                value: item.progress,
                color: failed ? scheme.error : scheme.primary,
                track: scheme.surfaceContainerHighest,
              ),
              const SizedBox(height: 4),
              Text(
                failed
                    ? (item.failure ?? l10n.downloadFailed)
                    : _statusLine(context, ref, l10n, running),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: failed ? scheme.error : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        IconButton(
          tooltip: running ? l10n.downloadPause : l10n.downloadResume,
          visualDensity: VisualDensity.compact,
          onPressed: () async {
            final DownloadService service = await ref.read(
              downloadServiceProvider.future,
            );
            if (running) {
              await service.pause(item.id);
            } else {
              await service.resume(item.id);
            }
          },
          icon: Icon(
            running ? PhosphorIconsRegular.pause : PhosphorIconsRegular.play,
            size: 19,
          ),
        ),
        IconButton(
          tooltip: l10n.downloadCancel,
          visualDensity: VisualDensity.compact,
          onPressed: () => onDelete(item),
          icon: const Icon(PhosphorIconsRegular.x, size: 19),
        ),
      ],
    );
  }

  String _statusLine(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    bool running,
  ) {
    if (item.status == DownloadStatus.paused) return l10n.downloadPaused;
    if (item.status == DownloadStatus.queued) {
      final List<DownloadItem> items =
          ref.watch(downloadItemsProvider).asData?.value ??
          const <DownloadItem>[];
      final int position = DownloadQueue.positionOf(item, items);
      return position > 0
          ? l10n.downloadQueuePosition(position)
          : l10n.downloadQueued;
    }
    if (item.status == DownloadStatus.preparing) return l10n.downloadPreparing;
    if (item.status.isWaiting) {
      return switch (item.status) {
        DownloadStatus.waitingForNetwork => l10n.downloadWaitingConnection,
        DownloadStatus.waitingForCharging => l10n.downloadWaitingCharging,
        DownloadStatus.waitingForBattery => l10n.downloadWaitingBattery,
        DownloadStatus.waitingForStorage => l10n.downloadWaitingStorage,
        _ => l10n.downloadWaitingWifi,
      };
    }
    if (item.status == DownloadStatus.cancelled) return l10n.downloadFailed;
    final String done = formatBytes(context, item.downloadedBytes);
    final String total = item.totalBytes > 0
        ? formatBytes(context, item.totalBytes)
        : formatBytes(context, item.downloadedBytes);
    final String size = l10n.downloadOfTotal(done, total);
    if (!running || item.speed <= 0) return size;
    final String speed = formatBytes(context, item.speed);
    return '$size • ${l10n.downloadSpeedLabel(speed)}';
  }
}

class _CompletedList extends ConsumerWidget {
  const _CompletedList({
    required this.items,
    required this.onDelete,
    required this.selected,
    required this.selecting,
    required this.onToggle,
    required this.onSelectMode,
    super.key,
  });

  final List<DownloadItem> items;
  final Future<void> Function(DownloadItem) onDelete;
  final Set<String> selected;
  final bool selecting;
  final ValueChanged<DownloadItem> onToggle;
  final ValueChanged<DownloadItem> onSelectMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (items.isEmpty) {
      return AppEmptyState(
        icon: PhosphorIconsRegular.checkCircle,
        message: l10n.downloadsEmptyCompleted,
      );
    }

    final Map<String, List<DownloadItem>> groups =
        <String, List<DownloadItem>>{};
    for (final DownloadItem item in items) {
      groups
          .putIfAbsent(item.episodeRef.anime.opaque, () => <DownloadItem>[])
          .add(item);
    }
    final List<String> keys = groups.keys.toList(growable: false);

    return ListView.builder(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.xl,
      ),
      itemCount: keys.length,
      itemBuilder: (BuildContext context, int index) {
        final List<DownloadItem> group = groups[keys[index]]!
          ..sort(
            (DownloadItem a, DownloadItem b) =>
                a.episodeNumber.compareTo(b.episodeNumber),
          );
        return Padding(
          padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.md),
          child: _Group(
            anime: group.first.anime,
            items: group,
            onDelete: onDelete,
            selected: selected,
            selecting: selecting,
            onToggle: onToggle,
            onSelectMode: onSelectMode,
          ),
        );
      },
    );
  }
}

class _Group extends ConsumerWidget {
  const _Group({
    required this.anime,
    required this.items,
    required this.onDelete,
    required this.selected,
    required this.selecting,
    required this.onToggle,
    required this.onSelectMode,
  });

  final AnimeSummary anime;
  final List<DownloadItem> items;
  final Future<void> Function(DownloadItem) onDelete;
  final Set<String> selected;
  final bool selecting;
  final ValueChanged<DownloadItem> onToggle;
  final ValueChanged<DownloadItem> onSelectMode;

  Future<void> _deleteGroup(BuildContext context, WidgetRef ref) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await AppSheets.dialog<bool>(
      context,
      title: l10n.downloadDeleteGroupTitle,
      message: l10n.downloadDeleteGroupBody(items.length, anime.title),
      secondaryLabel: l10n.cancel,
      secondaryValue: false,
      primaryLabel: l10n.downloadDelete,
      primaryValue: true,
      destructive: true,
    );
    if (confirmed != true) return;
    final DownloadService service = await ref.read(
      downloadServiceProvider.future,
    );
    await service.deleteGroup(AnimeRef.parse(anime.ref.opaque) ?? anime.ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final double ratio = MediaQuery.devicePixelRatioOf(context);
    final int bytes = items.fold<int>(
      0,
      (int total, DownloadItem item) => total + item.downloadedBytes,
    );

    return Container(
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark
            ? scheme.surfaceContainerHigh
            : scheme.surfaceContainerLow,
        borderRadius: AppRadii.largeShape,
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.16),
        ),
      ),
      child: ClipRRect(
        borderRadius: AppRadii.largeShape,
        child: Theme(
          data: theme.copyWith(dividerColor: Colors.transparent),
          child: GestureDetector(
            onLongPress: () => _deleteGroup(context, ref),
            child: ExpansionTile(
              tilePadding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.sm,
                AppSpacing.xxs,
                AppSpacing.sm,
                AppSpacing.xxs,
              ),
              childrenPadding: EdgeInsets.zero,
              shape: const Border(),
              collapsedShape: const Border(),
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.small),
                child: SizedBox(
                  width: 38,
                  height: 54,
                  child: AppNetworkImage(
                    url: anime.coverUrl,
                    radius: 0,
                    cacheWidth: (38 * ratio).round(),
                    cacheHeight: (54 * ratio).round(),
                  ),
                ),
              ),
              title: Text(
                anime.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                l10n.downloadsGroupCount(
                  items.length,
                  formatBytes(context, bytes),
                ),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              children: <Widget>[
                for (final DownloadItem item in items)
                  _EpisodeRow(
                    item: item,
                    onDelete: onDelete,
                    selected: selected.contains(item.id),
                    selecting: selecting,
                    onToggle: onToggle,
                    onSelectMode: onSelectMode,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EpisodeRow extends ConsumerWidget {
  const _EpisodeRow({
    required this.item,
    required this.onDelete,
    required this.selected,
    required this.selecting,
    required this.onToggle,
    required this.onSelectMode,
  });

  final DownloadItem item;
  final Future<void> Function(DownloadItem) onDelete;
  final bool selected;
  final bool selecting;
  final ValueChanged<DownloadItem> onToggle;
  final ValueChanged<DownloadItem> onSelectMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);

    return Dismissible(
      key: ValueKey<String>('download-${item.id}'),
      direction: DismissDirection.horizontal,
      onDismissed: (DismissDirection direction) => onDelete(item),
      background: Container(
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsetsDirectional.only(start: AppSpacing.lg),
        color: scheme.error.withValues(alpha: 0.14),
        child: Icon(PhosphorIconsRegular.trash, color: scheme.error, size: 19),
      ),
      child: InkWell(
        onTap: () {
          if (selecting) {
            onToggle(item);
          } else {
            context.push<void>(
              '/watch/${item.episodeRef.opaque}',
              extra: PlayerLaunch(
                anime: item.anime,
                episodeRef: item.episodeRef,
              ),
            );
          }
        },
        onLongPress: () {
          unawaited(cardLongPressHaptic());
          if (selecting) {
            onToggle(item);
          } else {
            onSelectMode(item);
          }
        },
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            AppSpacing.md,
            DensityTokens.of(
              ref.watch(appSettingsProvider).density,
            ).episodeRowPadding,
            AppSpacing.md,
            DensityTokens.of(
              ref.watch(appSettingsProvider).density,
            ).episodeRowPadding,
          ),
          child: Row(
            children: <Widget>[
              if (selecting)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    end: AppSpacing.sm,
                  ),
                  child: SelectionMark(selected: selected),
                )
              else
                Icon(
                  PhosphorIconsFill.checkCircle,
                  size: 17,
                  color: scheme.primary,
                ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.anime.type == AnimeType.movie
                          ? l10n.typeMovie
                          : l10n.downloadEpisodeLine(
                              item.episodeNumber,
                              item.quality,
                            ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                    if (item.episodeTitle != null &&
                        item.episodeTitle!.trim().isNotEmpty)
                      Text(
                        item.episodeTitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                formatBytes(context, item.downloadedBytes),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              IconButton(
                tooltip: l10n.downloadDelete,
                visualDensity: VisualDensity.compact,
                onPressed: () => onDelete(item),
                icon: const Icon(PhosphorIconsRegular.trash, size: 17),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
