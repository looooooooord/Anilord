import 'dart:async';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/core/widgets/episode_cover.dart';
import 'package:anilord/features/downloads/data/download_probe.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/downloads/domain/download_format.dart';
import 'package:anilord/features/downloads/domain/download_preferences.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// Reads what an episode will cost before anything is queued.
typedef EstimateLoader = Future<DownloadEstimate> Function(Episode episode);

/// The free space on the device, in bytes.
typedef FreeSpaceLoader = Future<int> Function();

/// Starts the chosen episodes with the quality and name of each row.
typedef DownloadStarter = Future<void> Function(
  Map<String, DownloadQuality> qualityByRef,
  Map<String, String> namesByRef,
);

/// The floating download options of one or more episodes: quality, size and
/// length, an editable name, and one red button that queues the lot.
Future<void> showDownloadOptionsSheet(
  BuildContext context, {
  required AnimeSummary anime,
  required List<Episode> episodes,
}) {
  if (episodes.isEmpty) return Future<void>.value();
  final ProviderContainer container = ProviderScope.containerOf(
    context,
    listen: false,
  );
  final DownloadPreferences prefs = container.read(downloadPreferencesProvider);

  return AppSheets.raw<void>(
    context,
    builder: (BuildContext sheetContext) => DownloadOptionsSheet(
      anime: anime,
      episodes: episodes,
      defaultQuality: prefs.quality,
      fallbackQuality: prefs.fallbackQuality,
      loadEstimate: (Episode episode) =>
          container.read(downloadProbeProvider).estimate(episode),
      loadFreeBytes: () => container.read(downloadsFreeSpaceProvider.future),
      onStart:
          (
            Map<String, DownloadQuality> qualityByRef,
            Map<String, String> namesByRef,
          ) async {
            final DownloadService service = await container.read(
              downloadServiceProvider.future,
            );
            for (final Episode episode in episodes) {
              final String key = episode.ref.opaque;
              await service.start(
                anime: anime,
                episode: episode,
                quality: qualityByRef[key],
                fileName: namesByRef[key],
              );
            }
          },
    ),
  );
}

/// The name an episode takes before the user edits it.
String defaultDownloadName(AnimeSummary anime, Episode episode) =>
    anime.type == AnimeType.movie
    ? '${anime.title} 🍿'
    : '${anime.title} ${episode.number}';

class DownloadOptionsSheet extends StatefulWidget {
  const DownloadOptionsSheet({
    required this.anime,
    required this.episodes,
    required this.defaultQuality,
    required this.fallbackQuality,
    required this.loadEstimate,
    required this.loadFreeBytes,
    required this.onStart,
    this.probeConcurrency = 3,
    this.storageReserveBytes = 120 * 1024 * 1024,
    super.key,
  });

  final AnimeSummary anime;
  final List<Episode> episodes;
  final DownloadQuality defaultQuality;
  final DownloadQuality fallbackQuality;
  final EstimateLoader loadEstimate;
  final FreeSpaceLoader loadFreeBytes;
  final DownloadStarter onStart;
  final int probeConcurrency;
  final int storageReserveBytes;

  @override
  State<DownloadOptionsSheet> createState() => _DownloadOptionsSheetState();
}

class _DownloadOptionsSheetState extends State<DownloadOptionsSheet> {
  late final List<Episode> _episodes = <Episode>[...widget.episodes]
    ..sort((Episode a, Episode b) => a.number.compareTo(b.number));

  final Map<String, DownloadEstimate> _estimates = <String, DownloadEstimate>{};
  final Map<String, bool> _probing = <String, bool>{};
  final Map<String, int> _rowHeight = <String, int>{};
  final Map<String, String> _customNames = <String, String>{};
  late final TextEditingController _baseName = TextEditingController(
    text: widget.anime.type == AnimeType.movie
        ? '${widget.anime.title} 🍿'
        : widget.anime.title,
  );

  int? _height;
  bool _picked = false;
  int? _freeBytes;
  bool _busy = false;

  bool get _multiple => _episodes.length > 1;

  @override
  void initState() {
    super.initState();
    unawaited(_loadFreeSpace());
    unawaited(_probeAll());
    _height = widget.defaultQuality.height;
  }

