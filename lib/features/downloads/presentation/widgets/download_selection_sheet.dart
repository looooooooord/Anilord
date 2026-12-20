import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/downloads/domain/download_preferences.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_options_sheet.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

/// A full-height picker for «تنزيل الكل»: checkboxes, quick selections, a
/// quality choice and a sticky red button with the selected count.
Future<void> showDownloadSelectionSheet(
  BuildContext context,
  AnimeSummary anime,
  List<Episode> episodes, {
  int? resumeNumber,
}) {
  return AppSheets.show<void>(
    context,
    title: AppLocalizations.of(context).downloadAll,
    subtitle: anime.title,
    showHeader: false,
    scrollable: false,
    body: _SelectionSheet(
      anime: anime,
      episodes: episodes,
      resumeNumber: resumeNumber,
    ),
  );
}

class _SelectionSheet extends ConsumerStatefulWidget {
  const _SelectionSheet({
    required this.anime,
    required this.episodes,
    required this.resumeNumber,
  });

  final AnimeSummary anime;
  final List<Episode> episodes;
  final int? resumeNumber;

  @override
  ConsumerState<_SelectionSheet> createState() => _SelectionSheetState();
}

class _SelectionSheetState extends ConsumerState<_SelectionSheet> {
  final Set<String> _selected = <String>{};
  RangeValues? _range;
  bool _busy = false;

  late final List<Episode> _episodes = <Episode>[...widget.episodes]
    ..sort((Episode a, Episode b) => a.number.compareTo(b.number));

  @override
  void initState() {
    super.initState();
    final List<DownloadItem> items =
        ref.read(downloadItemsProvider).asData?.value ?? const <DownloadItem>[];
    for (final Episode episode in _episodes) {
      final bool taken = items.any(
        (DownloadItem item) =>
            item.episodeRef == episode.ref &&
            item.status != DownloadStatus.failed &&
            item.status != DownloadStatus.cancelled,
      );
      if (taken) _selected.add(episode.ref.opaque);
    }
  }

  Set<String> get _taken {
    final List<DownloadItem> items =
        ref.watch(downloadItemsProvider).asData?.value ??
        const <DownloadItem>[];
    return <String>{
      for (final DownloadItem item in items)
        if (item.status != DownloadStatus.failed &&
            item.status != DownloadStatus.cancelled)
          item.episodeRef.opaque,
    };
  }

