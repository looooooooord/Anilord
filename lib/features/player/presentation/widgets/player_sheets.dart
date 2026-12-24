import 'dart:async';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/player/domain/playback_rules.dart';
import 'package:anilord/features/player/domain/player_preferences.dart';
import 'package:anilord/features/player/domain/server_scores.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Everything the player's settings sheet reads at one moment.
@immutable
class PlayerSheetSnapshot {
  const PlayerSheetSnapshot({
    required this.serverCount,
    required this.serverIndex,
    this.serverQualities = const <ServerQuality>[],
    this.serverManual = false,
    required this.qualityHeights,
    required this.selectedHeight,
    required this.autoQuality,
    required this.subtitles,
    required this.subtitleLanguage,
    required this.audioLabels,
    required this.audioIndex,
    required this.speed,
    required this.fit,
    required this.nightWarmth,
    required this.autoPlayNext,
    required this.skipIntro,
    required this.skipOutro,
    required this.loudnessNormalize,
    required this.dialogueBoost,
    required this.backgroundAudio,
    required this.rotationLocked,
  });

  final int serverCount;
  final int serverIndex;
  final List<ServerQuality> serverQualities;
  final bool serverManual;
  final List<int> qualityHeights;
  final int selectedHeight;
  final bool autoQuality;
  final List<VideoSubtitle> subtitles;
  final String? subtitleLanguage;
  final List<String> audioLabels;
  final int audioIndex;
  final double speed;
  final PlayerFit fit;
  final double nightWarmth;
  final bool autoPlayNext;
  final bool skipIntro;
  final bool skipOutro;
  final bool loudnessNormalize;
  final bool dialogueBoost;
  final bool backgroundAudio;
  final bool rotationLocked;
}

@immutable
class PlayerSheetActions {
  const PlayerSheetActions({
    required this.onSelectServer,
    required this.onSelectQuality,
    required this.onToggleAutoQuality,
    required this.onSelectSubtitle,
    required this.onSelectAudio,
    required this.onSpeed,
    required this.onFit,
    required this.onNightWarmth,
    required this.onToggleAutoPlayNext,
    required this.onToggleSkipIntro,
    required this.onToggleSkipOutro,
    required this.onToggleLoudness,
    required this.onToggleDialogue,
    required this.onToggleBackgroundAudio,
    required this.onToggleRotationLock,
  });

  final ValueChanged<int> onSelectServer;
  final ValueChanged<int> onSelectQuality;
  final ValueChanged<bool> onToggleAutoQuality;
  final ValueChanged<String?> onSelectSubtitle;
  final ValueChanged<int> onSelectAudio;
  final ValueChanged<double> onSpeed;
  final ValueChanged<PlayerFit> onFit;
  final ValueChanged<double> onNightWarmth;
  final ValueChanged<bool> onToggleAutoPlayNext;
  final ValueChanged<bool> onToggleSkipIntro;
  final ValueChanged<bool> onToggleSkipOutro;
  final ValueChanged<bool> onToggleLoudness;
  final ValueChanged<bool> onToggleDialogue;
  final ValueChanged<bool> onToggleBackgroundAudio;
  final ValueChanged<bool> onToggleRotationLock;
}

const List<double> kPlayerSpeeds = <double>[
  0.5,
  0.75,
  1,
  1.25,
  1.5,
  1.75,
  2,
];

