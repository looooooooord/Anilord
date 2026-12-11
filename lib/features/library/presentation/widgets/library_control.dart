import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/library_repository.dart';
import 'package:anilord/features/library/presentation/library_labels.dart';
import 'package:anilord/features/library/presentation/widgets/library_morph_icon.dart';
import 'package:anilord/features/auth/presentation/widgets/guest_prompt.dart';
import 'package:anilord/features/library/presentation/widgets/library_sheet.dart';

/// The saved entry of [anime], or null when the title is not in the library.
LibraryEntry? libraryEntryOf(WidgetRef ref, AnimeRef animeRef) {
  final List<LibraryEntry> entries =
      ref.read(libraryEntriesProvider).asData?.value ?? const <LibraryEntry>[];
  for (final LibraryEntry entry in entries) {
    if (entry.animeRef == animeRef) return entry;
  }
  return null;
}

/// Opens the shelf picker: the four sections with the current one marked, a
/// move to another section, and removal.
Future<void> openLibraryPicker(BuildContext context, AnimeSummary anime) =>
    showLibrarySheet(context, anime);

/// Removes a saved title at once and offers «تراجع» for a moment.
///
/// The shelf updates before the write finishes; the toast restores the whole
/// entry, section included, so one tap is never final.
Future<void> removeFromLibrary(
  BuildContext context,
  WidgetRef ref,
  LibraryEntry entry,
) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final LibraryRepository repository = ref.read(libraryRepositoryProvider);
  unawaited(HapticFeedback.selectionClick());
  try {
    await repository.remove(entry.animeRef);
  } on Object {
    if (context.mounted) AppToast.error(context, l10n.actionFailed);
    return;
  }
  if (!context.mounted) return;
  AppToast.show(
    context,
    l10n.libraryRemoved,
    actionLabel: l10n.undo,
    onAction: () => unawaited(repository.add(entry.snapshot, entry.section)),
  );
}

/// One tap on a title that is not saved: the picker, not a silent default.
Future<void> addToLibraryFlow(BuildContext context, AnimeSummary anime) =>
    openLibraryPicker(context, anime);

/// The library button of a title, the same on every screen.
///
/// - Not in the library: a tap opens the picker with every section.
/// - In the library: a tap removes the title at once, with «تراجع».
/// - A long press always opens the picker, with the current section marked.
///
/// The icon is an outline bookmark that becomes the filled icon of its section
/// with a short pop, and it reads the same provider as every other screen, so
/// it changes everywhere at once. A tap that arrives while a write is running
/// is ignored, so two fast taps never add and remove in the same breath.
class LibraryControl extends ConsumerStatefulWidget {
  const LibraryControl({
    required this.anime,
    this.size = AppIconSizes.regular,
    this.inactiveColor,
    this.background,
    this.tooltip,
    super.key,
  });

  final AnimeSummary anime;
  final double size;
  final Color? inactiveColor;

  /// Paints a round surface behind the icon, for a bar of round actions.
  final Color? background;

  /// The label a long press announces; defaults to the sheet title.
  final String? tooltip;

  @override
  ConsumerState<LibraryControl> createState() => _LibraryControlState();
}

class _LibraryControlState extends ConsumerState<LibraryControl> {
  bool _busy = false;

  /// A guest has no account to sync the library to: one short prompt, then the
  /// same button again.
  Future<bool> _blockedByGuest() async {
    final bool blocked = await showGuestAccountPrompt(context, ref);
    return blocked || !mounted;
  }

  Future<void> _tap() async {
    if (_busy) return;
    final LibraryEntry? entry = libraryEntryOf(ref, widget.anime.ref);
    if (await _blockedByGuest()) return;
    if (!mounted) return;
    if (entry != null) {
      _busy = true;
      try {
        await removeFromLibrary(context, ref, entry);
      } finally {
        _busy = false;
      }
      return;
    }
    _busy = true;
    try {
      await addToLibraryFlow(context, widget.anime);
    } finally {
      _busy = false;
    }
  }

  Future<void> _longPress() async {
    if (_busy) return;
    if (await _blockedByGuest()) return;
    if (!mounted) return;
    _busy = true;
    unawaited(HapticFeedback.mediumImpact());
    try {
      await openLibraryPicker(context, widget.anime);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<LibraryEntry> entries =
        ref.watch(libraryEntriesProvider).asData?.value ??
        const <LibraryEntry>[];
    LibraryEntry? entry;
    for (final LibraryEntry item in entries) {
      if (item.animeRef == widget.anime.ref) {
        entry = item;
        break;
      }
    }

    final Widget icon = LibraryMorphIcon(
      active: entry != null,
      activeIcon: entry?.section.activeIcon ?? PhosphorIconsRegular.bookmarkSimple,
      size: widget.size,
      inactiveColor: widget.inactiveColor ?? scheme.onSurfaceVariant,
    );

    return Semantics(
      button: true,
      toggled: entry != null,
      label: entry == null
          ? l10n.addToLibrary
          : entry.section.label(l10n),
      child: Tooltip(
        message: widget.tooltip ?? l10n.librarySheetTitle,
        excludeFromSemantics: true,
        child: InkResponse(
          onTap: _tap,
          onLongPress: _longPress,
          radius: widget.size * 0.9,
          containedInkWell: widget.background != null,
          customBorder: const CircleBorder(),
          child: widget.background == null
              ? Padding(
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  child: icon,
                )
              : Container(
                  width: AppSpacing.xxl + AppSpacing.md,
                  height: AppSpacing.xxl + AppSpacing.md,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: widget.background,
                    shape: BoxShape.circle,
                  ),
                  child: icon,
                ),
        ),
      ),
    );
  }
}