  void _toggle(Episode episode, bool? value, Set<String> taken) {
    if (taken.contains(episode.ref.opaque)) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (value == true) {
        _selected.add(episode.ref.opaque);
      } else {
        _selected.remove(episode.ref.opaque);
      }
    });
  }

  void _selectAll() {
    final Set<String> taken = _taken;
    setState(() {
      _selected
        ..clear()
        ..addAll(
          _episodes
              .where((Episode e) => !taken.contains(e.ref.opaque))
              .map((Episode e) => e.ref.opaque),
        );
    });
  }

  void _selectUnwatched() {
    final Set<String> taken = _taken;
    setState(() {
      _selected.clear();
      for (final Episode episode in _episodes) {
        if (taken.contains(episode.ref.opaque)) continue;
        final bool watched =
            ref
                .read(watchProgressRepositoryProvider)
                .progress(episode.ref)
                ?.isWatched ??
            false;
        if (!watched) _selected.add(episode.ref.opaque);
      }
    });
  }

  void _selectCurrent() {
    final int from = widget.resumeNumber ?? _episodes.first.number;
    setState(() {
      _selected
        ..clear()
        ..addAll(
          _episodes
              .where((Episode e) => e.number >= from)
              .map((Episode e) => e.ref.opaque),
        );
    });
    _selectRange();
  }

  Future<void> _selectRange() async {
    final int first = _episodes.first.number;
    final int last = _episodes.last.number;
    setState(() {
      _range = _range ?? RangeValues(first.toDouble(), last.toDouble());
    });
  }

  void _applyRange(RangeValues values) {
    final Set<String> taken = _taken;
    setState(() {
      _range = values;
      _selected.clear();
      for (final Episode episode in _episodes) {
        if (taken.contains(episode.ref.opaque)) continue;
        if (episode.number >= values.start && episode.number <= values.end) {
          _selected.add(episode.ref.opaque);
        }
      }
    });
  }

  Future<void> _start(DownloadQuality quality) async {
    if (_selected.isEmpty || _busy) return;
    final List<Episode> chosen = <Episode>[
      for (final Episode episode in _episodes)
        if (_selected.contains(episode.ref.opaque)) episode,
    ];
    setState(() => _busy = true);
    // The options popup picks the quality and names for the chosen episodes.
    await showDownloadOptionsSheet(
      context,
      anime: widget.anime,
      episodes: chosen,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Set<String> taken = _taken;
    final DownloadPreferences prefs = ref.watch(downloadPreferencesProvider);

    return Column(
      children: <Widget>[
        const SizedBox(height: AppSpacing.sm),
        Container(
          width: 32,
          height: 4,
          decoration: BoxDecoration(
            color: scheme.outlineVariant,
            borderRadius: AppRadii.pillShape,
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.xs,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l10n.downloadSelectTitle,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                tooltip: l10n.cancel,
                icon: const Icon(PhosphorIconsRegular.x, size: 20),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: AppSpacing.lg,
            ),
            children: <Widget>[
              _chip(l10n.downloadSelectAll, _selectAll, scheme, theme),
              _chip(
                l10n.downloadSelectUnwatched,
                _selectUnwatched,
                scheme,
                theme,
              ),
              _chip(
                l10n.downloadSelectCurrentRange,
                _selectCurrent,
                scheme,
                theme,
              ),
              _chip(
                l10n.downloadSelectFromTo,
                () async {
                  await _selectRange();
                  final RangeValues? values = _range;
                  if (values == null) return;
                  setState(() => _applyRange(values));
                },
                scheme,
                theme,
              ),
            ],
          ),
        ),
        if (_range != null)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              0,
            ),
            child: Row(
              children: <Widget>[
                Text(
                  '${_range!.start.round()}',
                  style: theme.textTheme.labelMedium,
                ),
                Expanded(
                  child: RangeSlider(
                    values: _range!,
                    min: _episodes.first.number.toDouble(),
                    max: _episodes.last.number.toDouble(),
                    divisions: (_episodes.last.number - _episodes.first.number)
                        .clamp(1, 500),
                    onChanged: _applyRange,
                  ),
                ),
                Text(
                  '${_range!.end.round()}',
                  style: theme.textTheme.labelMedium,
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.sm,
              AppSpacing.sm,
              AppSpacing.sm,
              AppSpacing.md,
            ),
            itemCount: _episodes.length,
            itemBuilder: (BuildContext context, int index) {
              final Episode episode = _episodes[index];
              final bool disabled = taken.contains(episode.ref.opaque);
              final bool checked =
                  disabled || _selected.contains(episode.ref.opaque);
              return CheckboxListTile(
                value: checked,
                onChanged: disabled
                    ? null
                    : (bool? value) => _toggle(episode, value, taken),
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                title: Text(
                  l10n.episodeBadge(episode.number),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: disabled
                        ? scheme.onSurfaceVariant
                        : scheme.onSurface,
                  ),
                ),
                subtitle: episode.title == null || episode.title!.isEmpty
                    ? null
                    : Text(
                        episode.title!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                secondary: disabled
                    ? Icon(
                        PhosphorIconsFill.checkCircle,
                        size: 18,
                        color: scheme.primary,
                      )
                    : null,
              );
            },
          ),
        ),
        _QualityRow(
          quality: prefs.quality,
          onChanged: (DownloadQuality value) => ref
              .read(downloadPreferencesProvider.notifier)
              .update(prefs.copyWith(quality: value)),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.md,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    l10n.downloadSelectedCount(_selected.length),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                FilledButton.icon(
                  onPressed: _selected.isEmpty || _busy
                      ? null
                      : () => _start(prefs.quality),
                  icon: const Icon(
                    PhosphorIconsRegular.downloadSimple,
                    size: 17,
                  ),
                  label: Text(l10n.downloadSelectedCount(_selected.length)),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadii.pillShape,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _chip(
    String label,
    VoidCallback onTap,
    ColorScheme scheme,
    ThemeData theme,
  ) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
      child: ActionChip(
        onPressed: onTap,
        label: Text(label),
        backgroundColor: scheme.surfaceContainerHighest,
        side: BorderSide.none,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.pillShape),
        visualDensity: VisualDensity.compact,
        labelStyle: theme.textTheme.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _QualityRow extends StatelessWidget {
  const _QualityRow({required this.quality, required this.onChanged});

  final DownloadQuality quality;
  final ValueChanged<DownloadQuality> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.2)),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            PhosphorIconsRegular.gauge,
            size: 17,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            l10n.downloadSelectQuality,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          for (final DownloadQuality value in DownloadQuality.values)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 4),
              child: ChoiceChip(
                label: Text(value.resolution),
                selected: value == quality,
                onSelected: (_) => onChanged(value),
                showCheckmark: false,
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadii.pillShape,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ),
        ],
      ),
    );
  }
}
