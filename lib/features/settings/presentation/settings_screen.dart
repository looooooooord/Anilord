import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/floating_nav_bar.dart';
import 'package:anilord/features/notifications/presentation/widgets/notification_bell.dart';
import 'package:anilord/features/settings/presentation/sections/about_section.dart';
import 'package:anilord/features/settings/presentation/widgets/app_footer.dart';
import 'package:anilord/features/settings/presentation/sections/appearance_section.dart';
import 'package:anilord/features/settings/presentation/sections/downloads_section.dart';
import 'package:anilord/features/settings/presentation/sections/content_section.dart';
import 'package:anilord/features/settings/presentation/sections/notifications_section.dart';
import 'package:anilord/features/settings/presentation/sections/player_section.dart';
import 'package:anilord/features/privacy/presentation/privacy_section.dart';
import 'package:anilord/features/settings/presentation/widgets/profile_header.dart';
import 'package:anilord/features/sync/presentation/sync_status_tile.dart';
import 'package:anilord/features/watch_stats/presentation/watch_stats_quick_glance.dart';

/// The settings tab: the profile first, then the five groups of choices and
/// the account row, on one calm scrolling page.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: <Widget>[
            ListView(
              padding: EdgeInsetsDirectional.fromSTEB(
                AppSpacing.md,
                AppSpacing.xl,
            AppSpacing.md,
            FloatingNavBar.reservedHeight(context) + AppSpacing.xl,
          ),
          children: <Widget>[
            const ProfileHeader(),
            const SyncStatusTile(),
            const SizedBox(height: AppSpacing.md),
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
            const AppearanceSection(),
            const PlayerSection(),
            const DownloadsSection(),
            const ContentSection(),
            const NotificationsSection(),
            const PrivacySection(),
            const AboutSection(),
            const AppFooter(),
          ],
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
