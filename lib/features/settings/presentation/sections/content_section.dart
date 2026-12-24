import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/core/widgets/content_kind_chooser.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

String _kindLabel(AppLocalizations l10n, ContentKind kind) => switch (kind) {
  ContentKind.anime => l10n.contentAnime,
  ContentKind.dubbed => l10n.contentDubbed,
};

/// The chosen kinds as the row value: «الكل» or the names, joined.
String _contentLabel(AppLocalizations l10n, ContentPreferences content) {
  if (content.kinds.length == ContentKind.values.length) return l10n.contentAll;
  return <ContentKind>[
    for (final ContentKind kind in ContentKind.values)
      if (content.kinds.contains(kind)) kind,
  ].map((ContentKind kind) => _kindLabel(l10n, kind)).join(' · ');
}

/// The content sheet: three clean rows, one of them «الكل».
Future<void> _selectContent(BuildContext context, WidgetRef ref) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final ThemeData theme = Theme.of(context);
  final ColorScheme scheme = theme.colorScheme;
  Set<ContentKind> draft = <ContentKind>{
    ...ref.read(contentPreferencesProvider).kinds,
  };

  await AppSheets.show<void>(
    context,
    title: l10n.contentTitle,
    footer: Builder(
      builder: (BuildContext footerContext) => FilledButton(
        onPressed: () async {
          await ref.read(contentPreferencesProvider.notifier).select(draft);
          if (footerContext.mounted) {
            Navigator.of(footerContext).pop();
          }
        },
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, AppSizes.buttonHeight),
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.pillShape,
          ),
          textStyle: theme.textTheme.labelLarge,
        ),
        child: Text(l10n.settingsApply),
      ),
    ),
    body: StatefulBuilder(
      builder: (BuildContext context, StateSetter setSheet) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ContentKindChooser(
              selected: draft,
              onChanged: (Set<ContentKind> next) =>
                  setSheet(() => draft = next),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              l10n.contentSheetHint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// «المحتوى المعروض»: what the app shows, in one group.
class ContentSection extends ConsumerWidget {
  const ContentSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final ContentPreferences content = ref.watch(contentPreferencesProvider);
    final bool unlocked = ref.watch(adultUnlockedProvider);
    final bool enabled = ref.watch(adultContentEnabledProvider);

    return SettingsSection(
      title: l10n.settingsSectionContent,
      children: <Widget>[
        SettingsRow(
          icon: AppIcons.funnel,
          title: l10n.contentTitle,
          value: _contentLabel(l10n, content),
          onTap: () => _selectContent(context, ref),
        ),
        SettingsRow(
          icon: AppIcons.shieldChevron,
          title: l10n.adultContentTitle,
          subtitle: unlocked ? null : l10n.adultContentHint,
          trailing: unlocked
              ? Switch(
                  value: enabled,
                  onChanged: (bool value) => _toggleAdult(context, ref, value),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                )
              : Icon(
                  AppIcons.lockSimple,
                  size: 16,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
          onTap: unlocked
              ? () => _toggleAdult(context, ref, !enabled)
              : () => AppToast.info(context, l10n.adultLockedToast),
        ),
      ],
    );
  }

  /// Turning it on asks once; turning it off is immediate.
  Future<void> _toggleAdult(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    if (!value) {
      await ref.read(adultContentPreferenceProvider.notifier).setEnabled(false);
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await AppSheets.dialog<bool>(
      context,
      title: l10n.adultConfirmTitle,
      message: l10n.adultConfirmBody,
      primaryLabel: l10n.confirmAction,
      primaryValue: true,
      secondaryLabel: l10n.cancel,
      secondaryValue: false,
    );
    if (confirmed != true) return;
    await ref.read(adultContentPreferenceProvider.notifier).setEnabled(true);
  }
}
