import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// A quiet mark on a saved cover: small, soft and out of the way. It follows
/// the library, so it leaves the moment the title is removed.
class LibraryBadge extends ConsumerWidget {
  const LibraryBadge({required this.animeRef, this.size = 20, super.key});

  final AnimeRef? animeRef;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AnimeRef? target = animeRef;
    if (target == null) return const SizedBox.shrink();
    final List<LibraryEntry> entries =
        ref.watch(libraryEntriesProvider).asData?.value ??
        const <LibraryEntry>[];
    bool saved = false;
    for (final LibraryEntry entry in entries) {
      if (entry.animeRef == target) {
        saved = true;
        break;
      }
    }
    if (!saved) return const SizedBox.shrink();

    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.mediaScrim.withValues(alpha: 0.34),
          borderRadius: BorderRadius.circular(size * 0.34),
        ),
        alignment: Alignment.center,
        child: Icon(
          AppIcons.books,
          size: size * 0.6,
          color: AppColors.mediaWhite.withValues(alpha: 0.82),
        ),
      ),
    );
  }
}