/// The one settings sheet of the player, grouped in clear sections.
Future<void> showPlayerSettingsSheet(
  BuildContext context, {
  required String subtitle,
  required ValueListenable<PlayerSheetSnapshot> listenable,
  required PlayerSheetActions actions,
}) {
  final AppLocalizations l10n = AppLocalizations.of(context);
  return AppSheets.show<void>(
    context,
    title: l10n.settingsTooltip,
    subtitle: subtitle,
    body: ValueListenableBuilder<PlayerSheetSnapshot>(
      valueListenable: listenable,
      builder: (BuildContext context, PlayerSheetSnapshot s, Widget? _) {
        return Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _SettingsSection(
                title: l10n.settingsSectionServer,
                children: <Widget>[
                  if (s.serverManual)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        bottom: AppSpacing.xxs,
                      ),
                      child: Text(
                        l10n.serverManualSelection,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  if (!s.serverManual && s.serverCount > 1)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        bottom: AppSpacing.xxs,
                      ),
                      child: Text(
                        l10n.serversAutoSorted,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xxs,
                    children: <Widget>[
                      for (int index = 0; index < s.serverCount; index++)
                        _ServerQualityRow(
                          label: appNumbersOf(context).text(
                            l10n.serverLabel(index + 1),
                          ),
                          selected: index == s.serverIndex,
                          quality: index < s.serverQualities.length
                              ? s.serverQualities[index]
                              : ServerQuality.unmeasured,
                          onTap: () => actions.onSelectServer(index),
                        ),
                    ],
                  ),
                ],
              ),
              _SettingsSection(
                title: l10n.qualityTitle,
                children: <Widget>[
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: <Widget>[
                      _ChoiceChip(
                        label: l10n.autoQualitySmart,
                        selected: s.autoQuality,
                        onTap: () => actions.onToggleAutoQuality(!s.autoQuality),
                      ),
                      // The real heights stay visible in auto mode too, so a
                      // manual pick is always one tap away.
                      for (final int height in s.qualityHeights)
                        _ChoiceChip(
                          label: qualityLabel(height).isEmpty
                              ? l10n.qualityAuto
                              : qualityLabel(height),
                          selected: !s.autoQuality && height == s.selectedHeight,
                          onTap: () => actions.onSelectQuality(height),
                        ),
                    ],
                  ),
                ],
              ),
              _SettingsSection(
                title: l10n.speedTitle,
                children: <Widget>[
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: <Widget>[
                      for (final double speed in kPlayerSpeeds)
                        _ChoiceChip(
                          label: _speedText(speed),
                          selected: (s.speed - speed).abs() < 0.001,
                          onTap: () => actions.onSpeed(speed),
                        ),
                    ],
                  ),
                ],
              ),
              _SettingsSection(
                title: l10n.subtitlesTitle,
                children: <Widget>[
                  if (s.subtitles.isEmpty)
                    _ValueRow(text: l10n.playerNoSubtitles)
                  else
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: <Widget>[
                        _ChoiceChip(
                          label: l10n.subtitlesOff,
                          selected: s.subtitleLanguage == null,
                          onTap: () => actions.onSelectSubtitle(null),
                        ),
                        for (final VideoSubtitle track in s.subtitles)
                          _ChoiceChip(
                            label: track.language.isEmpty
                                ? l10n.subtitlesTitle
                                : track.language,
                            selected: s.subtitleLanguage == track.language,
                            onTap: () =>
                                actions.onSelectSubtitle(track.language),
                          ),
                      ],
                    ),
                ],
              ),
              _SettingsSection(
                title: l10n.settingsSectionAudio,
                children: <Widget>[
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: <Widget>[
                      if (s.audioLabels.length <= 1)
                        _ValueRow(text: l10n.audioTrackDefault)
                      else
                        for (int index = 0; index < s.audioLabels.length; index++)
                          _ChoiceChip(
                            label: s.audioLabels[index].isEmpty
                                ? '${l10n.audioTracks} ${appNumbersOf(context).integer(index + 1)}'
                                : s.audioLabels[index],
                            selected: index == s.audioIndex,
                            onTap: () => actions.onSelectAudio(index),
                          ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  _ToggleRow(
                    icon: AppIcons.speakerHigh,
                    label: l10n.loudnessNormalize,
                    value: s.loudnessNormalize,
                    onChanged: actions.onToggleLoudness,
                  ),
                  _ToggleRow(
                    icon: AppIcons.speakerHigh,
                    label: l10n.dialogueBoost,
                    value: s.dialogueBoost,
                    onChanged: actions.onToggleDialogue,
                  ),
                ],
              ),
              _SettingsSection(
                title: l10n.settingsSectionPicture,
                children: <Widget>[
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: <Widget>[
                      _ChoiceChip(
                        label: l10n.fitContain,
                        selected: s.fit == PlayerFit.contain,
                        onTap: () => actions.onFit(PlayerFit.contain),
                      ),
                      _ChoiceChip(
                        label: l10n.fitCover,
                        selected: s.fit == PlayerFit.cover,
                        onTap: () => actions.onFit(PlayerFit.cover),
                      ),
                      _ChoiceChip(
                        label: l10n.fitStretch,
                        selected: s.fit == PlayerFit.stretch,
                        onTap: () => actions.onFit(PlayerFit.stretch),
                      ),
                      _ChoiceChip(
                        label: l10n.aspect169,
                        selected: s.fit == PlayerFit.ratio16x9,
                        onTap: () => actions.onFit(PlayerFit.ratio16x9),
                      ),
                      _ChoiceChip(
                        label: l10n.aspect43,
                        selected: s.fit == PlayerFit.ratio4x3,
                        onTap: () => actions.onFit(PlayerFit.ratio4x3),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: <Widget>[
                      const Icon(AppIcons.sun, size: 18),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          l10n.nightFilter,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Slider(
                          value: s.nightWarmth.clamp(0.0, 1.0),
                          onChanged: actions.onNightWarmth,
                        ),
                      ),
                    ],
                  ),
                  _ToggleRow(
                    icon: AppIcons.lockSimple,
                    label: l10n.rotationLockOn,
                    value: s.rotationLocked,
                    onChanged: actions.onToggleRotationLock,
                  ),
                ],
              ),
              _SettingsSection(
                title: l10n.settingsSectionOptions,
                children: <Widget>[
                  _ToggleRow(
                    icon: AppIcons.skipForward,
                    label: l10n.settingsAutoPlayNext,
                    value: s.autoPlayNext,
                    onChanged: actions.onToggleAutoPlayNext,
                  ),
                  _ToggleRow(
                    icon: AppIcons.fastForward,
                    label: l10n.settingsSkipIntro,
                    value: s.skipIntro,
                    onChanged: actions.onToggleSkipIntro,
                  ),
                  _ToggleRow(
                    icon: AppIcons.fastForward,
                    label: l10n.skipOutro,
                    value: s.skipOutro,
                    onChanged: actions.onToggleSkipOutro,
                  ),
                  _ToggleRow(
                    icon: AppIcons.speakerHigh,
                    label: l10n.backgroundAudio,
                    value: s.backgroundAudio,
                    onChanged: actions.onToggleBackgroundAudio,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    ),
  );
}

String _speedText(double speed) {
  final String raw = speed.toString();
  final String trimmed = raw.endsWith('.0')
      ? raw.substring(0, raw.length - 2)
      : raw;
  return '$trimmed×';
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.xs),
            child: Text(
              title,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadii.pillShape,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary
              : scheme.surfaceContainerHighest.withValues(alpha: 0.65),
          borderRadius: AppRadii.pillShape,
        ),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: selected ? scheme.onPrimary : scheme.onSurface,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: AppRadii.mediumShape,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(label, style: theme.textTheme.bodyMedium),
            ),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ episodes

/// The floating episodes panel: statuses, seasons, jump field and the current
/// episode highlighted and scrolled into view. Opening it never pauses the
/// player because the player stays alive behind the sheet.
Future<void> showPlayerEpisodesSheet(
  BuildContext context, {
  required List<Episode> episodes,
  required EpisodeRef current,
  required ValueChanged<Episode> onSelect,
  required bool isMovie,
  int? currentNumber,
}) {
  final AppLocalizations l10n = AppLocalizations.of(context);
  return AppSheets.raw<void>(
    context,
    builder: (BuildContext sheetContext) => _EpisodesSheet(
      episodes: episodes,
      current: current,
      currentNumber: currentNumber,
      isMovie: isMovie,
      onSelect: (Episode episode) {
        Navigator.of(sheetContext).pop();
        onSelect(episode);
      },
      l10n: l10n,
    ),
  );
}

class _EpisodesSheet extends ConsumerStatefulWidget {
  const _EpisodesSheet({
    required this.episodes,
    required this.current,
    required this.currentNumber,
    required this.isMovie,
    required this.onSelect,
    required this.l10n,
  });

  final List<Episode> episodes;
  final EpisodeRef current;
  final int? currentNumber;
  final bool isMovie;
  final ValueChanged<Episode> onSelect;
  final AppLocalizations l10n;

  @override
  ConsumerState<_EpisodesSheet> createState() => _EpisodesSheetState();
}

class _EpisodesSheetState extends ConsumerState<_EpisodesSheet> {
  final TextEditingController _jump = TextEditingController();
  final ScrollController _scroll = ScrollController();
  int? _season;
  String? _jumpError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final List<Episode> list = _visible;
      final int index = list.indexWhere(
        (Episode e) => e.ref == widget.current,
      );
      if (index < 0 || !_scroll.hasClients) return;
      final double target = (index * 68.0 - 80).clamp(
        0.0,
        _scroll.position.maxScrollExtent,
      );
      if (target > 0) _scroll.jumpTo(target);
    });
  }

  @override
  void dispose() {
    _jump.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Map<int, int> get _seasons {
    final Map<int, int> result = <int, int>{};
    for (final Episode episode in widget.episodes) {
      final int season = _seasonOf(episode);
      result[season] = (result[season] ?? 0) + 1;
    }
    return result;
  }

  int _seasonOf(Episode episode) {
    final String title = episode.title ?? '';
    final RegExpMatch? arabic = RegExp(r'الموسم\s*(\d+)').firstMatch(title);
    if (arabic != null) return int.tryParse(arabic.group(1)!) ?? 1;
    final RegExpMatch? english = RegExp(
      r'\bS(?:eason)?\s*(\d+)\b',
      caseSensitive: false,
    ).firstMatch(title);
    if (english != null) return int.tryParse(english.group(1)!) ?? 1;
    return 1;
  }

  List<Episode> get _visible {
    if (_season == null) return widget.episodes;
    return <Episode>[
      for (final Episode episode in widget.episodes)
        if (_seasonOf(episode) == _season) episode,
    ];
  }

  void _scrollToEpisode(Episode episode) {
    final List<Episode> list = _visible;
    final int index = list.indexWhere((Episode e) => e.ref == episode.ref);
    if (index < 0 || !_scroll.hasClients) return;
    final double target = (index * 68.0 - 80).clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    _scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  void _jumpToNumber(String raw) {
    final String digits = appNumbersOf(context).text(raw).trim();
    final int? number = int.tryParse(digits);
    if (number == null) {
      setState(() => _jumpError = widget.l10n.jumpToEpisodeHint);
      return;
    }
    Episode? match;
    for (final Episode episode in _visible) {
      if (episode.number == number) {
        match = episode;
        break;
      }
    }
    if (match == null) {
      for (final Episode episode in widget.episodes) {
        if (episode.number == number) {
          match = episode;
          break;
        }
      }
    }
    if (match == null) {
      setState(() => _jumpError = widget.l10n.errorNotFound);
      return;
    }
    setState(() {
      _jumpError = null;
      if (_season != null && _seasonOf(match!) != _season) _season = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEpisode(match!));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = widget.l10n;
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<WatchProgress> progress =
        ref.watch(watchProgressProvider).asData?.value ??
        const <WatchProgress>[];
    final Map<String, WatchProgress> progressByEpisode = <String, WatchProgress>{
      for (final WatchProgress item in progress) item.episodeRef.opaque: item,
    };
    final Set<String> downloaded = <String>{
      for (final DownloadItem item
          in ref.watch(downloadItemsProvider).asData?.value ??
              const <DownloadItem>[])
        if (item.status == DownloadStatus.completed)
          item.episodeRef.opaque,
    };
    final List<Episode> visible = _visible;
    final Map<int, int> seasons = _seasons;
    final bool hasSeasons = seasons.length > 1;
    final double maxHeight = MediaQuery.sizeOf(context).height * 0.72;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Container(
                width: 34,
                height: 4,
                margin: const EdgeInsets.only(top: AppSpacing.sm),
                decoration: BoxDecoration(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.28),
                  borderRadius: AppRadii.pillShape,
                ),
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
                      l10n.episodesPanelTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(AppIcons.x),
                    tooltip: l10n.cancel,
                  ),
                ],
              ),
            ),
            if (widget.episodes.length > 1)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.xs,
                ),
                child: TextField(
                  controller: _jump,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.go,
                  onSubmitted: _jumpToNumber,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: l10n.jumpToEpisodeHint,
                    errorText: _jumpError,
                    prefixIcon: const Icon(AppIcons.hash, size: 18),
                    border: const OutlineInputBorder(
                      borderRadius: AppRadii.largeShape,
                      borderSide: BorderSide.none,
                    ),
                    filled: true,
                    fillColor: scheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
                  ),
                ),
              ),
            if (hasSeasons)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpacing.lg,
                  AppSpacing.xs,
                  AppSpacing.lg,
                  AppSpacing.xs,
                ),
                child: Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: <Widget>[
                    _ChoiceChip(
                      label: l10n.allSeasons,
                      selected: _season == null,
                      onTap: () => setState(() => _season = null),
                    ),
                    for (final int season in (seasons.keys.toList()..sort()))
                      _ChoiceChip(
                        label: l10n.seasonLabel(season),
                        selected: _season == season,
                        onTap: () => setState(() => _season = season),
                      ),
                  ],
                ),
              ),
            if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Text(
                  l10n.errorNotFound,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    AppSpacing.lg,
                    0,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  ),
                  itemCount: visible.length,
                  itemBuilder: (BuildContext context, int index) {
                    final Episode episode = visible[index];
                    final bool isCurrent = episode.ref == widget.current;
                    final WatchProgress? entry =
                        progressByEpisode[episode.ref.opaque];
                    final bool watched =
                        entry != null && (entry.isWatched || entry.fraction >= 0.5);
                    final bool inProgress =
                        entry != null && !watched && entry.fraction > 0;
                    final bool isDownloaded = downloaded.isNotEmpty &&
                        downloaded.contains(episode.ref.opaque);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                      child: Material(
                        color: isCurrent
                            ? scheme.primaryContainer.withValues(alpha: 0.6)
                            : scheme.surfaceContainerHighest.withValues(
                                alpha: 0.35,
                              ),
                        borderRadius: AppRadii.largeShape,
                        child: InkWell(
                          onTap: () => widget.onSelect(episode),
                          borderRadius: AppRadii.largeShape,
                          child: Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                              AppSpacing.sm,
                              AppSpacing.xs,
                              AppSpacing.sm,
                              AppSpacing.xs,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Text(
                                        widget.isMovie
                                            ? l10n.play
                                            : l10n.episodeBadge(episode.number),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              fontWeight: isCurrent
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: isCurrent
                                                  ? scheme.primary
                                                  : scheme.onSurface,
                                            ),
                                      ),
                                    ),
                                    if (isCurrent)
                                      _StatusPill(
                                        label: l10n.currentStatus,
                                        icon: AppIcons.playFill,
                                      )
                                    else if (watched)
                                      _StatusPill(
                                        label: l10n.watchedStatus,
                                        icon: AppIcons.checkCircle,
                                      )
                                    else if (inProgress)
                                      _StatusPill(
                                        label: l10n.watchingStatus,
                                        icon: AppIcons.playCircle,
                                      ),
                                    if (isDownloaded)
                                      Padding(
                                        padding: const EdgeInsetsDirectional.only(
                                          start: AppSpacing.xxs,
                                        ),
                                        child: Icon(
                                          AppIcons.downloadSimple,
                                          size: 16,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                  ],
                                ),
                                if (inProgress) ...<Widget>[
                                  const SizedBox(height: AppSpacing.xxs),
                                  ClipRRect(
                                    borderRadius: AppRadii.pillShape,
                                    child: LinearProgressIndicator(
                                      value: entry.fraction,
                                      minHeight: 2,
                                      backgroundColor: scheme.onSurfaceVariant
                                          .withValues(alpha: 0.18),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 14, color: scheme.onSurfaceVariant),
        const SizedBox(width: 3),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _ServerQualityRow extends StatelessWidget {
  const _ServerQualityRow({
    required this.label,
    required this.selected,
    required this.quality,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final ServerQuality quality;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color color = switch (quality) {
      ServerQuality.good => Colors.green,
      ServerQuality.medium => Colors.amber,
      ServerQuality.weak => scheme.error,
      ServerQuality.unavailable => scheme.onSurfaceVariant.withValues(alpha: 0.4),
      ServerQuality.unmeasured => scheme.outline,
    };
    final String text = switch (quality) {
      ServerQuality.good => l10n.serverQualityGood,
      ServerQuality.medium => l10n.serverQualityMedium,
      ServerQuality.weak => l10n.serverQualityWeak,
      ServerQuality.unavailable => l10n.serverQualityUnavailable,
      ServerQuality.unmeasured => l10n.serverQualityUnmeasured,
    };

    return InkWell(
      onTap: onTap,
      borderRadius: AppRadii.pillShape,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.xxs,
        ),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary
              : scheme.surfaceContainerHighest.withValues(alpha: 0.65),
          borderRadius: AppRadii.pillShape,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: selected ? scheme.onPrimary : scheme.onSurface,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
            const SizedBox(width: AppSpacing.xxs),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 72),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(AppIcons.circle, size: 10, color: color),
                  const SizedBox(width: 2),
                  Flexible(
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(color: color),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
