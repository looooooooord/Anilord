import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:anilord/core/constants/app_links.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';

/// «المساعدة»: a short usage guide, common questions, and a direct mail link.
class HelpSection extends StatelessWidget {
  const HelpSection({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SettingsSection(
      title: l10n.settingsSectionHelp,
      children: <Widget>[
        SettingsRow(
          icon: AppIcons.bookOpenText,
          title: l10n.settingsHelpGuide,
          subtitle: l10n.settingsHelpGuideHint,
          onTap: () => context.push(AppRoutes.helpGuide),
        ),
        SettingsRow(
          icon: AppIcons.question,
          title: l10n.settingsHelpFaq,
          onTap: () => context.push(AppRoutes.helpFaq),
        ),
        SettingsRow(
          icon: AppIcons.envelopeSimple,
          title: l10n.helpContactTitle,
          value: supportEmail,
          onTap: () => launchUrl(
            Uri(scheme: 'mailto', path: supportEmail),
            mode: LaunchMode.externalApplication,
          ),
        ),
      ],
    );
  }
}
