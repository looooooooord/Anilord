import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/features/downloads/domain/download_preferences.dart';
import 'package:anilord/features/notifications/data/notification_settings_controller.dart';
import 'package:anilord/features/player/domain/player_preferences.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/settings/data/app_update_service.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';

final appInfoProvider = FutureProvider<PackageInfo>(
  (ref) => PackageInfo.fromPlatform(),
);

class AboutSection extends ConsumerStatefulWidget {
  const AboutSection({super.key});

  @override
  ConsumerState<AboutSection> createState() => _AboutSectionState();
}

class _AboutSectionState extends ConsumerState<AboutSection> {
  bool _checking = false;

  String get _version => ref.read(appInfoProvider).asData?.value.version ?? '';

  void _message(String text) {
    AppToast.show(context, text);
  }

  Future<void> _checkUpdates() async {
    if (_checking) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() => _checking = true);
    final AppRelease? release = await AppUpdateService.instance.latestRelease();
    if (!mounted) return;
    setState(() => _checking = false);

    if (release == null) {
      _message(l10n.updateCheckFailed);
      return;
    }
    if (AppUpdateService.isNewer(release.version, _version)) {
      await _showRelease(l10n, release, downloadable: true);
    } else {
      _message(l10n.upToDate);
    }
  }

  Future<void> _openChangelog() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppRelease? release = await AppUpdateService.instance
        .releaseForVersion(_version);
    if (!mounted) return;
    if (release == null || release.notes.trim().isEmpty) {
      _message(l10n.changelogEmpty);
      return;
    }
    await _showRelease(l10n, release, downloadable: false);
  }

  Future<void> _showRelease(
    AppLocalizations l10n,
    AppRelease release, {
    required bool downloadable,
  }) {
    return AppSheets.raw<void>(
      context,
      builder: (BuildContext context) => _ReleaseSheet(
        release: release,
        downloadable: downloadable,
        title: downloadable
            ? l10n.updateAvailableTitle(release.version)
            : l10n.settingsChangelog,
      ),
    );
  }

  /// Resets every preference to its default. The library, downloads, watch
  /// progress and account are not preferences and stay untouched.
  Future<void> _resetSettings() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await AppSheets.dialog<bool>(
      context,
      title: l10n.settingsResetTitle,
      message: l10n.settingsResetBody,
      primaryLabel: l10n.settingsReset,
      primaryValue: true,
      secondaryLabel: l10n.cancel,
      secondaryValue: false,
    );
    if (confirmed != true || !mounted) return;

    await ref.read(appSettingsProvider.notifier).reset();
    await ref
        .read(themeControllerProvider.notifier)
        .select(AppThemeMode.system);
    await ref.read(amoledModeProvider.notifier).setEnabled(false);
    await ref.read(localeControllerProvider.notifier).select(defaultLocale);
    await ref
        .read(playerPreferencesProvider.notifier)
        .update(const PlayerPreferences());
    await ref
        .read(downloadPreferencesProvider.notifier)
        .update(const DownloadPreferences());
    await ref.read(contentPreferencesProvider.notifier).select(<ContentKind>{
      ...ContentKind.values,
    });
    final notifier = ref.read(notificationSettingsProvider.notifier);
    await notifier.setQuietHours(false);
    await notifier.setQuietFrom(0);
    await notifier.setQuietTo(8 * 60);
    final current = ref.read(notificationSettingsProvider);
    if (!current.newEpisodes) await notifier.setNewEpisodes(true);
    if (!current.libraryAlerts) await notifier.setLibraryAlerts(true);
    if (mounted) AppToast.success(context, l10n.settingsResetDone);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    ref.watch(appInfoProvider);

    return SettingsSection(
      title: l10n.settingsSectionAbout,
      children: <Widget>[
        SettingsRow(
          icon: AppIcons.arrowClockwise,
          title: l10n.settingsCheckUpdates,
          onTap: _checking ? null : _checkUpdates,
          trailing: _checking
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: scheme.primary,
                  ),
                )
              : null,
        ),
        SettingsRow(
          icon: AppIcons.fileText,
          title: l10n.settingsChangelog,
          onTap: _openChangelog,
        ),
        SettingsRow(
          icon: AppIcons.arrowCounterClockwise,
          title: l10n.settingsReset,
          destructive: true,
          onTap: _resetSettings,
        ),
      ],
    );
  }
}

class _ReleaseSheet extends StatelessWidget {
  const _ReleaseSheet({
    required this.release,
    required this.downloadable,
    required this.title,
  });

  final AppRelease release;
  final bool downloadable;
  final String title;

  Future<void> _download() async {
    final String? url = AppUpdateService.apkUrl(release);
    if (url == null) return;
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                  borderRadius: AppRadii.pillShape,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              title,
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.start,
            ),
            const SizedBox(height: AppSpacing.md),
            Flexible(
              child: SingleChildScrollView(
                child: Text(
                  release.notes.trim().isEmpty
                      ? l10n.changelogEmpty
                      : release.notes.trim(),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.7,
                  ),
                ),
              ),
            ),
            if (downloadable) ...<Widget>[
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: _download,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppRadii.pillShape,
                  ),
                  textStyle: theme.textTheme.labelLarge,
                ),
                child: Text(l10n.updateDownload),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
