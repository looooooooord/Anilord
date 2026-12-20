import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/settings/data/app_update_service.dart';
import 'package:anilord/features/settings/presentation/widgets/problem_report_sheet.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:url_launcher/url_launcher.dart';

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
          icon: PhosphorIconsRegular.arrowClockwise,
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
          icon: PhosphorIconsRegular.fileText,
          title: l10n.settingsChangelog,
          onTap: _openChangelog,
        ),
        SettingsRow(
          icon: PhosphorIconsRegular.shieldCheck,
          title: l10n.privacyTitle,
          onTap: () => context.push(AppRoutes.privacy),
        ),
        SettingsRow(
          icon: PhosphorIconsRegular.fileText,
          title: l10n.termsTitle,
          onTap: () => context.push(AppRoutes.terms),
        ),
        SettingsRow(
          icon: PhosphorIconsRegular.warningCircle,
          title: l10n.reportProblemAction,
          onTap: () => AppSheets.raw<void>(
            context,
            builder: (BuildContext context) => const ProblemReportSheet(),
          ),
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
