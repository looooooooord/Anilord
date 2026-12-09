import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/updates/update_manifest.dart';
import 'package:anilord/core/updates/update_service.dart';
import 'package:anilord/core/updates/update_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';
import 'package:anilord/features/settings/presentation/widgets/problem_report_sheet.dart';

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

  void _message(String text) {
    AppToast.show(context, text);
  }

  Future<void> _checkUpdates() async {
    if (_checking) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() => _checking = true);
    final UpdateCheckResult result = await UpdateService.instance.check(
      force: true,
    );
    if (!mounted) return;
    setState(() => _checking = false);

    if (result.status == UpdateCheckStatus.failed) {
      _message(l10n.updateCheckFailed);
      return;
    }
    final UpdateCheck? check = result.check;
    if (result.hasUpdate && check != null) {
      await UpdateSheet.show(context, check);
      return;
    }
    // Tell the user exactly what the app found, so a false "up to date"
    // can be traced to the installed or the published build number.
    final PackageInfo info = await PackageInfo.fromPlatform();
    final UpdateManifest? manifest = await UpdateService.instance.fetchManifest();
    if (!mounted) return;
    _message(
      'Installed ${info.version} (${info.buildNumber}) — '
      'latest ${manifest?.version ?? '?'} (${manifest?.versionCode ?? '?'})',
    );
  }

  Future<void> _openChangelog() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final UpdateManifest? manifest = await UpdateService.instance
        .fetchManifest();
    if (!mounted) return;
    if (manifest == null) {
      _message(l10n.changelogEmpty);
      return;
    }
    final UpdateNotes notes = manifest.notesFor(
      Localizations.localeOf(context).languageCode,
    );
    if (notes.isEmpty) {
      _message(l10n.changelogEmpty);
      return;
    }
    await UpdateSheet.showNotes(context, version: manifest.version, notes: notes);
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
          icon: PhosphorIconsRegular.info,
          title: 'Version ${ref.watch(appInfoProvider).asData?.value.version ?? ''} '
              '(${ref.watch(appInfoProvider).asData?.value.buildNumber ?? ''})',
          onTap: null,
        ),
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
