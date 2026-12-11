import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/floating_nav_bar.dart';
import 'package:anilord/features/notifications/presentation/widgets/notification_bell.dart';
import 'package:anilord/features/privacy/presentation/privacy_section.dart';
import 'package:anilord/features/settings/presentation/sections/about_section.dart';
import 'package:anilord/features/settings/presentation/sections/appearance_section.dart';
import 'package:anilord/features/settings/presentation/sections/content_section.dart';
import 'package:anilord/features/settings/presentation/sections/downloads_section.dart';
import 'package:anilord/features/settings/presentation/sections/notifications_section.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/features/player/domain/player_preferences.dart';
import 'package:anilord/features/settings/presentation/sections/player_section.dart';
import 'package:anilord/features/settings/presentation/settings_detail_screens.dart';
import 'package:anilord/features/settings/presentation/widgets/app_footer.dart';
import 'package:anilord/features/settings/presentation/widgets/profile_header.dart';
import 'package:anilord/features/settings/presentation/widgets/problem_report_sheet.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';
import 'package:anilord/features/watch_stats/presentation/watch_stats_quick_glance.dart';

/// The settings tab: who you are, what you have watched, then three doors —
/// the app, watching, and everything else. Each door opens its own page, so
/// the home stays short on a phone and splits into two panes on a tablet.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  /// The group open on the right pane of a tablet.
  int _group = 0;

  static const double _twoPaneBreakpoint = 840;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            if (constraints.maxWidth >= _twoPaneBreakpoint) {
              return _twoPane(context);
            }
            return _singlePane(context);
          },
        ),
      ),
    );
  }

  Widget _singlePane(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        FloatingNavBar.reservedHeight(context) + AppSpacing.xl,
      ),
      children: <Widget>[
        // The bell lives in the header, on the same line as the top of the
        // profile block, so it can never float over a row.
        const _SettingsHeader(),
        const ProfileHeader(),
        const SizedBox(height: AppSpacing.lg),
        const WatchStatsQuickGlance(),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            vertical: AppSpacing.xl,
          ),
          child: Divider(
            height: 0.5,
            thickness: 0.5,
            color: scheme.onSurface.withValues(alpha: 0.08),
          ),
        ),
        _WatchingCard(l10n: l10n),
        _AppCard(l10n: l10n),
        _OtherCard(l10n: l10n),
      ],
    );
  }

  /// A tablet keeps the three doors on the left and the chosen one on the
  /// right, so switching never pushes a page over the whole screen.
  Widget _twoPane(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<String> titles = <String>[
      l10n.settingsGroupWatching,
      l10n.settingsGroupApp,
      l10n.settingsGroupOther,
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 300,
          child: ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.sm,
              AppSpacing.xl,
            ),
            children: <Widget>[
              const _SettingsHeader(),
              const ProfileHeader(),
              const SizedBox(height: AppSpacing.lg),
              const WatchStatsQuickGlance(),
              const SizedBox(height: AppSpacing.xl),
              for (int index = 0; index < titles.length; index++)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    bottom: AppSpacing.xs,
                  ),
                  child: _GroupTile(
                    title: titles[index],
                    selected: index == _group,
                    onTap: () => setState(() => _group = index),
                  ),
                ),
            ],
          ),
        ),
        const VerticalDivider(width: 1, thickness: 0.5),
        Expanded(
          child: ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.lg,
              AppSpacing.xl,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
            children: switch (_group) {
              0 => const <Widget>[
                PlayerSection(),
                ContentSection(),
                DownloadsSection(),
              ],
              1 => const <Widget>[
                AppearanceSection(),
                NotificationsSection(),
                PrivacySection(),
              ],
              _ => <Widget>[
                _HelpInline(l10n: l10n),
                const AboutSection(),
                const ResetSettingsTile(),
                const AppFooter(),
              ],
            },
          ),
        ),
      ],
    );
  }
}

/// The top line of the settings: a quiet label and the bell, both inside the
/// scrolling header instead of floating over the rows.
class _SettingsHeader extends StatelessWidget {
  const _SettingsHeader();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);

    return SizedBox(
      height: 48,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              l10n.settingsTab,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const NotificationBell(),
        ],
      ),
    );
  }
}

/// «المشاهدة»: the player, what is shown, and downloads.
class _WatchingCard extends ConsumerWidget {
  const _WatchingCard({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlayerPreferences prefs = ref.watch(playerPreferencesProvider);
    final String quality = prefs.quality ?? l10n.qualityHighest;
    return SettingsSection(
      title: l10n.settingsGroupWatching,
      children: <Widget>[
        SettingsRow(
          icon: PhosphorIconsRegular.television,
          title: l10n.settingsSectionPlayer,
          value: quality,
          onTap: () => context.push(AppRoutes.settingsPlayer),
        ),
        SettingsRow(
          icon: PhosphorIconsRegular.funnel,
          title: l10n.settingsSectionContent,
          onTap: () => context.push(AppRoutes.settingsContent),
        ),
        SettingsRow(
          icon: PhosphorIconsRegular.downloadSimple,
          title: l10n.settingsSectionDownloads,
          onTap: () => context.push(AppRoutes.settingsDownloads),
        ),
      ],
    );
  }
}

/// «التطبيق»: appearance and language, notifications, privacy.
class _AppCard extends ConsumerWidget {
  const _AppCard({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String themeLabel = switch (ref.watch(themeControllerProvider)) {
      AppThemeMode.system => l10n.themeSystem,
      AppThemeMode.light => l10n.themeLight,
      AppThemeMode.dark => l10n.themeDark,
    };
    return SettingsSection(
      title: l10n.settingsGroupApp,
      children: <Widget>[
        SettingsRow(
          icon: PhosphorIconsRegular.palette,
          title: l10n.settingsAppearanceLanguage,
          value: themeLabel,
          onTap: () => context.push(AppRoutes.settingsAppearance),
        ),
        SettingsRow(
          icon: PhosphorIconsRegular.bell,
          title: l10n.settingsSectionNotifications,
          onTap: () => context.push(AppRoutes.settingsNotifications),
        ),
        SettingsRow(
          icon: PhosphorIconsRegular.shieldCheck,
          title: l10n.privacyTitle,
          onTap: () => context.push(AppRoutes.settingsPrivacy),
        ),
      ],
    );
  }
}

/// «أخرى»: the help page and the about page.
class _OtherCard extends StatelessWidget {
  const _OtherCard({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return SettingsSection(
      title: l10n.settingsGroupOther,
      children: <Widget>[
        SettingsRow(
          icon: PhosphorIconsRegular.question,
          title: l10n.helpTitle,
          onTap: () => context.push(AppRoutes.settingsHelp),
        ),
        SettingsRow(
          icon: PhosphorIconsRegular.info,
          title: l10n.settingsSectionAbout,
          onTap: () => context.push(AppRoutes.settingsAbout),
        ),
      ],
    );
  }
}

/// The help content, rendered in the tablet's right pane.
class _HelpInline extends StatelessWidget {
  const _HelpInline({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return SettingsSection(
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
    );
  }
}

/// One door in the tablet's left pane.
class _GroupTile extends StatelessWidget {
  const _GroupTile({
    required this.title,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.largeShape,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          curve: AppCurves.standard,
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary.withValues(alpha: 0.1)
                : Colors.transparent,
            borderRadius: AppRadii.largeShape,
          ),
          child: Text(
            title,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: selected ? scheme.primary : scheme.onSurface,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}
