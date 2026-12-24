import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/support/title_normalization.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_density.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_text_styles.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/relative_time.dart';
import 'package:anilord/core/widgets/anime_type_badge.dart';
import 'package:anilord/core/widgets/app_title_text.dart';
import 'package:anilord/core/widgets/balanced_text.dart';
import 'package:anilord/core/widgets/episode_cover.dart';
import 'package:anilord/core/widgets/library_badge.dart';
import 'package:anilord/core/widgets/pressable_scale.dart';
import 'package:anilord/core/widgets/rating_star.dart';
import 'package:anilord/core/widgets/unavailable_badge.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

enum AnimeCardVariant { episode, anime }

/// One title in every list: an identical cover frame, the title, its genres, a
/// rating and either the episode badge or the status pill.
class AnimeListCard extends ConsumerStatefulWidget {
  const AnimeListCard._({
    required this.variant,
    required this.title,
    required this.genres,
    required this.rating,
    required this.coverUrl,
    required this.badge,
    this.anime,
    this.animeRef,
    this.heroTag,
    this.releasedAt,
    this.pending = false,
    this.onTap,
    this.onLongPress,
    super.key,
  });

  AnimeListCard.episode({
    required LatestEpisode episode,
    bool pending = false,
    String? heroTag,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
    Key? key,
  }) : this._(
         onLongPress: onLongPress,
         key: key,
         pending: pending,
         variant: AnimeCardVariant.episode,
         title: episode.animeTitle,
         genres: episode.genres,
         rating: episode.rating,
         coverUrl: episode.coverUrl,
         badge: _episodeBadge(episode),
         animeRef: episode.animeRef,
         heroTag: heroTag,
         releasedAt: episode.releasedAt,
         onTap: onTap,
       );

  AnimeListCard.anime({
    required AnimeSummary anime,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
    Key? key,
  }) : this._(
         onLongPress: onLongPress,
         key: key,
         variant: AnimeCardVariant.anime,
         title: anime.title,
         genres: anime.genres,
         rating: anime.rating,
         coverUrl: anime.coverUrl,
         badge: AnimeCardBadge.status(anime.status),
         anime: anime,
         animeRef: anime.ref,
         heroTag: anime.ref.opaque,
         onTap: onTap,
       );

  final AnimeCardVariant variant;
  final String title;
  final List<String> genres;
  final double? rating;
  final String coverUrl;
  final AnimeCardBadge badge;
  final AnimeSummary? anime;

  /// The title this row belongs to, for the library mark on its cover.
  final AnimeRef? animeRef;
  final String? heroTag;

  /// The episode's release moment, shown as a relative label under its row.
  final DateTime? releasedAt;

  /// True while the extra fields are still being read: the rows they will
  /// occupy keep their height with a small placeholder instead of collapsing.
  final bool pending;
  final VoidCallback? onTap;

  /// The context actions of this card; the shared sheet, wired by the page.
  final VoidCallback? onLongPress;

  @override
  ConsumerState<AnimeListCard> createState() => _AnimeListCardState();
}

