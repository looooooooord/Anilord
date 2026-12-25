import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/navigation/navigation_guard.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_text_styles.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/copy_title.dart';
import 'package:anilord/core/utils/relative_time.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_title_text.dart';
import 'package:anilord/core/widgets/episode_cover.dart';
import 'package:anilord/core/widgets/rating_star.dart';
import 'package:anilord/features/downloads/presentation/download_actions.dart';
import 'package:anilord/features/player/domain/player_launch.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The floating actions for a freshly released episode: play it here, or open
/// the title it belongs to.
Future<void> showEpisodeActionSheet(BuildContext context, LatestEpisode item) {
  return AppSheets.centered<void>(
    context,
    builder: (BuildContext sheetContext) => _EpisodeActions(item: item),
  );
}

class _EpisodeActions extends ConsumerWidget {
  const _EpisodeActions({required this.item});

  final LatestEpisode item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppNumbers numbers = ref.watch(appNumbersProvider);
    final double ratio = MediaQuery.devicePixelRatioOf(context);
    final TextStyle muted = theme.textTheme.bodySmall!.copyWith(
      color: scheme.onSurfaceVariant,
    );

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Hero(
                tag: 'anime-cover:${item.episodeRef.opaque}',
                child: EpisodeCover(
                  episodeUrl: item.coverUrl,
                  sourceId: item.animeRef.sourceId,
                  animeKey: item.animeRef.key,
                  width: 84,
                  height: 126,
                  radius: AppRadii.large,
                  cacheWidth: (84 * ratio).round(),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    GestureDetector(
                      onLongPress: () =>
                          copyAnimeTitle(context, item.animeTitle),
                      child: AppTitleText(
                        item.animeTitle,
                        maxLines: 2,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      numbers.text(l10n.episodeBadge(item.episodeNumber)),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (item.genres.isNotEmpty) ...<Widget>[
                      const SizedBox(height: AppSpacing.xxs + 2),
                      Text(
                        item.genres.take(3).join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: muted,
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        if (item.rating != null)
                          RatingStar(
                            rating: item.rating,
                            size: 13,
                            valueStyle: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        if (item.releasedAt != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                AppIcons.clock,
                                size: 13,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: AppSpacing.xxs),
                              Text(
                                relativeReleaseTime(
                                  context,
                                  l10n,
                                  item.releasedAt!,
                                  DateTime.now(),
                                  numbers,
                                ),
                                style: AppTextStyles.numeric(
                                  theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: <Widget>[
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.of(context, rootNavigator: true).pop();
                    AppNavigation.pushOnce(
                      context,
                      '/watch/${item.episodeRef.opaque}',
                      extra: PlayerLaunch(
                        anime: item.anime,
                        episodeRef: item.episodeRef,
                        episodeNumber: item.episodeNumber,
                      ),
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    minimumSize: const Size.fromHeight(52),
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(AppIcons.playFill, size: 18),
                  label: Text(
                    l10n.watchNow,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                flex: 2,
                child: FilledButton.tonalIcon(
                  onPressed: () {
                    Navigator.of(context, rootNavigator: true).pop();
                    AppNavigation.pushOnce(
                      context,
                      '/anime/${item.animeRef.opaque}',
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.surfaceContainerHighest,
                    foregroundColor: scheme.onSurface,
                    minimumSize: const Size.fromHeight(52),
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(AppIcons.info, size: 18),
                  label: Text(
                    l10n.detailsAction,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Tooltip(
                message: l10n.downloadAction,
                child: GestureDetector(
                  onLongPress: () {
                    final DownloadEpisodeActions actions =
                        buildEpisodeActions(
                          context: context,
                          ref: ref,
                          anime: item.anime,
                          episodeRef: item.episodeRef,
                          episodeNumber: item.episodeNumber,
                        );
                    Navigator.of(context, rootNavigator: true).pop();
                    actions.longPress();
                  },
                  child: FilledButton.tonal(
                    onPressed: () {
                      final DownloadEpisodeActions actions =
                          buildEpisodeActions(
                            context: context,
                            ref: ref,
                            anime: item.anime,
                            episodeRef: item.episodeRef,
                            episodeNumber: item.episodeNumber,
                          );
                      Navigator.of(context, rootNavigator: true).pop();
                      actions.tap();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.surfaceContainerHighest,
                      foregroundColor: scheme.onSurface,
                      minimumSize: const Size(52, 52),
                      padding: EdgeInsets.zero,
                      shape: const StadiumBorder(),
                    ),
                    child: const Icon(AppIcons.downloadSimple, size: 20),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
