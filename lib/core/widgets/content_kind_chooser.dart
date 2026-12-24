import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// The one content-type chooser used by the first-run setup and by Settings:
/// three clean rows («الكل»، «أنمي»، «أنمي مدبلج»), one line each, with the
/// accent colour only on the selection mark.
class ContentKindChooser extends StatelessWidget {
  const ContentKindChooser({
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final Set<ContentKind> selected;
  final ValueChanged<Set<ContentKind>> onChanged;

  bool get _all => selected.length == ContentKind.values.length;

  void _tapAll() {
    onChanged(
      _all
          ? const <ContentKind>{ContentKind.anime}
          : const <ContentKind>{...ContentKind.values},
    );
  }

  void _tapKind(ContentKind kind) {
    if (_all) {
      onChanged(<ContentKind>{kind});
      return;
    }
    final Set<ContentKind> next = <ContentKind>{...selected};
    if (!next.remove(kind)) next.add(kind);
    // At least one catalogue is always on.
    if (next.isEmpty) next.add(kind);
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _ContentChoiceRow(
          key: const ValueKey<String>('content-kind-all'),
          label: l10n.contentAll,
          icon: AppIcons.squaresFour,
          selected: _all,
          onTap: _tapAll,
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final ContentKind kind in ContentKind.values) ...<Widget>[
          if (kind != ContentKind.values.first)
            const SizedBox(height: AppSpacing.xs),
          _ContentChoiceRow(
            key: ValueKey<String>('content-kind-${kind.name}'),
            label: switch (kind) {
              ContentKind.anime => l10n.contentAnime,
              ContentKind.dubbed => l10n.contentDubbed,
            },
            icon: switch (kind) {
              ContentKind.anime => AppIcons.television,
              ContentKind.dubbed => AppIcons.translate,
            },
            selected: !_all && selected.contains(kind),
            onTap: () => _tapKind(kind),
          ),
        ],
      ],
    );
  }
}

class _ContentChoiceRow extends StatelessWidget {
  const _ContentChoiceRow({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.largeShape,
          side: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSizes.listItemHeight,
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    icon,
                    size: AppSizes.iconMedium,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Icon(
                    selected ? AppIcons.checkCircleFill : AppIcons.circle,
                    size: AppSizes.iconMedium,
                    color: selected
                        ? scheme.primary
                        : scheme.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
