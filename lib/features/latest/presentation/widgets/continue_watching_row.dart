import 'dart:async';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/navigation/navigation_guard.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/core/widgets/app_toast_failure.dart';
import 'package:anilord/core/widgets/card_actions_sheet.dart';
import 'package:anilord/core/widgets/episode_cover.dart';
import 'package:anilord/core/widgets/section_header.dart';
import 'package:anilord/core/widgets/unavailable_badge.dart';
import 'package:anilord/features/library/data/continue_watching.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The horizontal «تابع المشاهدة» shelf between the hero and the newest
/// episodes. It renders nothing while there is nothing to resume.
class ContinueWatchingRow extends ConsumerWidget {
  const ContinueWatchingRow({super.key});

  static const double _cardWidth = 200;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<ContinueWatchingEntry> entries =
        ref.watch(continueWatchingProvider).asData?.value ??
        const <ContinueWatchingEntry>[];
    if (entries.isEmpty) return const SizedBox.shrink();
    final AppLocalizations l10n = AppLocalizations.of(context);

    return AnimatedSize(
      duration: AppDurations.normal,
      curve: AppCurves.standard,
      alignment: AlignmentDirectional.topStart,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionHeader(title: l10n.continueWatchingSection),
          SizedBox(
            height: 172,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.md,
                AppSpacing.xxs,
                AppSpacing.md,
                0,
              ),
              itemCount: entries.length,
              separatorBuilder: (BuildContext context, int index) =>
                  const SizedBox(width: AppSpacing.sm),
              itemBuilder: (BuildContext context, int index) => _Card(
                key: ValueKey<String>(entries[index].animeRef.opaque),
                entry: entries[index],
                width: _cardWidth,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends ConsumerWidget {
  const _Card({super.key, required this.entry, required this.width});

  final ContinueWatchingEntry entry;
  final double width;

  void _open(BuildContext context) {
    AppNavigation.pushOnce(
      context,
      '/watch/${entry.launch.episodeRef.opaque}',
      extra: entry.launch,
    );
  }

  Future<void> _menu(BuildContext context, WidgetRef ref) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ContinueWatchingController controller = ref.read(
      continueWatchingProvider.notifier,
    );
    await showCardActions(
      context,
      title: entry.animeTitle,
      coverUrl: entry.coverUrl,
      subtitle: l10n.continueWatchingSection,
      actions: <CardAction>[
        CardAction(
          icon: AppIcons.playFill,
          label: l10n.continueAction,
          onSelected: () => _open(context),
        ),
        CardAction(
          icon: AppIcons.info,
          label: l10n.detailsAction,
          onSelected: () => AppNavigation.pushOnce(
            context,
            '/anime/${entry.animeRef.opaque}',
          ),
        ),
        CardAction(
          icon: AppIcons.checkCircle,
          label: l10n.markWatchedAction,
          onSelected: () => _guard(
            context,
            l10n,
            () => controller.markWatched(entry.progress),
          ),
        ),
        CardAction(
          icon: AppIcons.eyeSlash,
          label: l10n.continueRemove,
          destructive: true,
          onSelected: () {
            // The toast goes up first, while the card still has a context:
            // the shelf empties itself out from under this widget one frame
            // later.
            if (context.mounted) {
              AppToast.undo(
                context,
                l10n.continueRemoved,
                actionLabel: l10n.undo,
                onAction: () => unawaited(controller.restore(entry.animeRef)),
              );
            }
            unawaited(
              _guard(context, l10n, () => controller.hide(entry.animeRef)),
            );
          },
        ),
      ],
    );
  }

  /// An action that fails reports itself instead of taking the app down with
  /// it; the shelf keeps whatever state it had.
  Future<void> _guard(
    BuildContext context,
    AppLocalizations l10n,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } on Object catch (error) {
      if (context.mounted) {
        AppToast.error(
          context,
          toastFailureMessage(l10n, toastFailureFrom(error)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return AnimatedOpacity(
      opacity: entry.leaving ? 0 : 1,
      duration: AppDurations.fast,
      curve: AppCurves.standard,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: () => _menu(context, ref),
        child: SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Material(
                color: scheme.surfaceContainerHighest,
                borderRadius: AppRadii.mediumShape,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _open(context),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        EpisodeCover(
                          posterUrl: entry.coverUrl,
                          sourceId: entry.animeRef.sourceId,
                          animeKey: entry.animeRef.key,
                          radius: 0,
                          alignment: Alignment.topCenter,
                        ),
                        if (!isAvailableSourceId(entry.animeRef.sourceId))
                          const PositionedDirectional(
                            top: AppSpacing.xs,
                            start: AppSpacing.xs,
                            child: UnavailableBadge(compact: true),
                          ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                AppColors.transparent,
                                AppColors.mediaScrim.withValues(alpha: 0.4),
                              ],
                            ),
                          ),
                        ),
                        Center(
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: AppColors.mediaScrim.withValues(
                                alpha: 0.42,
                              ),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              AppIcons.playFill,
                              size: 16,
                              color: AppColors.mediaWhite,
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: LinearProgressIndicator(
                            value: entry.fraction,
                            minHeight: 2.5,
                            color: scheme.primary,
                            backgroundColor: AppColors.mediaWhite.withValues(
                              alpha: 0.24,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                entry.animeTitle.isEmpty
                    ? l10n.continueWatchingSection
                    : entry.animeTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                entry.isNext
                    ? l10n.continueNextEpisode(entry.episodeNumber)
                    : l10n.continueEpisodeRemaining(
                        entry.episodeNumber,
                        entry.remainingMinutes,
                      ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
