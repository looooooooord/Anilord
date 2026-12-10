import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/features/settings/presentation/sections/about_section.dart';

/// The mark, the name and the build number, closing the settings page.
class AppFooter extends ConsumerStatefulWidget {
  const AppFooter({super.key});

  @override
  ConsumerState<AppFooter> createState() => _AppFooterState();
}

class _AppFooterState extends ConsumerState<AppFooter> {
  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final PackageInfo? info = ref.watch(appInfoProvider).asData?.value;
    final String version = info?.version ?? '';
    final String build = info?.buildNumber ?? '';
    final String versionText = version.isEmpty
        ? ''
        : l10n.versionLabel(build.isEmpty ? version : '$version ($build)');

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        children: <Widget>[
          Opacity(
            opacity: 0.9,
            child: Image.asset(
              'assets/branding/splash_mark.png',
              width: 48,
              height: 48,
              filterQuality: FilterQuality.high,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.appName,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            l10n.copyrightLabel,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontSize: 11,
            ),
          ),
          if (versionText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xxs,
              ),
              child: Text(
                versionText,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
