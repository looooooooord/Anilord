import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/layout/adaptive.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/movie_work.dart';
import 'package:anilord/core/theme/app_palette.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/anime_list_card.dart';
import 'package:anilord/core/widgets/app_network_image.dart';
import 'package:anilord/core/widgets/app_title_text.dart';
import 'package:anilord/core/search/highlight.dart';
import 'package:anilord/core/widgets/balanced_text.dart';
import 'package:anilord/core/widgets/pressable_scale.dart';
import 'package:anilord/core/widgets/rating_star.dart';

/// Three posters per row on a phone, each a 2:3 cover with its status and
/// rating over it and a two-line title below.
const SliverGridDelegateWithFixedCrossAxisCount animeGridDelegate =
    SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 3,
      crossAxisSpacing: AppSpacing.sm,
      mainAxisSpacing: AppSpacing.md,
      childAspectRatio: 0.5,
    );

/// The same poster grid, with as many columns as the window can hold. A phone
/// gets the three it always had.
SliverGridDelegate animeGridDelegateFor(BuildContext context) {
  final double width = MediaQuery.sizeOf(context).width;
  final int columns = AppBreakpoints.posterColumns(width);
  if (columns == animeGridDelegate.crossAxisCount) return animeGridDelegate;
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    crossAxisSpacing: AppSpacing.sm,
    mainAxisSpacing: AppSpacing.md,
    childAspectRatio: 0.5,
  );
}



class AnimeGridCard extends StatefulWidget {
  const AnimeGridCard({
    required this.anime,
    this.onTap,
    this.onLongPress,
    this.highlightQuery,
    super.key,
  });

  final AnimeSummary anime;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? highlightQuery;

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
    final String cover = anime.coverUrl.isEmpty
        ? (anime.bannerUrl ?? '')
        : anime.coverUrl;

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
                    // The cover fades in and out on its own layer, so the
                    // title and the badges never repaint with it.
                    RepaintBoundary(
                      child: Hero(
                        tag: 'anime-cover:${anime.ref.opaque}',
                        child: AppNetworkImage(
                          url: cover,
                          radius: AppRadii.medium,
                          cacheWidth: (160 * ratio).round(),
                          cacheHeight: (240 * ratio).round(),
                        ),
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
                    if (isMovieWork(anime))
                      PositionedDirectional(
                        top: AppSpacing.xs,
                        end: AppSpacing.xs,
                        child: _MoviePill(label: AppLocalizations.of(context).movieBadge),
                      ),
                    if (anime.rating != null)
                      PositionedDirectional(
                        start: 0,
                        end: 0,
                        bottom: 0,
                        child: _RatingScrim(rating: anime.rating!),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xxs + 2),
              Expanded(
                child: widget.highlightQuery == null ||
                        widget.highlightQuery!.trim().isEmpty
                    ? BalancedText(
                        AppTitleText.isolate(anime.title),
                        maxLines: 2,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                        textDirection: AppTitleText.directionOf(anime.title),
                        semanticsLabel: anime.title,
                      )
                    : SearchHighlightText(
                        text: anime.title,
                        query: widget.highlightQuery!,
                        maxLines: 2,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                        highlightStyle: TextStyle(
                          fontWeight: FontWeight.w800,
                          backgroundColor: scheme.onSurface.withValues(
                            alpha: 0.1,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The small «فيلم» mark that tells a poster apart from a series.
class _MoviePill extends StatelessWidget {
  const _MoviePill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.86),
        borderRadius: AppRadii.pillShape,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            PhosphorIconsRegular.filmSlate,
            size: 9,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 3),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
              height: 1.2,
            ),
          ),
        ],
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
      padding: const EdgeInsetsDirectional.fromSTEB(
        6,
        18,
        6,
        AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(AppRadii.medium),
        ),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Colors.transparent,
            Colors.black.withValues(alpha: 0.74),
          ],
        ),
      ),
      child: RatingStar(
        rating: rating,
        size: 11,
        color: context.palette.ratingGold,
        valueStyle: theme.textTheme.labelSmall?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: 10,
          height: 1.1,
        ),
      ),
    );
  }
}