  @override
  void dispose() {
    _baseName.dispose();
    for (final TextEditingController controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadFreeSpace() async {
    final int bytes = await widget.loadFreeBytes();
    if (!mounted) return;
    setState(() => _freeBytes = bytes);
  }

  Future<void> _probeAll() async {
    int next = 0;
    Future<void> worker() async {
      while (true) {
        final int index = next++;
        if (index >= _episodes.length) return;
        final Episode episode = _episodes[index];
        final String key = episode.ref.opaque;
        try {
          final DownloadEstimate estimate = await widget.loadEstimate(episode);
          if (!mounted) return;
          setState(() {
            _estimates[key] = estimate;
            _probing[key] = false;
          });
          _applyInitialHeight();
        } on Object {
          if (!mounted) return;
          setState(() => _probing[key] = false);
        }
      }
    }

    if (mounted) {
      setState(() {
        for (final Episode episode in _episodes) {
          _probing[episode.ref.opaque] = true;
        }
      });
    }
    await Future.wait(<Future<void>>[
      for (
        int index = 0;
        index < widget.probeConcurrency.clamp(1, 6) && index < _episodes.length;
        index++
      )
        worker(),
    ]);
  }

  /// The default quality when the source offers it, then the fallback, then
  /// whichever rendition is closest.
  void _applyInitialHeight() {
    if (_picked) return;
    final List<int> heights = _availableHeights();
    if (heights.isEmpty) return;
    final int? chosen =
        _nearest(heights, widget.defaultQuality.height) ??
        _nearest(heights, widget.fallbackQuality.height);
    if (chosen != null) _height = chosen;
  }

  static int? _nearest(List<int> heights, int wanted) {
    if (heights.isEmpty) return null;
    if (heights.contains(wanted)) return wanted;
    int? lower;
    int? higher;
    for (final int height in heights) {
      if (height < wanted && (lower == null || height > lower)) lower = height;
      if (height > wanted && (higher == null || height < higher)) {
        higher = height;
      }
    }
    return lower ?? higher;
  }

  List<int> _availableHeights() {
    final Set<int> heights = <int>{};
    for (final DownloadEstimate estimate in _estimates.values) {
      heights.addAll(estimate.heights);
    }
    if (heights.isEmpty) {
      return <int>[
        for (final DownloadQuality quality in DownloadQuality.values)
          quality.height,
      ];
    }
    final List<int> sorted = heights.toList()..sort((int a, int b) => b - a);
    return sorted;
  }

  DownloadQuality _qualityOf(int height) => DownloadQuality.values.firstWhere(
    (DownloadQuality quality) => quality.height == height,
    orElse: () => DownloadQuality.p720,
  );

  int _heightFor(Episode episode) =>
      _rowHeight[episode.ref.opaque] ?? _height ?? widget.defaultQuality.height;

  int? _bytesFor(Episode episode) {
    final DownloadEstimate? estimate = _estimates[episode.ref.opaque];
    if (estimate == null || estimate.isEmpty) return null;
    return estimate.pick(_heightFor(episode))?.bytes;
  }

  bool? _approximateFor(Episode episode) {
    final DownloadEstimate? estimate = _estimates[episode.ref.opaque];
    if (estimate == null || estimate.isEmpty) return null;
    return estimate.pick(_heightFor(episode))?.approximate;
  }

  Duration? _durationFor(Episode episode) =>
      _estimates[episode.ref.opaque]?.duration ?? episode.duration;

  int? get _totalBytes {
    int total = 0;
    bool known = false;
    for (final Episode episode in _episodes) {
      final int? bytes = _bytesFor(episode);
      if (bytes == null) continue;
      known = true;
      total += bytes;
    }
    return known ? total : null;
  }

  Duration? get _totalDuration {
    Duration total = Duration.zero;
    bool known = false;
    for (final Episode episode in _episodes) {
      final Duration? duration = _durationFor(episode);
      if (duration == null) continue;
      known = true;
      total += duration;
    }
    return known ? total : null;
  }

  /// Enough free space for what is about to be written, keeping the reserve.
  bool? get _hasRoom {
    final int? total = _totalBytes;
    final int? free = _freeBytes;
    if (total == null || free == null) return null;
    return total + widget.storageReserveBytes <= free;
  }

  String _nameFor(Episode episode) {
    final String? custom = _customNames[episode.ref.opaque];
    if (custom != null) return custom;
    if (!_multiple) return defaultDownloadName(widget.anime, episode);
    final String base = _baseName.text.trim().isEmpty
        ? widget.anime.title
        : _baseName.text.trim();
    return widget.anime.type == AnimeType.movie
        ? base
        : '$base ${episode.number}';
  }

  Future<void> _rename(Episode episode) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final TextEditingController controller = TextEditingController(
      text: _nameFor(episode),
    );
    final String? value = await AppSheets.dialog<String>(
      context,
      title: l10n.downloadRenameAction,
      content: TextField(
        controller: controller,
        autofocus: true,
        inputFormatters: const <TextInputFormatter>[_NameFormatter()],
        decoration: InputDecoration(hintText: l10n.downloadNameLabel),
      ),
      secondaryLabel: l10n.cancel,
      primaryLabel: l10n.saveAction,
      primaryValue: 'save',
    );
    final String name = controller.text.trim();
    controller.dispose();
    if (!mounted || value == null) return;
    setState(() {
      if (name.isEmpty) {
        _customNames.remove(episode.ref.opaque);
      } else {
        _customNames[episode.ref.opaque] = name;
      }
    });
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() => _busy = true);
    final Map<String, DownloadQuality> qualities = <String, DownloadQuality>{};
    final Map<String, String> names = <String, String>{};
    for (final Episode episode in _episodes) {
      final String key = episode.ref.opaque;
      qualities[key] = _qualityOf(_heightFor(episode));
      names[key] = _nameFor(episode);
    }
    await widget.onStart(qualities, names);
    if (!mounted) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final NavigatorState navigator = Navigator.of(context);
    // The sheet leaves first, so the result lands above the dock where it
    // belongs instead of at the top, clear of the open sheet.
    navigator.pop();
    AppToast.afterDismiss(l10n.downloadStarted, kind: AppToastKind.success);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<int> heights = _availableHeights();
    final int selected = _height ?? widget.defaultQuality.height;
    final int? total = _totalBytes;
    final Duration? duration = _totalDuration;
    final bool? room = _hasRoom;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _header(theme, scheme, l10n),
                const SizedBox(height: AppSpacing.md),
                _qualityChips(heights, selected, theme, scheme),
                const SizedBox(height: AppSpacing.sm),
                _summaryLine(theme, scheme, l10n, total, duration),
                const SizedBox(height: AppSpacing.md),
                if (_multiple) ...<Widget>[
                  TextField(
                    controller: _baseName,
                    inputFormatters: const <TextInputFormatter>[
                      _NameFormatter(),
                    ],
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: l10n.downloadNameForAll,
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  for (final Episode episode in _episodes)
                    _episodeRow(episode, theme, scheme, l10n),
                ] else
                  _singleName(theme, l10n),
              ],
            ),
          ),
        ),
        _footer(theme, scheme, l10n, total, duration, room),
      ],
    );
  }

  Widget _header(ThemeData theme, ColorScheme scheme, AppLocalizations l10n) {
    final double ratio = MediaQuery.devicePixelRatioOf(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        EpisodeCover(
          wideUrl: widget.anime.bannerUrl,
          posterUrl: widget.anime.coverUrl,
          sourceId: widget.anime.ref.sourceId,
          animeKey: widget.anime.ref.key,
          width: 64,
          height: 96,
          radius: AppRadii.large,
          cacheWidth: (64 * ratio).round(),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                widget.anime.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                _multiple
                    ? l10n.downloadEpisodesCount(_episodes.length)
                    : _episodes.first.number == 0
                    ? l10n.downloadAction
                    : l10n.episodeBadge(_episodes.first.number),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _qualityChips(
    List<int> heights,
    int selected,
    ThemeData theme,
    ColorScheme scheme,
  ) {
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xxs,
      children: <Widget>[
        for (final int height in heights)
          ChoiceChip(
            label: Text('${height}p'),
            selected: height == selected,
            showCheckmark: false,
            onSelected: (_) => setState(() {
              _picked = true;
              _height = height;
            }),
            shape: const RoundedRectangleBorder(
              borderRadius: AppRadii.pillShape,
            ),
            visualDensity: VisualDensity.compact,
          ),
      ],
    );
  }

  Widget _summaryLine(
    ThemeData theme,
    ColorScheme scheme,
    AppLocalizations l10n,
    int? total,
    Duration? duration,
  ) {
    if (_multiple) return const SizedBox.shrink();
    final AppNumbers numbers = appNumbersOf(context);
    final String size = total == null
        ? ''
        : formatFileSize(l10n, numbers, total);
    final String clock = formatClock(duration, numbers);
    final String? suffix = _approximateFor(_episodes.first) ?? false
        ? l10n.downloadApproximate
        : null;
    return Skeletonizer(
      enabled: _totalBytes == null && _totalDuration == null,
      child: Row(
        children: <Widget>[
          if (size.isNotEmpty) ...<Widget>[
            Text(
              suffix == null ? size : '$size $suffix',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
          if (clock.isNotEmpty)
            Text(
              clock,
              textDirection: TextDirection.ltr,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          if (size.isEmpty && clock.isEmpty)
            Text(
              '${l10n.sizeMb('0.0')} • 0:00',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  Widget _singleName(ThemeData theme, AppLocalizations l10n) {
    final Episode episode = _episodes.first;
    final TextEditingController controller = _controllerFor(episode);
    return TextField(
      controller: controller,
      inputFormatters: const <TextInputFormatter>[_NameFormatter()],
      onChanged: (String value) =>
          _customNames[episode.ref.opaque] = value.trim(),
      decoration: InputDecoration(
        labelText: l10n.downloadNameLabel,
        isDense: true,
      ),
    );
  }

  final Map<String, TextEditingController> _controllers =
      <String, TextEditingController>{};

  TextEditingController _controllerFor(Episode episode) {
    return _controllers.putIfAbsent(
      episode.ref.opaque,
      () => TextEditingController(
        text: defaultDownloadName(widget.anime, episode),
      ),
    );
  }

  Widget _episodeRow(
    Episode episode,
    ThemeData theme,
    ColorScheme scheme,
    AppLocalizations l10n,
  ) {
    final int height = _heightFor(episode);
    final int? bytes = _bytesFor(episode);
    final Duration? duration = _durationFor(episode);
    final bool loading = _probing[episode.ref.opaque] ?? false;

    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.xs),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 46,
            child: Text(
              '${episode.number}',
              textDirection: TextDirection.ltr,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  _nameFor(episode),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 2),
                Skeletonizer(
                  enabled: loading,
                  child: Text(
                    <String>[
                      if (bytes != null)
                        formatFileSize(l10n, appNumbersOf(context), bytes),
                      if (formatClock(
                        duration,
                        appNumbersOf(context),
                      ).isNotEmpty)
                        formatClock(duration, appNumbersOf(context)),
                      if (bytes == null &&
                          formatClock(duration, appNumbersOf(context)).isEmpty)
                        '—',
                    ].join(' • '),
                    textDirection: TextDirection.ltr,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          PopupMenuButton<int>(
            tooltip: l10n.downloadSelectQuality,
            initialValue: height,
            onSelected: (int value) =>
                setState(() => _rowHeight[episode.ref.opaque] = value),
            itemBuilder: (BuildContext context) => <PopupMenuEntry<int>>[
              for (final int option in _availableHeights())
                PopupMenuItem<int>(
                  value: option,
                  child: Text(
                    '${option}p',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: option == height ? FontWeight.w700 : null,
                    ),
                  ),
                ),
            ],
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.xs,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    '${height}p',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Icon(
                    AppIcons.caretDown,
                    size: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            onPressed: () => _rename(episode),
            tooltip: l10n.downloadRenameAction,
            visualDensity: VisualDensity.compact,
            iconSize: 17,
            icon: const Icon(AppIcons.pencilSimple),
          ),
        ],
      ),
    );
  }

  Widget _footer(
    ThemeData theme,
    ColorScheme scheme,
    AppLocalizations l10n,
    int? total,
    Duration? duration,
    bool? room,
  ) {
    final AppNumbers numbers = appNumbersOf(context);
    final String size = total == null
        ? '—'
        : formatFileSize(l10n, numbers, total);
    final String clock = formatClock(duration, numbers);
    final String free = _freeBytes == null
        ? '—'
        : formatFileSize(l10n, numbers, _freeBytes!);
    final String totalLine = <String>[
      l10n.downloadTotalLine(size),
      if (clock.isNotEmpty) clock,
    ].join(' • ');
    final bool blocked = room == false;

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.25)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    totalLine,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ),
                Text(
                  l10n.downloadFreeSpace(free),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: blocked ? scheme.error : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            SizedBox(
              height: 50,
              child: FilledButton.icon(
                onPressed: _busy || blocked ? null : _start,
                icon: const Icon(AppIcons.downloadSimple, size: 18),
                label: Text(l10n.downloadSelectedCount(_episodes.length)),
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  shape: const StadiumBorder(),
                ),
              ),
            ),
            if (blocked) ...<Widget>[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                l10n.downloadStorageFull,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Strips the characters a shared file name cannot carry, while typing.
class _NameFormatter extends TextInputFormatter {
  const _NameFormatter();

  static final RegExp _invalid = RegExp(r'[/\\:*?"<>|\u0000-\u001f]');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    String text = newValue.text.replaceAll(_invalid, ' ');
    text = text.replaceAll(RegExp(r'\s{2,}'), ' ');
    if (text.length > 110) text = text.substring(0, 110);
    if (text == newValue.text) return newValue;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
