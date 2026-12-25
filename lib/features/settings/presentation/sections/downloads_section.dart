import 'dart:async';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/downloads/domain/download_preferences.dart';
import 'package:anilord/features/settings/data/cache_manager.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_sheets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class DownloadsSection extends ConsumerStatefulWidget {
  const DownloadsSection({super.key});

  @override
  ConsumerState<DownloadsSection> createState() => _DownloadsSectionState();
}

class _DownloadsSectionState extends ConsumerState<DownloadsSection> {
  static const List<int> _speeds = <int>[0, 1, 2, 5, 10];
  static const List<int> _concurrent = <int>[1, 2, 3];

  int _cacheBytes = 0;

  @override
  void initState() {
    super.initState();
    _cacheBytes = CacheManager.imageBytes;
    unawaited(_refreshCacheSize());
  }

  Future<void> _refreshCacheSize() async {
    final int content = await ref
        .read(animeRepositoryProvider)
        .cacheSizeBytes();
    if (!mounted) return;
    setState(() => _cacheBytes = CacheManager.imageBytes + content);
  }

  Future<void> _deleteDownloads(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final bool? confirmed = await AppSheets.dialog<bool>(
      context,
      title: l10n.downloadsDeleteAllTitle,
      message: l10n.downloadsDeleteAllBody,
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
    await service.deleteEverything();
    ref.invalidate(downloadBytesProvider);
  }

  String _speedText(AppLocalizations l10n, int mbps) =>
      mbps == 0 ? l10n.speedUnlimited : l10n.speedLimit('$mbps');

  Future<void> _clearCache(AppLocalizations l10n) async {
    final bool? confirmed = await AppSheets.dialog<bool>(
      context,
      title: l10n.cacheClearTitle,
      message: l10n.cacheClearBody,
      secondaryLabel: l10n.cancel,
      secondaryValue: false,
      primaryLabel: l10n.actionClear,
      primaryValue: true,
    );
    if (confirmed != true || !mounted) return;

    final int images = CacheManager.clearImages();
    final int content = await ref
        .read(animeRepositoryProvider)
        .clearCacheAndMeasure();
    final int freed = images + content;
    ref.invalidate(animeRepositoryProvider);
    ref.invalidate(latestFeedProvider);
    ref.invalidate(featuredBatchesProvider);
    ref.invalidate(featuredFeedProvider);
    if (!mounted) return;
    setState(() => _cacheBytes = CacheManager.imageBytes);
    unawaited(_refreshCacheSize());

    AppToast.show(context, l10n.cacheCleared(formatBytes(context, freed)));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final DownloadPreferences prefs = ref.watch(downloadPreferencesProvider);
    final DownloadPreferencesController controller = ref.read(
      downloadPreferencesProvider.notifier,
    );
    final int downloadBytes =
        ref.watch(downloadBytesProvider).asData?.value ?? 0;
    final int totalUsed = _cacheBytes + downloadBytes;

    final DataSaverState saver = ref.watch(dataSaverProvider);

    return SettingsSection(
      title: l10n.settingsSectionDownloads,
      children: <Widget>[
        SettingsRow(
          icon: AppIcons.leaf,
          title: l10n.dataSaverTitle,
          value: switch (saver.mode) {
            DataSaverMode.off => l10n.dataSaverOff,
            DataSaverMode.mobile => l10n.dataSaverMobile,
            DataSaverMode.always => l10n.dataSaverAlways,
          },
          onTap: () async {
            final DataSaverMode? mode =
                await showSettingsChoiceSheet<DataSaverMode>(
                  context,
                  title: l10n.dataSaverTitle,
                  selected: saver.mode,
                  options: <ChoiceOption<DataSaverMode>>[
                    ChoiceOption<DataSaverMode>(
                      value: DataSaverMode.off,
                      label: l10n.dataSaverOff,
                    ),
                    ChoiceOption<DataSaverMode>(
                      value: DataSaverMode.mobile,
                      label: l10n.dataSaverMobile,
                    ),
                    ChoiceOption<DataSaverMode>(
                      value: DataSaverMode.always,
                      label: l10n.dataSaverAlways,
                    ),
                  ],
                );
            if (mode == null) return;
            await ref.read(dataSaverProvider.notifier).setMode(mode);
          },
        ),
        SettingsRow(
          icon: AppIcons.downloadSimple,
          title: l10n.settingsDownloadQuality,
          value: prefs.quality.resolution,
          onTap: () async {
            final DownloadQuality? quality =
                await showSettingsChoiceSheet<DownloadQuality>(
                  context,
                  title: l10n.settingsDownloadQuality,
                  selected: prefs.quality,
                  options: <ChoiceOption<DownloadQuality>>[
                    for (final DownloadQuality value in DownloadQuality.values)
                      ChoiceOption<DownloadQuality>(
                        value: value,
                        label: value.resolution,
                      ),
                  ],
                );
            if (quality == null) return;
            await controller.update(prefs.copyWith(quality: quality));
          },
        ),
        SettingsRow(
          icon: AppIcons.arrowCircleDown,
          title: l10n.settingsFallbackQuality,
          value: prefs.fallbackQuality.resolution,
          onTap: () async {
            final DownloadQuality? quality =
                await showSettingsChoiceSheet<DownloadQuality>(
                  context,
                  title: l10n.settingsFallbackQuality,
                  selected: prefs.fallbackQuality,
                  options: <ChoiceOption<DownloadQuality>>[
                    for (final DownloadQuality value in DownloadQuality.values)
                      ChoiceOption<DownloadQuality>(
                        value: value,
                        label: value.resolution,
                      ),
                  ],
                );
            if (quality == null) return;
            await controller.update(prefs.copyWith(fallbackQuality: quality));
          },
        ),
        SettingsRow(
          icon: AppIcons.hardDrives,
          title: l10n.downloadStorageLocation,
          value: prefs.storageLocation == DownloadStorageLocation.app
              ? l10n.downloadStorageApp
              : l10n.downloadStorageExternal,
          onTap: () async {
            final DownloadStorageLocation? location =
                await showSettingsChoiceSheet<DownloadStorageLocation>(
                  context,
                  title: l10n.downloadStorageLocation,
                  selected: prefs.storageLocation,
                  options: <ChoiceOption<DownloadStorageLocation>>[
                    ChoiceOption<DownloadStorageLocation>(
                      value: DownloadStorageLocation.external,
                      label: l10n.downloadStorageExternal,
                    ),
                    ChoiceOption<DownloadStorageLocation>(
                      value: DownloadStorageLocation.app,
                      label: l10n.downloadStorageApp,
                    ),
                  ],
                );
            if (location == null) return;
            await controller.update(prefs.copyWith(storageLocation: location));
          },
        ),
        SettingsSwitchRow(
          icon: AppIcons.wifiHigh,
          title: l10n.settingsWifiOnly,
          value: prefs.wifiOnly,
          onChanged: (bool value) =>
              controller.update(prefs.copyWith(wifiOnly: value)),
        ),
        SettingsRow(
          icon: AppIcons.gauge,
          title: l10n.settingsMaxSpeed,
          value: _speedText(l10n, prefs.maxSpeedMbps),
          onTap: () async {
            final int? speed = await showSettingsChoiceSheet<int>(
              context,
              title: l10n.settingsMaxSpeed,
              selected: prefs.maxSpeedMbps,
              options: <ChoiceOption<int>>[
                for (final int value in _speeds)
                  ChoiceOption<int>(
                    value: value,
                    label: _speedText(l10n, value),
                  ),
              ],
            );
            if (speed == null) return;
            await controller.update(prefs.copyWith(maxSpeedMbps: speed));
          },
        ),
        SettingsRow(
          icon: AppIcons.stack,
          title: l10n.settingsConcurrent,
          value: '${prefs.concurrentDownloads}',
          onTap: () async {
            final int? count = await showSettingsChoiceSheet<int>(
              context,
              title: l10n.settingsConcurrent,
              selected: prefs.concurrentDownloads,
              options: <ChoiceOption<int>>[
                for (final int value in _concurrent)
                  ChoiceOption<int>(value: value, label: '$value'),
              ],
            );
            if (count == null) return;
            await controller.update(prefs.copyWith(concurrentDownloads: count));
          },
        ),
        SettingsSwitchRow(
          icon: AppIcons.trash,
          title: l10n.settingsDeleteAfterWatch,
          value: prefs.deleteAfterWatch,
          onChanged: (bool value) =>
              controller.update(prefs.copyWith(deleteAfterWatch: value)),
        ),
        SettingsSwitchRow(
          icon: AppIcons.images,
          title: l10n.settingsShowInGallery,
          value: prefs.showInGallery,
          onChanged: (bool value) =>
              controller.update(prefs.copyWith(showInGallery: value)),
        ),
        SettingsSwitchRow(
          icon: AppIcons.bellSimple,
          title: l10n.settingsDownloadNotifications,
          value: prefs.notifications,
          onChanged: (bool value) =>
              controller.update(prefs.copyWith(notifications: value)),
        ),
        SettingsSwitchRow(
          icon: AppIcons.playCircle,
          title: l10n.settingsAutoResume,
          value: prefs.autoResume,
          onChanged: (bool value) =>
              controller.update(prefs.copyWith(autoResume: value)),
        ),
        SettingsRow(
          icon: AppIcons.hardDrives,
          title: l10n.settingsStorageUsed,
          value: formatBytes(context, totalUsed),
          footer: ClipRRect(
            borderRadius: AppRadii.pillShape,
            child: LinearProgressIndicator(
              value: CacheManager.usageFraction,
              minHeight: 3,
              backgroundColor: scheme.surfaceContainerHighest,
              color: scheme.primary,
            ),
          ),
        ),
        SettingsRow(
          icon: AppIcons.broom,
          title: l10n.settingsClearCache,
          onTap: () => _clearCache(l10n),
        ),
        SettingsRow(
          icon: AppIcons.trash,
          title: l10n.settingsDeleteAllDownloads,
          destructive: true,
          onTap: () => _deleteDownloads(context, ref, l10n),
        ),
      ],
    );
  }
}
