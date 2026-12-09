import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_network_image.dart';

/// One numbered cover of «الأكثر رواجاً».
class PopularSeriesCard extends StatelessWidget {
  const PopularSeriesCard({
    required this.anime,
    required this.rank,
    required this.onTap,
    super.key,
  });

  final AnimeSummary anime;
  final int rank;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return SizedBox(
      width: 122,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: GestureDetector(
              onTap: onTap,
              child: Stack(
                children: <Widget>[
                  Positioned.fill(
                    child: AppNetworkImage(
                      url: anime.coverUrl,
                      radius: AppRadii.medium,
                      cacheWidth: 366,
                      cacheHeight: 540,
                    ),
                  ),
                  PositionedDirectional(
                    top: AppSpacing.xxs,
                    start: AppSpacing.xxs,
                    child: Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: scheme.surface.withValues(alpha: 0.82),
                        borderRadius: AppRadii.smallShape,
                      ),
                      child: Text(
                        '$rank',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            anime.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium,
          ),
        ],
      ),
    );
  }
}

/// A pinned title above one group of a franchise, with its count.
class ResultsGroupHeader extends StatelessWidget {
  const ResultsGroupHeader({
    required this.label,
    required this.count,
    super.key,
  });

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(color: scheme.surface),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        child: Row(
          children: <Widget>[
            Text(
              label,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              '$count',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The best match of a search, large and ready to play.
class TopResultCard extends StatelessWidget {
  const TopResultCard({
    required this.anime,
    required this.l10n,
    required this.onTap,
    super.key,
  });

  final AnimeSummary anime;
  final AppLocalizations l10n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String meta = <String>[
      if (anime.year != null) '${anime.year}',
      if (anime.type != AnimeType.unknown)
        switch (anime.type) {
          AnimeType.tv => l10n.typeTv,
          AnimeType.movie => l10n.typeMovie,
          AnimeType.ova => l10n.typeOva,
          AnimeType.ona => l10n.typeOna,
          AnimeType.special => l10n.typeSpecial,
          AnimeType.unknown => l10n.typeTv,
        },
    ].join(' • ');
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: AppRadii.largeShape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 84,
                  height: 118,
                  child: AppNetworkImage(
                    url: anime.coverUrl,
                    radius: AppRadii.medium,
                    cacheWidth: 252,
                    cacheHeight: 354,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        l10n.topResultLabel,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        anime.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (meta.isNotEmpty) ...<Widget>[
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          meta,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.sm),
                      FilledButton.tonal(
                        onPressed: onTap,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          shape: const RoundedRectangleBorder(
                            borderRadius: AppRadii.pillShape,
                          ),
                          textStyle: theme.textTheme.labelLarge,
                        ),
                        child: Text(l10n.watchNow),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A slim strip above saved results while the device has no internet.
class OfflineStrip extends StatelessWidget {
  const OfflineStrip({
    required this.message,
    required this.onRetry,
    super.key,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        0,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
          borderRadius: AppRadii.mediumShape,
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.sm,
            AppSpacing.xs,
            AppSpacing.xxs,
            AppSpacing.xs,
          ),
          child: Row(
            children: <Widget>[
              Icon(
                PhosphorIconsRegular.wifiSlash,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  message,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton(
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  textStyle: theme.textTheme.labelMedium,
                ),
                child: Text(AppLocalizations.of(context).retry),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The quiet offline state, shown only when nothing is saved for the query.
class OfflineState extends StatelessWidget {
  const OfflineState({
    required this.l10n,
    required this.onRetry,
    super.key,
  });

  final AppLocalizations l10n;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.xxl,
        AppSpacing.md,
        AppSpacing.xl,
      ),
      children: <Widget>[
        Icon(
          PhosphorIconsRegular.wifiSlash,
          size: 34,
          color: scheme.onSurfaceVariant,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          l10n.offlineTitle,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton(
            onPressed: onRetry,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 40),
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadii.pillShape,
              ),
              textStyle: theme.textTheme.labelLarge,
            ),
            child: Text(l10n.retry),
          ),
        ),
      ],
    );
  }
}
