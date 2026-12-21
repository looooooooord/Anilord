import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/floating_nav_bar.dart';
import 'package:anilord/features/notifications/presentation/widgets/notification_bell.dart';
import 'package:anilord/features/settings/presentation/sections/about_section.dart';
import 'package:anilord/features/settings/presentation/sections/appearance_section.dart';
import 'package:anilord/features/settings/presentation/sections/content_section.dart';
import 'package:anilord/features/settings/presentation/sections/downloads_section.dart';
import 'package:anilord/features/settings/presentation/sections/help_section.dart';
import 'package:anilord/features/settings/presentation/sections/notifications_section.dart';
import 'package:anilord/features/settings/presentation/sections/player_section.dart';
import 'package:anilord/features/settings/presentation/sections/privacy_section.dart';
import 'package:anilord/features/settings/presentation/widgets/app_footer.dart';
import 'package:anilord/features/settings/presentation/widgets/profile_header.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';
import 'package:anilord/features/watch_stats/presentation/watch_stats_quick_glance.dart';
import 'package:material_ui/material_ui.dart';

/// The settings tab: profile and stats first, then the three groups — app
/// (appearance, notifications, privacy), watching (player, content, downloads)
/// and more (help, about with the logo, version and reset). On a tablet the
/// profile and stats become a left pane and the groups scroll on the right.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: <Widget>[
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final bool wide = constraints.maxWidth >= AppBreakpoints.tablet;
                return Align(
                  alignment: AlignmentDirectional.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppBreakpoints.desktop,
                    ),
                    child: wide
                        ? _TabletSettings(
                            availableHeight: constraints.maxHeight,
                          )
                        : _PhoneSettings(
                            availableHeight: constraints.maxHeight,
                          ),
                  ),
                );
              },
            ),
            const PositionedDirectional(
              top: 0,
              end: AppSpacing.sm,
              child: NotificationBell(),
            ),
          ],
        ),
      ),
    );
  }
}

/// The grouped sections in their fixed order, shared by both layouts.
List<Widget> _sections(AppLocalizations l10n) => <Widget>[
  // The app group comes first, then watching; each header appears once.
  SettingsGroupHeader(title: l10n.settingsGroupApp, first: true),
  const AppearanceSection(),
  const NotificationsSection(),
  const PrivacySection(),
  SettingsGroupHeader(title: l10n.settingsGroupWatch),
  const PlayerSection(),
  const ContentSection(),
  const DownloadsSection(),
  SettingsGroupHeader(title: l10n.settingsGroupOther),
  const HelpSection(),
  const AboutSection(),
  const AppFooter(),
];

class _PhoneSettings extends StatelessWidget {
  const _PhoneSettings({required this.availableHeight});

  final double availableHeight;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return ListView(
      padding: EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.xl,
        AppSpacing.md,
        FloatingNavBar.reservedHeight(context) + AppSpacing.xl,
      ),
      children: <Widget>[
        const ProfileHeader(),
        const SizedBox(height: AppSpacing.md),
        const WatchStatsQuickGlance(),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            vertical: AppSpacing.xl,
          ),
          child: Divider(
            height: AppSizes.hairline,
            thickness: AppSizes.hairline,
            color: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: 0.08),
          ),
        ),
        ..._sections(l10n),
      ],
    );
  }
}

class _TabletSettings extends StatelessWidget {
  const _TabletSettings({required this.availableHeight});

  final double availableHeight;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final double bottom =
        FloatingNavBar.reservedHeight(context) + AppSpacing.xl;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 300,
          child: ListView(
            padding: EdgeInsetsDirectional.fromSTEB(
              AppSpacing.xl,
              AppSpacing.xl,
              AppSpacing.lg,
              bottom,
            ),
            children: const <Widget>[
              ProfileHeader(),
              SizedBox(height: AppSpacing.lg),
              WatchStatsQuickGlance(),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsetsDirectional.fromSTEB(
              AppSpacing.lg,
              AppSpacing.xl,
              AppSpacing.xl,
              bottom,
            ),
            children: _sections(l10n),
          ),
        ),
      ],
    );
  }
}
