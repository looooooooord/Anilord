import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/support/title_normalization.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/anime_list_card.dart';

/// Small type badge shared by related and search cards: فيلم، أوفا، حلقة خاصة،
/// قريباً or the series label.
class AnimeTypeBadge extends StatelessWidget {
  const AnimeTypeBadge({
    required this.type,
    required this.upcoming,
    this.compact = false,
    super.key,
  });

  AnimeTypeBadge.forAnime(AnimeSummary anime, {bool compact = false, Key? key})
    : this(
        type: detectAnimeType(sourceType: anime.type, title: anime.title),
        upcoming: isUpcoming(status: anime.status, title: anime.title),
        compact: compact,
        key: key,
      );

  final AnimeType type;
  final bool upcoming;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool isUpcoming = upcoming;
    final bool isDark = theme.brightness == Brightness.dark;
    final Color color = isUpcoming
        ? animeStatusColor(AnimeStatus.upcoming, scheme)
        : scheme.onSurfaceVariant;
    final String label = isUpcoming
        ? l10n.statusUpcoming
        : switch (type) {
            AnimeType.movie => l10n.typeMovie,
            AnimeType.ova => l10n.typeOva,
            AnimeType.ona => l10n.typeOna,
            AnimeType.special => l10n.typeSpecial,
            AnimeType.tv => l10n.typeTv,
            AnimeType.unknown => l10n.typeTv,
          };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : AppSpacing.xs,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.22 : 0.14),
        borderRadius: AppRadii.pillShape,
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: compact ? 9 : 10,
        ),
      ),
    );
  }
}
