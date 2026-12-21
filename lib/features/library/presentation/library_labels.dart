import 'package:material_ui/material_ui.dart';
import 'package:anilord/core/theme/app_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/features/library/domain/library_section.dart';

extension LibrarySectionPresentation on LibrarySection {
  String label(AppLocalizations l10n) => switch (this) {
    LibrarySection.watching => l10n.sectionWatching,
    LibrarySection.later => l10n.sectionLater,
    LibrarySection.completed => l10n.sectionCompleted,
    LibrarySection.soon => l10n.sectionSoon,
  };

  IconData get icon => switch (this) {
    LibrarySection.watching => AppIcons.playCircle,
    LibrarySection.later => AppIcons.clock,
    LibrarySection.completed => AppIcons.checkCircle,
    LibrarySection.soon => AppIcons.calendarBlank,
  };

  IconData get activeIcon => switch (this) {
    LibrarySection.watching => AppIcons.playCircleFill,
    LibrarySection.later => AppIcons.clockFill,
    LibrarySection.completed => AppIcons.checkCircleFill,
    LibrarySection.soon => AppIcons.calendarBlankFill,
  };
}