class _AnimeListCardState extends ConsumerState<AnimeListCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double ratio = MediaQuery.devicePixelRatioOf(context);
    final DensityTokens density = DensityTokens.of(
      ref.watch(appSettingsProvider).density,
    );
    final AppNumbers numbers = ref.watch(appNumbersProvider);

    return PressableScale(
      pressed: _pressed,
      child: InkWell(
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onHighlightChanged: (bool highlighted) =>
            setState(() => _pressed = highlighted),
        borderRadius: AppRadii.largeShape,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: density.rowVerticalPadding,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _cover(context, ratio, density),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    BalancedText(
                      AppTitleText.isolate(widget.title),
                      maxLines: 2,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      textDirection: AppTitleText.directionOf(widget.title),
                      semanticsLabel: widget.title,
                    ),
                    if (widget.genres.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        widget.genres.join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ] else if (widget.pending) ...[
                      const SizedBox(height: 6),
                      _placeholder(
                        scheme,
                        width: 118,
                        height: theme.textTheme.bodySmall?.fontSize ?? 12,
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        if (widget.rating != null) ...[
                          RatingStar(rating: widget.rating),
                          const SizedBox(width: AppSpacing.xs),
                        ] else if (widget.pending) ...[
                          _placeholder(
                            scheme,
                            width: 30,
                            height: 12,
                            radius: 3,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                        ],
                        if (widget.anime != null) ...[
                          AnimeTypeBadge.forAnime(widget.anime!, compact: true),
                          const SizedBox(width: AppSpacing.xs),
                        ],
                        Flexible(child: _badge(context, numbers)),
                        if (widget.releasedAt != null &&
                            DateTime.now().difference(widget.releasedAt!) <
                                const Duration(hours: 24)) ...<Widget>[
                          const SizedBox(width: AppSpacing.xxs + 2),
                          const _NewBadge(key: ValueKey<String>('new-badge')),
                        ],
                      ],
                    ),
                    if (widget.releasedAt != null) ...[
                      const SizedBox(height: AppSpacing.xxs),
                      _ReleaseTime(releasedAt: widget.releasedAt!),
                    ] else if (widget.pending) ...[
                      const SizedBox(height: AppSpacing.xxs),
                      _placeholder(scheme, width: 64, height: 10, radius: 3),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A quiet block the size of the value it stands in for.
  Widget _placeholder(
    ColorScheme scheme, {
    required double width,
    required double height,
    double radius = 4,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }

  Widget _cover(BuildContext context, double ratio, DensityTokens density) {
    final AnimeSummary? anime = widget.anime;
    final bool isEpisode = widget.variant == AnimeCardVariant.episode;
    final Widget image = EpisodeCover(
      episodeUrl: isEpisode ? widget.coverUrl : null,
      wideUrl: anime?.bannerUrl,
      posterUrl: anime?.coverUrl ?? widget.coverUrl,
      sourceId: anime?.ref.sourceId,
      animeKey: anime?.ref.key,
      width: density.coverWidth,
      height: density.coverHeight,
      radius: AppRadii.medium,
      cacheWidth: (density.coverWidth * ratio).round(),
      cacheHeight: (density.coverHeight * ratio).round(),
    );
    final String? tag = widget.heroTag;
    final Widget cover = Stack(
      children: <Widget>[
        image,
        PositionedDirectional(
          end: AppSpacing.xxs + 2,
          bottom: AppSpacing.xxs + 2,
          child: LibraryBadge(animeRef: widget.animeRef, size: 17),
        ),
      ],
    );
    if (tag == null) return cover;
    return Hero(tag: 'anime-cover:$tag', child: cover);
  }

  Widget _badge(BuildContext context, AppNumbers numbers) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isDark = theme.brightness == Brightness.dark;
    final AppLocalizations l10n = AppLocalizations.of(context);

    switch (widget.variant) {
      case AnimeCardVariant.episode:
        if (widget.badge.type != null && widget.badge.episode == null) {
          return _Pill(
            label: switch (widget.badge.type!) {
              AnimeType.movie => l10n.typeMovie,
              AnimeType.ova => l10n.typeOva,
              AnimeType.ona => l10n.typeOna,
              AnimeType.special => l10n.typeSpecial,
              AnimeType.tv || AnimeType.unknown => l10n.typeTv,
            },
            foreground: scheme.onSurfaceVariant,
            background: scheme.surfaceContainerHighest,
            textStyle: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          );
        }
        return _Pill(
          label: numbers.text(l10n.episodeBadge(widget.badge.episode ?? 0)),
          foreground: scheme.primary,
          background: scheme.primary.withValues(alpha: isDark ? 0.16 : 0.1),
          textStyle: theme.textTheme.labelSmall?.copyWith(
            color: scheme.primary,
            fontWeight: FontWeight.w600,
          ),
        );
      case AnimeCardVariant.anime:
        final AnimeSummary? anime = widget.anime;
        if (anime != null && !isAvailableSourceId(anime.ref.sourceId)) {
          return const UnavailableBadge();
        }
        return AnimeStatusPill(
          status: widget.badge.status ?? AnimeStatus.unknown,
        );
    }
  }
}

AnimeCardBadge _episodeBadge(LatestEpisode episode) {
  final AnimeType type = episode.isMovie
      ? AnimeType.movie
      : detectAnimeType(title: episode.animeTitle);
  return type == AnimeType.movie
      ? AnimeCardBadge.type(type)
      : AnimeCardBadge.episode(episode.episodeNumber);
}

/// Status label colours shared by the list card, grid card and details page.
/// Each role has its own light/dark tone so the small pill text keeps AA
/// contrast on every surface.
Color animeStatusColor(AnimeStatus status, ColorScheme scheme) {
  final bool dark = scheme.brightness == Brightness.dark;
  return switch (status) {
    AnimeStatus.ongoing =>
      dark ? AppColors.statusOngoingOnDark : AppColors.statusOngoingOnLight,
    AnimeStatus.completed => scheme.onSurfaceVariant,
    AnimeStatus.upcoming =>
      dark ? AppColors.statusUpcomingOnDark : AppColors.statusUpcomingOnLight,
    AnimeStatus.paused =>
      dark ? AppColors.statusPausedOnDark : AppColors.statusPausedOnLight,
    AnimeStatus.unknown => scheme.onSurfaceVariant,
  };
}

String animeStatusLabel(AppLocalizations l10n, AnimeStatus status) =>
    switch (status) {
      AnimeStatus.ongoing => l10n.statusOngoing,
      AnimeStatus.completed => l10n.statusCompleted,
      AnimeStatus.upcoming => l10n.statusUpcoming,
      AnimeStatus.paused => l10n.statusPaused,
      AnimeStatus.unknown => l10n.statusUpcoming,
    };

/// The status mark shared by the list card and the grid card.
class AnimeStatusPill extends StatelessWidget {
  const AnimeStatusPill({
    required this.status,
    this.compact = false,
    super.key,
  });

  final AnimeStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isDark = theme.brightness == Brightness.dark;
    final Color color = animeStatusColor(status, scheme);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : AppSpacing.sm,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.2 : 0.14),
        borderRadius: AppRadii.pillShape,
      ),
      child: Text(
        animeStatusLabel(AppLocalizations.of(context), status),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: compact ? 9 : null,
        ),
      ),
    );
  }
}

