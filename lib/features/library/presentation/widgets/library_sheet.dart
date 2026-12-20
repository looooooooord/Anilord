import 'dart:async';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/library_repository.dart';
import 'package:anilord/features/library/domain/library_section.dart';
import 'package:anilord/features/library/presentation/library_labels.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

/// Opens the shared library sheet for [anime]: the four shelves with the
/// current one checked, and removal once the title is saved.
Future<void> showLibrarySheet(BuildContext context, AnimeSummary anime) {
  return AppSheets.show<void>(
    context,
    title: AppLocalizations.of(context).librarySheetTitle,
    body: _LibrarySheet(anime: anime),
  );
}

class _LibrarySheet extends ConsumerWidget {
  const _LibrarySheet({required this.anime});

  final AnimeSummary anime;

  LibraryEntry? _entryOf(List<LibraryEntry> entries, AnimeRef animeRef) {
    for (final LibraryEntry entry in entries) {
      if (entry.animeRef == animeRef) return entry;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<LibraryEntry> entries =
        ref.watch(libraryEntriesProvider).asData?.value ??
        const <LibraryEntry>[];
    final LibraryEntry? current = _entryOf(entries, anime.ref);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final LibrarySection section in LibrarySection.values)
          ListTile(
            leading: Icon(
              section.icon,
              color: current?.section == section
                  ? scheme.primary
                  : scheme.onSurfaceVariant,
            ),
            title: Text(
              section.label(l10n),
              style: theme.textTheme.bodyLarge?.copyWith(
                color: current?.section == section
                    ? scheme.primary
                    : scheme.onSurface,
                fontWeight: current?.section == section
                    ? FontWeight.w600
                    : FontWeight.w400,
              ),
            ),
            trailing: current?.section == section
                ? Icon(PhosphorIconsFill.check, color: scheme.primary, size: 20)
                : null,
            onTap: () => _select(context, ref, section),
          ),
        if (current != null) ...<Widget>[
          const Divider(height: AppSpacing.md),
          ListTile(
            leading: Icon(PhosphorIconsRegular.trash, color: scheme.error),
            title: Text(
              l10n.removeFromLibrary,
              style: theme.textTheme.bodyLarge?.copyWith(color: scheme.error),
            ),
            onTap: () => _remove(context, ref, current),
          ),
        ],
      ],
    );
  }

  /// The shelf changes on screen before the write finishes; a failed write
  /// takes the change back and says so.
  Future<void> _select(
    BuildContext context,
    WidgetRef ref,
    LibrarySection section,
  ) async {
    final NavigatorState navigator = Navigator.of(context);
    final AppLocalizations l10n = AppLocalizations.of(context);
    final LibraryRepository repository = ref.read(libraryRepositoryProvider);
    final double bottom = AppToast.bottomMarginFor(context);
    final AnimeSummary saved = anime;
    final String savedMessage = l10n.libraryAddedTo(section.label(l10n));
    final String failed = l10n.librarySaveFailed;
    unawaited(HapticFeedback.selectionClick());
    AppToast.success(context, savedMessage);
    navigator.pop();
    try {
      await repository.add(saved, section);
    } on Object {
      try {
        await repository.remove(saved.ref);
      } on Object {
        // The shelf already reflects the failed write.
      }
      AppToast.afterDismiss(failed, bottom: bottom);
    }
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    LibraryEntry entry,
  ) async {
    final NavigatorState navigator = Navigator.of(context);
    final AppLocalizations l10n = AppLocalizations.of(context);
    final LibraryRepository repository = ref.read(libraryRepositoryProvider);
    final String removed = l10n.libraryRemoved;
    final String undo = l10n.undo;
    unawaited(HapticFeedback.selectionClick());
    // The row leaves the shelf at once, and the toast can restore it whole.
    unawaited(repository.remove(entry.animeRef));
    AppToast.show(
      context,
      removed,
      actionLabel: undo,
      onAction: () => unawaited(repository.add(entry.snapshot, entry.section)),
    );
    navigator.pop();
  }
}
