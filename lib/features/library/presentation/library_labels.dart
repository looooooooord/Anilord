import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/features/library/domain/library_section.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

extension LibrarySectionPresentation on LibrarySection {
  String label(AppLocalizations l10n) => switch (this) {
    LibrarySection.watching => l10n.sectionWatching,
    LibrarySection.later => l10n.sectionLater,
    LibrarySection.completed => l10n.sectionCompleted,
    LibrarySection.soon => l10n.sectionSoon,
  };

  IconData get icon => switch (this) {
    LibrarySection.watching => PhosphorIconsRegular.playCircle,
    LibrarySection.later => PhosphorIconsRegular.clock,
    LibrarySection.completed => PhosphorIconsRegular.checkCircle,
    LibrarySection.soon => PhosphorIconsRegular.calendarBlank,
  };

  IconData get activeIcon => switch (this) {
    LibrarySection.watching => PhosphorIconsFill.playCircle,
    LibrarySection.later => PhosphorIconsFill.clock,
    LibrarySection.completed => PhosphorIconsFill.checkCircle,
    LibrarySection.soon => PhosphorIconsFill.calendarBlank,
  };
}