class AnimeCardBadge {
  const AnimeCardBadge._(this.episode, this.status, this.type);

  const AnimeCardBadge.episode(int number) : this._(number, null, null);

  const AnimeCardBadge.status(AnimeStatus status) : this._(null, status, null);

  const AnimeCardBadge.type(AnimeType animeType)
    : this._(null, null, animeType);

  final int? episode;
  final AnimeStatus? status;
  final AnimeType? type;
}

/// The muted clock row under an episode card, refreshed every minute.
class _ReleaseTime extends ConsumerWidget {
  const _ReleaseTime({required this.releasedAt});

  final DateTime releasedAt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DateTime now =
        ref.watch(minuteTickProvider).asData?.value ?? DateTime.now();

    final AppNumbers numbers = ref.watch(appNumbersProvider);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(
          AppIcons.clock,
          size: 13,
          color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
        ),
        const SizedBox(width: AppSpacing.xxs),
        Flexible(
          child: Text(
            relativeReleaseTime(context, l10n, releasedAt, now, numbers),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.numeric(
              Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ),
      ],
    );
  }
}

/// «جديد»: shown on episodes released in the last 24 hours.
class _NewBadge extends StatelessWidget {
  const _NewBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isDark = theme.brightness == Brightness.dark;
    return _Pill(
      label: AppLocalizations.of(context).newBadge,
      foreground: scheme.primary,
      background: scheme.primary.withValues(alpha: isDark ? 0.2 : 0.12),
      textStyle: theme.textTheme.labelSmall?.copyWith(
        color: scheme.primary,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.foreground,
    required this.background,
    required this.textStyle,
  });

  final String label;
  final Color foreground;
  final Color background;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadii.pillShape,
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: textStyle,
      ),
    );
  }
}

/// The hairline between two cards, indented to start after the cover.
class AppCardDivider extends ConsumerWidget {
  const AppCardDivider({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DensityTokens density = DensityTokens.of(
      ref.watch(appSettingsProvider).density,
    );
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: AppSpacing.md + density.coverWidth + 14,
      ),
      child: Divider(
        height: 0.5,
        thickness: 0.5,
        color: scheme.onSurface.withValues(alpha: 0.08),
      ),
    );
  }
}
