import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

/// The orders the library offers.
enum LibrarySort {
  lastUpdated,
  dateAdded,
  alphabetical,
  topRated;

  static LibrarySort fromName(String? name) {
    for (final LibrarySort value in LibrarySort.values) {
      if (value.name == name) return value;
    }
    return LibrarySort.lastUpdated;
  }

  String label(AppLocalizations l10n) => switch (this) {
    LibrarySort.lastUpdated => l10n.sortLastUpdated,
    LibrarySort.dateAdded => l10n.sortDateAdded,
    LibrarySort.alphabetical => l10n.sortAlphabeticalLabel,
    LibrarySort.topRated => l10n.sortTopRatedLabel,
  };

  IconData get icon => switch (this) {
    LibrarySort.lastUpdated => PhosphorIconsRegular.clockCounterClockwise,
    LibrarySort.dateAdded => PhosphorIconsRegular.calendarPlus,
    LibrarySort.alphabetical => PhosphorIconsRegular.sortAscending,
    LibrarySort.topRated => PhosphorIconsRegular.star,
  };
}

/// The sheet's answer: an order plus its direction.
class LibrarySortChoice {
  const LibrarySortChoice(this.sort, this.ascending);

  final LibrarySort sort;
  final bool ascending;
}

Future<LibrarySortChoice?> showLibrarySortSheet(
  BuildContext context, {
  required LibrarySort sort,
  required bool ascending,
}) {
  return AppSheets.show<LibrarySortChoice>(
    context,
    title: AppLocalizations.of(context).sortByTitle,
    body: _SortBody(sort: sort, ascending: ascending),
  );
}

class _SortBody extends StatefulWidget {
  const _SortBody({required this.sort, required this.ascending});

  final LibrarySort sort;
  final bool ascending;

  @override
  State<_SortBody> createState() => _SortBodyState();
}

class _SortBodyState extends State<_SortBody> {
  late LibrarySort _sort = widget.sort;
  late bool _ascending = widget.ascending;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final LibrarySort value in LibrarySort.values)
            ListTile(
              onTap: () => setState(() => _sort = value),
              contentPadding: const EdgeInsetsDirectional.symmetric(
                horizontal: AppSpacing.xs,
              ),
              leading: Icon(value.icon, size: 20),
              title: Text(
                value.label(l10n),
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: value == _sort ? scheme.primary : scheme.onSurface,
                  fontWeight: value == _sort
                      ? FontWeight.w600
                      : FontWeight.w400,
                ),
              ),
              trailing: value == _sort
                  ? Icon(
                      PhosphorIconsFill.checkCircle,
                      size: 18,
                      color: scheme.primary,
                    )
                  : null,
            ),
          const SizedBox(height: AppSpacing.sm),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: <ButtonSegment<bool>>[
              ButtonSegment<bool>(
                value: true,
                icon: const Icon(PhosphorIconsRegular.sortAscending, size: 18),
                label: Text(l10n.sortAscending),
              ),
              ButtonSegment<bool>(
                value: false,
                icon: const Icon(PhosphorIconsRegular.sortDescending, size: 18),
                label: Text(l10n.sortDescending),
              ),
            ],
            selected: <bool>{_ascending},
            onSelectionChanged: (Set<bool> value) =>
                setState(() => _ascending = value.first),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop(LibrarySortChoice(_sort, _ascending)),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 46),
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadii.pillShape,
              ),
              textStyle: theme.textTheme.labelLarge,
            ),
            child: Text(l10n.saveChanges),
          ),
        ],
      ),
    );
  }
}
