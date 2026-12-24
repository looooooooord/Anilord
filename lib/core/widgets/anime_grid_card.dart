import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/anime_list_card.dart';
import 'package:anilord/core/widgets/anime_type_badge.dart';
import 'package:anilord/core/widgets/app_title_text.dart';
import 'package:anilord/core/widgets/balanced_text.dart';
import 'package:anilord/core/widgets/episode_cover.dart';
import 'package:anilord/core/widgets/library_badge.dart';
import 'package:anilord/core/widgets/pressable_scale.dart';
import 'package:anilord/core/widgets/rating_star.dart';
import 'package:anilord/core/widgets/unavailable_badge.dart';
import 'package:material_ui/material_ui.dart';

/// Three posters per row, each a 2:3 cover with its status and rating over it
/// and a two-line title below.
const SliverGridDelegateWithFixedCrossAxisCount animeGridDelegate =
    SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 3,
      crossAxisSpacing: AppSpacing.sm,
      mainAxisSpacing: AppSpacing.md,
      childAspectRatio: 0.5,
    );

class AnimeGridCard extends StatefulWidget {
  const AnimeGridCard({
    required this.anime,
    this.onTap,
    this.onLongPress,
    super.key,
  });

  final AnimeSummary anime;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<AnimeGridCard> createState() => _AnimeGridCardState();
}

class _AnimeGridCardState extends State<AnimeGridCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AnimeSummary anime = widget.anime;
    final double ratio = MediaQuery.devicePixelRatioOf(context);
    return PressableScale(
      pressed: _pressed,
      borderRadius: BorderRadius.circular(AppRadii.medium),
      child: GestureDetector(
        onLongPress: widget.onLongPress,
        child: InkWell(
          onTap: widget.onTap,
          onHighlightChanged: (bool highlighted) =>
              setState(() => _pressed = highlighted),
          borderRadius: BorderRadius.circular(AppRadii.medium),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AspectRatio(
                aspectRatio: 2 / 3,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Hero(
                      tag: 'anime-cover:${anime.ref.opaque}',
                      child: EpisodeCover(
                        wideUrl: anime.bannerUrl,
                        posterUrl: anime.coverUrl,
                        sourceId: anime.ref.sourceId,
                        animeKey: anime.ref.key,
                        radius: AppRadii.medium,
                        cacheWidth: (160 * ratio).round(),
                        cacheHeight: (240 * ratio).round(),
                      ),
                    ),
                    PositionedDirectional(
                      top: AppSpacing.xs,
                      start: AppSpacing.xs,
                      child: AnimeStatusPill(
                        status: anime.status,
                        compact: true,
                      ),
                    ),
                    PositionedDirectional(
                      top: AppSpacing.xs,
                      end: AppSpacing.xs,
                      child: AnimeTypeBadge.forAnime(anime, compact: true),
                    ),
                    if (anime.rating != null)
                      PositionedDirectional(
                        start: 0,
                        end: 0,
                        bottom: 0,
                        child: _RatingScrim(rating: anime.rating!),
                      ),
                    if (!isAvailableSourceId(anime.ref.sourceId))
                      PositionedDirectional(
                        start: AppSpacing.xs,
                        bottom: anime.rating != null ? 24 : AppSpacing.xs,
                        child: const UnavailableBadge(compact: true),
                      ),
                    PositionedDirectional(
                      end: AppSpacing.xs,
                      bottom: AppSpacing.xs,
                      child: LibraryBadge(animeRef: anime.ref, size: 19),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xxs + 2),
              Expanded(
                child: BalancedText(
                  AppTitleText.isolate(anime.title),
                  maxLines: 2,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                  textDirection: AppTitleText.directionOf(anime.title),
                  semanticsLabel: anime.title,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RatingScrim extends StatelessWidget {
  const _RatingScrim({required this.rating});

  final double rating;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(6, 18, 6, AppSpacing.xs),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(AppRadii.medium),
        ),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            AppColors.transparent,
            AppColors.mediaScrim.withValues(alpha: 0.74),
          ],
        ),
      ),
      child: RatingStar(
        rating: rating,
        size: 11,
        color: AppColors.rating,
        valueStyle: theme.textTheme.labelSmall?.copyWith(
          color: AppColors.mediaWhite,
          fontWeight: FontWeight.w600,
          fontSize: 10,
          height: 1.1,
        ),
      ),
    );
  }
}
