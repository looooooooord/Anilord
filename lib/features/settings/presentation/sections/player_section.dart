import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/features/player/domain/player_preferences.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_sheets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class PlayerSection extends ConsumerWidget {
  const PlayerSection({super.key});

  static const List<double> _speeds = <double>[
    0.5,
    0.75,
    1,
    1.25,
    1.5,
    1.75,
    2,
  ];
  static const List<int> _seek = <int>[5, 10, 15, 30];
  static const String _autoQuality = 'auto';

  static String _speedLabel(double speed) =>
      '${speed.toString().replaceFirst(RegExp(r'\.0$'), '')}×';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final PlayerPreferences prefs = ref.watch(playerPreferencesProvider);
    final PlayerPreferencesController controller = ref.read(
      playerPreferencesProvider.notifier,
    );

    final String qualityLabel = prefs.quality == null
        ? l10n.qualityHighest
        : prefs.quality!;
    final int background = prefs.subtitleBackground;
    final String subtitleLabel = switch (background) {
      0 => l10n.subtitleBackgroundNone,
      2 => l10n.subtitleBackgroundSolid,
      _ => l10n.subtitleBackgroundSoft,
    };

    return SettingsSection(
      title: l10n.settingsSectionPlayer,
      children: <Widget>[
        SettingsRow(
          icon: AppIcons.television,
          title: l10n.settingsDefaultQuality,
          value: qualityLabel,
          onTap: () async {
            final String? choice = await showSettingsChoiceSheet<String>(
              context,
              title: l10n.settingsDefaultQuality,
              selected: prefs.quality ?? _autoQuality,
              options: <ChoiceOption<String>>[
                ChoiceOption<String>(
                  value: _autoQuality,
                  label: l10n.qualityHighest,
                ),
                for (final String quality in const <String>[
                  '1080p',
                  '720p',
                  '480p',
                  '360p',
                ])
                  ChoiceOption<String>(value: quality, label: quality),
              ],
            );
            if (choice == null) return;
            await controller.update(
              prefs.withQuality(choice == _autoQuality ? null : choice),
            );
          },
        ),
        SettingsRow(
          icon: AppIcons.television,
          title: l10n.fallbackQuality,
          value: prefs.fallbackQuality == null
              ? l10n.qualityAuto
              : prefs.fallbackQuality!,
          onTap: () async {
            final String? choice = await showSettingsChoiceSheet<String>(
              context,
              title: l10n.fallbackQuality,
              selected: prefs.fallbackQuality ?? _autoQuality,
              options: <ChoiceOption<String>>[
                ChoiceOption<String>(
                  value: _autoQuality,
                  label: l10n.qualityAuto,
                ),
                for (final String quality in const <String>[
                  '1080p',
                  '720p',
                  '480p',
                  '360p',
                ])
                  ChoiceOption<String>(value: quality, label: quality),
              ],
            );
            if (choice == null) return;
            await controller.update(
              prefs.withFallbackQuality(
                choice == _autoQuality ? null : choice,
              ),
            );
          },
        ),
        SettingsSwitchRow(
          icon: AppIcons.sparkle,
          title: l10n.autoQualitySmart,
          value: prefs.autoQuality,
          onChanged: (bool value) =>
              controller.update(prefs.copyWith(autoQuality: value)),
        ),
        SettingsRow(
          icon: AppIcons.gauge,
          title: l10n.settingsDefaultSpeed,
          value: _speedLabel(prefs.speed),
          onTap: () async {
            final double? speed = await showSettingsChoiceSheet<double>(
              context,
              title: l10n.settingsDefaultSpeed,
              selected: prefs.speed,
              options: <ChoiceOption<double>>[
                for (final double value in _speeds)
                  ChoiceOption<double>(value: value, label: _speedLabel(value)),
              ],
            );
            if (speed == null) return;
            await controller.update(prefs.copyWith(speed: speed));
          },
        ),
        SettingsRow(
          icon: AppIcons.clock,
          title: l10n.settingsSeekDuration,
          value: l10n.secondsShort(prefs.seekSeconds),
          onTap: () async {
            final int? seconds = await showSettingsChoiceSheet<int>(
              context,
              title: l10n.settingsSeekDuration,
              selected: prefs.seekSeconds,
              options: <ChoiceOption<int>>[
                for (final int value in _seek)
                  ChoiceOption<int>(
                    value: value,
                    label: l10n.secondsShort(value),
                  ),
              ],
            );
            if (seconds == null) return;
            await controller.update(prefs.copyWith(seekSeconds: seconds));
          },
        ),
        SettingsSwitchRow(
          icon: AppIcons.handPointing,
          title: l10n.settingsGestures,
          value: prefs.gestures,
          onChanged: (bool value) =>
              controller.update(prefs.copyWith(gestures: value)),
        ),
        SettingsSwitchRow(
          icon: AppIcons.clockCounterClockwise,
          title: l10n.gestureDoubleTap,
          value: prefs.doubleTapSeek,
          onChanged: (bool value) =>
              controller.update(prefs.copyWith(doubleTapSeek: value)),
        ),
        SettingsSwitchRow(
          icon: AppIcons.sun,
          title: l10n.gestureVertical,
          value: prefs.verticalGestures,
          onChanged: (bool value) =>
              controller.update(prefs.copyWith(verticalGestures: value)),
        ),
        SettingsSwitchRow(
          icon: AppIcons.fastForward,
          title: l10n.gestureBoost,
          value: prefs.longPressBoost,
          onChanged: (bool value) =>
              controller.update(prefs.copyWith(longPressBoost: value)),
        ),
        SettingsSwitchRow(
          icon: AppIcons.arrowsLeftRight,
          title: l10n.gesturePinch,
          value: prefs.pinchZoom,
          onChanged: (bool value) =>
              controller.update(prefs.copyWith(pinchZoom: value)),
        ),
        SettingsSwitchRow(
          icon: AppIcons.skipForward,
          title: l10n.settingsAutoPlayNext,
          value: prefs.autoPlayNext,
          onChanged: (bool value) =>
              controller.update(prefs.copyWith(autoPlayNext: value)),
        ),
        SettingsSwitchRow(
          icon: AppIcons.fastForward,
          title: l10n.settingsSkipIntro,
          value: prefs.skipIntro,
          onChanged: (bool value) =>
              controller.update(prefs.copyWith(skipIntro: value)),
        ),
        SettingsSwitchRow(
          icon: AppIcons.fastForward,
          title: l10n.skipOutro,
          value: prefs.skipOutro,
          onChanged: (bool value) =>
              controller.update(prefs.copyWith(skipOutro: value)),
        ),
        SettingsSwitchRow(
          icon: AppIcons.playCircle,
          title: l10n.settingsResume,
          value: prefs.resume,
          onChanged: (bool value) =>
              controller.update(prefs.copyWith(resume: value)),
        ),
        SettingsSwitchRow(
          icon: AppIcons.television,
          title: l10n.settingsAutoPip,
          value: prefs.autoPip,
          onChanged: (bool value) =>
              controller.update(prefs.copyWith(autoPip: value)),
        ),
        SettingsRow(
          icon: AppIcons.subtitles,
          title: l10n.settingsSubtitles,
          value: subtitleLabel,
          onTap: () => showSubtitleSettingsSheet(context),
        ),
      ],
    );
  }
}
