import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/theme/app_tokens.dart';

/// Shown once every effective source answered and nothing matched: one short
/// line and a row of titles to try instead. Never shown while a source is
/// still loading.
class EmptySearchResult extends ConsumerWidget {
  const EmptySearchResult({
    required this.onQuery,
    this.onClearFilters,
    super.key,
  });

  final ValueChanged<String> onQuery;

  /// Set while filters are narrowing the search: a word to remove them.
  final VoidCallback? onClearFilters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final ContentGate gate = ref.watch(contentGateProvider);
    final List<AnimeSummary> pool =
        ref.watch(featuredBatchesProvider).asData?.value.items ??
        const <AnimeSummary>[];
    final List<String> titles = <String>[
      for (final AnimeSummary item in pool)
        if (!gate.hidesSummary(item) && item.title.trim().isNotEmpty)
          item.title,
    ].take(5).toList(growable: false);

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.xxl,
        AppSpacing.md,
        AppSpacing.xl,
      ),
      children: <Widget>[
        Icon(
          PhosphorIconsRegular.magnifyingGlass,
          size: 34,
          color: scheme.onSurfaceVariant,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          l10n.emptySearch,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (onClearFilters != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ActionChip(
              label: Text(l10n.clearFilters),
              labelStyle: theme.textTheme.labelMedium,
              backgroundColor: scheme.surfaceContainerHighest,
              side: BorderSide(
                color: scheme.onSurface.withValues(alpha: 0.06),
              ),
              onPressed: onClearFilters,
            ),
          ),
        ],
        if (titles.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Text(
            l10n.trySearch,
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              for (final String title in titles)
                ActionChip(
                  label: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  labelStyle: theme.textTheme.labelMedium,
                  backgroundColor: scheme.surfaceContainerHighest,
                  side: BorderSide(
                    color: scheme.onSurface.withValues(alpha: 0.06),
                  ),
                  onPressed: () => onQuery(title),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
