import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/theme/app_density.dart';
import 'package:anilord/core/theme/app_palette.dart';
import 'package:anilord/core/theme/app_text_styles.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/relative_time.dart';
import 'package:anilord/core/widgets/app_network_image.dart';
import 'package:anilord/core/widgets/app_title_text.dart';
import 'package:anilord/core/widgets/balanced_text.dart';
import 'package:anilord/core/search/highlight.dart';
import 'package:anilord/core/widgets/new_badge.dart';
import 'package:anilord/core/widgets/pressable_scale.dart';
import 'package:anilord/core/widgets/pulse_dot.dart';
import 'package:anilord/core/widgets/rating_star.dart';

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
    this.movie = false,
    this.heroTag,
    this.type,
    this.year,
    this.releasedAt,
    this.highlightQuery,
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
         badge: AnimeCardBadge.episode(episode.episodeNumber),
         movie: episode.isMovie,
         heroTag: heroTag,
         releasedAt: episode.releasedAt,
         onTap: onTap,
       );

  AnimeListCard.anime({
    required AnimeSummary anime,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
    String? highlightQuery,
    Key? key,
  }) : this._(
         onLongPress: onLongPress,
         key: key,
         variant: AnimeCardVariant.anime,
         title: anime.title,
         genres: anime.genres,
         rating: anime.rating,
         coverUrl: anime.coverUrl.isEmpty
             ? (anime.bannerUrl ?? '')
             : anime.coverUrl,
         badge: AnimeCardBadge.status(anime.status),
         heroTag: anime.ref.opaque,
         type: anime.type == AnimeType.unknown ? null : anime.type,
         year: anime.year,
         highlightQuery: highlightQuery,
         onTap: onTap,
       );

  final AnimeCardVariant variant;
  final String title;
  final List<String> genres;
  final double? rating;
  final String coverUrl;
  final AnimeCardBadge badge;
  final String? heroTag;

  /// A film carries «فيلم» instead of an episode number.
  final bool movie;

  /// The work's own type and year, shown as the card's only meta line.
  final AnimeType? type;
  final int? year;

  /// The episode's release moment, shown as a relative label under its row.
  final DateTime? releasedAt;

  /// When set, the matching part of a search-result title is emphasized.
  final String? highlightQuery;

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
    final AppLocalizations l10n = AppLocalizations.of(context);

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
                    if (widget.highlightQuery == null ||
                        widget.highlightQuery!.trim().isEmpty)
                      BalancedText(
                        AppTitleText.isolate(widget.title),
                        maxLines: 2,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        textDirection: AppTitleText.directionOf(widget.title),
                        semanticsLabel: widget.title,
                      )
                    else
                      SearchHighlightText(
                        text: widget.title,
                        query: widget.highlightQuery!,
                        maxLines: 2,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        highlightStyle: TextStyle(
                          fontWeight: FontWeight.w800,
                          backgroundColor: scheme.onSurface.withValues(
                            alpha: 0.1,
                          ),
                        ),
                      ),
                    if (_meta(l10n, numbers).isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        _meta(l10n, numbers),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ] else if (widget.genres.isNotEmpty) ...[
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
                        Flexible(child: _badge(context, numbers)),
                        if (widget.variant == AnimeCardVariant.episode &&
                            widget.releasedAt != null) ...<Widget>[
                          const SizedBox(width: 6),
                          NewBadge(
                            releasedAt: widget.releasedAt!,
                            episodeKey: widget.heroTag,
                          ),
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

  /// Type and year, with a separator only between two real values.
  String _meta(AppLocalizations l10n, AppNumbers numbers) {
    final String? type = switch (widget.type) {
      AnimeType.tv || AnimeType.ona => l10n.typeTv,
      AnimeType.movie => l10n.typeMovie,
      AnimeType.ova => l10n.typeOva,
      AnimeType.special => l10n.typeSpecial,
      AnimeType.unknown || null => null,
    };
    final List<String> parts = <String>[
      if (widget.year != null) numbers.integer(widget.year!),
    ];
    if (type != null) parts.insert(0, type);
    return parts.join(' • ');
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
    final Widget image = AppNetworkImage(
      url: widget.coverUrl,
      width: density.coverWidth,
      height: density.coverHeight,
      radius: AppRadii.medium,
      cacheWidth: (density.coverWidth * ratio).round(),
      cacheHeight: (density.coverHeight * ratio).round(),
    );
    final String? tag = widget.heroTag;
    if (tag == null) return image;
    return Hero(tag: 'anime-cover:$tag', child: image);
  }

  Widget _badge(BuildContext context, AppNumbers numbers) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isDark = theme.brightness == Brightness.dark;
    final AppLocalizations l10n = AppLocalizations.of(context);

    switch (widget.variant) {
      case AnimeCardVariant.episode:
        return _Pill(
          label: widget.movie
              ? l10n.typeMovie
              : numbers.text(l10n.episodeBadge(widget.badge.episode ?? 0)),
          foreground: scheme.primary,
          background: scheme.primary.withValues(alpha: isDark ? 0.16 : 0.1),
          textStyle: theme.textTheme.labelSmall?.copyWith(
            color: scheme.primary,
            fontWeight: FontWeight.w600,
          ),
        );
      case AnimeCardVariant.anime:
        return AnimeStatusPill(
          status: widget.badge.status ?? AnimeStatus.unknown,
        );
    }
  }
}

// Kept above the pill so the list and the grid always agree.
Color animeStatusColor(AnimeStatus status, AppPalette palette) =>
    switch (status) {
      AnimeStatus.ongoing => palette.statusOngoing,
      AnimeStatus.completed => palette.textSecondary,
      AnimeStatus.upcoming => palette.statusUpcoming,
      AnimeStatus.paused => palette.statusPaused,
      AnimeStatus.unknown => palette.textSecondary,
    };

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
    // An unknown status says nothing instead of pretending «قريباً».
    if (status == AnimeStatus.unknown) return const SizedBox.shrink();
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color color = animeStatusColor(status, context.palette);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : AppSpacing.sm,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.2 : 0.14),
        borderRadius: AppRadii.pillShape,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (status == AnimeStatus.ongoing) ...<Widget>[
            PulseDot(color: color, size: compact ? 5 : 6, animate: false),
            const SizedBox(width: 5),
          ],
          Flexible(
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
          ),
        ],
      ),
    );
  }
}

class AnimeCardBadge {
  const AnimeCardBadge._(this.episode, this.status);

  const AnimeCardBadge.episode(int number) : this._(number, null);

  const AnimeCardBadge.status(AnimeStatus status) : this._(null, status);

  final int? episode;
  final AnimeStatus? status;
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
          PhosphorIconsRegular.clock,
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
              Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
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
