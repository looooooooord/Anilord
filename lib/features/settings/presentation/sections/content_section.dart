import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

String _kindLabel(AppLocalizations l10n, ContentKind kind) => switch (kind) {
  ContentKind.anime => l10n.contentAnime,
  ContentKind.dubbed => l10n.contentDubbed,
  ContentKind.cartoons => l10n.contentCartoons,
};

IconData _kindIcon(ContentKind kind) => switch (kind) {
  ContentKind.anime => PhosphorIconsRegular.playCircle,
  ContentKind.dubbed => PhosphorIconsRegular.translate,
  ContentKind.cartoons => PhosphorIconsRegular.paintBrush,
};

/// The chosen kinds as the row value: «الكل» or the names, joined.
String _contentLabel(AppLocalizations l10n, ContentPreferences content) {
  if (content.kinds.length == ContentKind.values.length) return l10n.contentAll;
  return <ContentKind>[
    for (final ContentKind kind in ContentKind.values)
      if (content.kinds.contains(kind)) kind,
  ].map((ContentKind kind) => _kindLabel(l10n, kind)).join(' · ');
}

/// The content sheet: one card per kind, all of them at once through «الكل».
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
    footer: null,
    body: StatefulBuilder(
      builder: (BuildContext context, StateSetter setSheet) {
        final bool all = draft.length == ContentKind.values.length;

        void toggle(ContentKind kind) {
          setSheet(() {
            if (all) {
              draft = <ContentKind>{kind};
            } else if (!draft.remove(kind)) {
              draft.add(kind);
            }
            // At least one catalogue is always on.
            if (draft.isEmpty) draft = <ContentKind>{kind};
          });
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _ContentCard(
              label: l10n.contentAll,
              icon: PhosphorIconsRegular.squaresFour,
              selected: all,
              onTap: () => setSheet(
                () => draft = all
                    ? <ContentKind>{ContentKind.anime}
                    : <ContentKind>{...ContentKind.values},
              ),
            ),
            for (final ContentKind kind in ContentKind.values) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              _ContentCard(
                label: _kindLabel(l10n, kind),
                icon: _kindIcon(kind),
                selected: draft.contains(kind),
                onTap: () => toggle(kind),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: () async {
                await ref
                    .read(contentPreferencesProvider.notifier)
                    .select(draft);
                if (context.mounted) Navigator.of(context).pop();
              },
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadii.pillShape,
                ),
                textStyle: theme.textTheme.labelLarge,
              ),
              child: Text(l10n.settingsApply),
            ),
            const SizedBox(height: AppSpacing.sm),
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

class _ContentCard extends StatelessWidget {
  const _ContentCard({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadii.largeShape,
      child: AnimatedContainer(
        duration: AppDurations.fast,
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.sm + AppSpacing.xxs,
          AppSpacing.md,
          AppSpacing.sm + AppSpacing.xxs,
        ),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary.withValues(alpha: 0.1)
              : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: AppRadii.largeShape,
          border: Border.all(
            color: selected
                ? scheme.primary.withValues(alpha: 0.55)
                : scheme.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              icon,
              size: 20,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            Icon(
              selected
                  ? PhosphorIconsFill.checkCircle
                  : PhosphorIconsRegular.circle,
              size: 18,
              color: selected
                  ? scheme.primary
                  : scheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
          ],
        ),
      ),
    );
  }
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
          icon: PhosphorIconsRegular.funnel,
          title: l10n.contentTitle,
          value: _contentLabel(l10n, content),
          onTap: () => _selectContent(context, ref),
        ),
        SettingsRow(
          icon: PhosphorIconsRegular.shieldChevron,
          title: l10n.adultContentTitle,
          subtitle: unlocked ? null : l10n.adultContentHint,
          trailing: unlocked
              ? Switch(
                  value: enabled,
                  onChanged: (bool value) => _toggleAdult(context, ref, value),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                )
              : Icon(
                  PhosphorIconsRegular.lockSimple,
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
