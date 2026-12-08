import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/theme/app_palette.dart';
import 'package:anilord/core/utils/relative_time.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';

/// «جديد»: an episode released in the last 24 hours that has not been watched.
///
/// Only this small pill listens to the minute ticker and to watch progress,
/// so the badge updates on its own without rebuilding the card around it.
class NewBadge extends ConsumerWidget {
  const NewBadge({
    required this.releasedAt,
    required this.episodeKey,
    super.key,
  });

  final DateTime releasedAt;
  final String? episodeKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A minute passes: only this badge re-evaluates.
    ref.watch(minuteTickProvider);
    final List<WatchProgress> progress =
        ref.watch(watchProgressProvider).asData?.value ??
        const <WatchProgress>[];
    final String? key = episodeKey;
    final bool watched =
        key != null &&
        progress.any(
          (WatchProgress item) => item.episodeRef.opaque == key && item.isWatched,
        );
    final Duration age = DateTime.now().difference(releasedAt);
    if (watched || age >= const Duration(hours: 24) || age.isNegative) {
      return const SizedBox.shrink();
    }

    final ThemeData theme = Theme.of(context);
    return Container(
      key: const ValueKey<String>('new-badge'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: context.palette.newBadge.withValues(alpha: 0.14),
        borderRadius: AppRadii.pillShape,
      ),
      child: Text(
        AppLocalizations.of(context).newBadge,
        maxLines: 1,
        style: theme.textTheme.labelSmall?.copyWith(
          color: context.palette.newBadge,
          fontWeight: FontWeight.w600,
          fontSize: 10,
        ),
      ),
    );
  }
}
