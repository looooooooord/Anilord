import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/settings/presentation/widgets/problem_report_sheet.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';

/// «الخصوصية والأمان»: the legal pages and the problem report form live in
/// their own group instead of hiding at the bottom of About.
class PrivacySection extends StatelessWidget {
  const PrivacySection({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SettingsSection(
      title: l10n.settingsSectionPrivacy,
      children: <Widget>[
        SettingsRow(
          icon: AppIcons.shieldCheck,
          title: l10n.privacyTitle,
          onTap: () => context.push(AppRoutes.privacy),
        ),
        SettingsRow(
          icon: AppIcons.fileText,
          title: l10n.termsTitle,
          onTap: () => context.push(AppRoutes.terms),
        ),
        SettingsRow(
          icon: AppIcons.warningCircle,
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
