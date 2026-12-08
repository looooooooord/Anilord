import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/downloads/domain/download_preferences.dart';
import 'package:anilord/features/notifications/data/notification_settings_controller.dart';
import 'package:anilord/features/player/domain/player_preferences.dart';
import 'package:anilord/features/privacy/presentation/privacy_section.dart';
import 'package:anilord/features/settings/presentation/sections/about_section.dart';
import 'package:anilord/features/settings/presentation/sections/appearance_section.dart';
import 'package:anilord/features/settings/presentation/sections/content_section.dart';
import 'package:anilord/features/settings/presentation/sections/downloads_section.dart';
import 'package:anilord/features/settings/presentation/sections/notifications_section.dart';
import 'package:anilord/features/settings/presentation/sections/player_section.dart';
import 'package:anilord/features/settings/presentation/widgets/app_footer.dart';
import 'package:anilord/features/settings/presentation/widgets/diagnostics_sheet.dart';
import 'package:anilord/features/settings/presentation/widgets/problem_report_sheet.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';

/// One settings page: a title bar over a list of the same grouped sections the
/// settings home links to. Nothing is re-implemented here; every page hosts
/// the sections that already own their option.
class SettingsDetailScaffold extends StatelessWidget {
  const SettingsDetailScaffold({
    required this.title,
    required this.children,
    super.key,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(title),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.xl,
          ),
          children: children,
        ),
      ),
    );
  }
}

class PlayerSettingsScreen extends StatelessWidget {
  const PlayerSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SettingsDetailScaffold(
      title: l10n.settingsSectionPlayer,
      children: const <Widget>[PlayerSection()],
    );
  }
}

class ContentSettingsScreen extends StatelessWidget {
  const ContentSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SettingsDetailScaffold(
      title: l10n.settingsSectionContent,
      children: const <Widget>[ContentSection()],
    );
  }
}

class DownloadsSettingsScreen extends StatelessWidget {
  const DownloadsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SettingsDetailScaffold(
      title: l10n.settingsSectionDownloads,
      children: const <Widget>[DownloadsSection()],
    );
  }
}

class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SettingsDetailScaffold(
      title: l10n.settingsAppearanceLanguage,
      children: const <Widget>[AppearanceSection()],
    );
  }
}

class NotificationsSettingsScreen extends StatelessWidget {
  const NotificationsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SettingsDetailScaffold(
      title: l10n.settingsSectionNotifications,
      children: const <Widget>[NotificationsSection()],
    );
  }
}

class PrivacySecurityScreen extends StatelessWidget {
  const PrivacySecurityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsDetailScaffold(
      title: AppLocalizations.of(context).privacySecurityTitle,
      children: const <Widget>[PrivacySection()],
    );
  }
}

/// «المساعدة»: the ways to report a problem and hand over the diagnostics.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SettingsDetailScaffold(
      title: l10n.helpTitle,
      children: <Widget>[
        SettingsSection(
          title: l10n.helpTitle,
          children: <Widget>[
            SettingsRow(
              icon: PhosphorIconsRegular.warningCircle,
              title: l10n.reportProblemAction,
              onTap: () => AppSheets.raw<void>(
                context,
                builder: (BuildContext context) => const ProblemReportSheet(),
              ),
            ),
            SettingsRow(
              icon: PhosphorIconsRegular.bug,
              title: l10n.diagnosticsTitle,
              onTap: () => showDiagnosticsSheet(context),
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
          ],
        ),
      ],
    );
  }
}

/// «حول التطبيق»: updates, changelog and legal text, with the reset at the end.
class AboutSettingsScreen extends StatelessWidget {
  const AboutSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SettingsDetailScaffold(
      title: l10n.settingsSectionAbout,
      children: const <Widget>[
        AboutSection(),
        ResetSettingsTile(),
        AppFooter(),
      ],
    );
  }
}

/// Returns every preferences-backed choice to its default without touching the
/// account, the library, the downloads or the age gate.
class ResetSettingsTile extends ConsumerWidget {
  const ResetSettingsTile({super.key});

  static const List<String> _keys = <String>[
    StorageKeys.themeMode,
    StorageKeys.amoledBlack,
    StorageKeys.cardLayout,
    StorageKeys.textScale,
    StorageKeys.digits,
    StorageKeys.density,
    StorageKeys.locale,
    StorageKeys.playerPreferences,
    StorageKeys.downloadPreferences,
    StorageKeys.notificationPreferences,
    StorageKeys.dataSaverMode,
  ];

  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await AppSheets.dialog<bool>(
      context,
      title: l10n.resetSettingsTitle,
      message: l10n.resetSettingsBody,
      secondaryLabel: l10n.cancel,
      secondaryValue: false,
      primaryLabel: l10n.resetSettingsAction,
      primaryValue: true,
      destructive: true,
    );
    if (confirmed != true || !context.mounted) return;

    final preferences = ref.read(sharedPreferencesProvider);
    for (final String key in _keys) {
      await preferences.remove(key);
    }
    // Rebuild each choice from the now-empty storage, so the change applies
    // at once instead of after a restart.
    ref.invalidate(appSettingsProvider);
    ref.invalidate(themeControllerProvider);
    ref.invalidate(amoledModeProvider);
    ref.invalidate(localeControllerProvider);
    ref.invalidate(playerPreferencesProvider);
    ref.invalidate(downloadPreferencesProvider);
    ref.invalidate(notificationSettingsProvider);
    ref.invalidate(dataSaverProvider);
    if (context.mounted) AppToast.show(context, l10n.resetSettingsDone);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SettingsSection(
      children: <Widget>[
        SettingsRow(
          icon: PhosphorIconsRegular.arrowCounterClockwise,
          title: l10n.resetSettingsAction,
          onTap: () => _reset(context, ref),
        ),
      ],
    );
  }
}
