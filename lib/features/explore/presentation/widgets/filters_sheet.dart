import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/constants/genre_catalog.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/sources/models/anime_filters.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';

/// Opens the filters sheet and returns the chosen filters, or null when the
/// sheet is dismissed.
Future<AnimeFilters?> showFiltersSheet(
  BuildContext context, {
  required AnimeFilters filters,
}) {
  return AppSheets.show<AnimeFilters>(
    context,
    title: AppLocalizations.of(context).openFilters,
    showHeader: false,
    scrollable: false,
    body: _FiltersSheet(initial: filters),
  );
}

class _FiltersSheet extends ConsumerStatefulWidget {
  const _FiltersSheet({required this.initial});

  final AnimeFilters initial;

  @override
  ConsumerState<_FiltersSheet> createState() => _FiltersSheetState();
}

class _FiltersSheetState extends ConsumerState<_FiltersSheet> {
  static const int _yearMin = 1980;

  late final Set<String> _genres = widget.initial.genres.toSet();
  late AnimeStatus? _status = widget.initial.status;
  late AnimeType? _type = widget.initial.type;
  late AnimeSort _sort = widget.initial.sort;
  late bool _yearsActive =
      widget.initial.yearFrom != null || widget.initial.yearTo != null;

  int get _yearMax => DateTime.now().year;

  /// The catalogue minus whatever the +18 gate keeps hidden; the choice
  /// already stored is dropped as well, so a filter can never keep an adult
  /// genre alive after the setting is turned off.
  List<String> _visibleGenres() {
    final ContentGate gate = ref.watch(contentGateProvider);
    final List<String> visible = <String>[
      for (final String genre in genreCatalog)
        if (!gate.hides(genres: <String>[genre], title: '')) genre,
    ];
    if (gate.hidesAdult) {
      _genres.removeWhere((String genre) => !visible.contains(genre));
    }
    return visible;
  }

  late double _yearFrom = (widget.initial.yearFrom ?? _yearMin).toDouble();
  late double _yearTo = (widget.initial.yearTo ?? _yearMax).toDouble();

  void _reset() {
    setState(() {
      _genres.clear();
      _status = null;
      _type = null;
      _sort = AnimeSort.newest;
      _yearsActive = false;
      _yearFrom = _yearMin.toDouble();
      _yearTo = _yearMax.toDouble();
    });
  }

  void _apply() {
    Navigator.of(context).pop(
      AnimeFilters(
        genres: <String>[..._genres],
        status: _status,
        type: _type,
        yearFrom: _yearsActive ? _yearFrom.round() : null,
        yearTo: _yearsActive ? _yearTo.round() : null,
        sort: _sort,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final double height = MediaQuery.sizeOf(context).height * 0.85;

    return SizedBox(
      height: height,
      child: Column(
        children: [
          const SizedBox(height: AppSpacing.sm),
          Container(
            width: 32,
            height: 4,
            decoration: BoxDecoration(
              color: scheme.outlineVariant,
              borderRadius: AppRadii.pillShape,
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              children: [
                _section(
                  context,
                  l10n.filterGenres,
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final String genre in _visibleGenres())
                        _chip(
                          label: genre,
                          selected: _genres.contains(genre),
                          onTap: () => setState(() {
                            if (!_genres.add(genre)) _genres.remove(genre);
                          }),
                        ),
                    ],
                  ),
                ),
                _section(
                  context,
                  l10n.filterStatus,
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      _chip(
                        label: l10n.filterAll,
                        selected: _status == null,
                        onTap: () => setState(() => _status = null),
                      ),
                      for (final AnimeStatus status in AnimeStatus.values)
                        if (status != AnimeStatus.unknown)
                          _chip(
                            label: _statusLabel(l10n, status),
                            selected: _status == status,
                            onTap: () => setState(() => _status = status),
                          ),
                    ],
                  ),
                ),
                _section(
                  context,
                  l10n.filterType,
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      _chip(
                        label: l10n.filterAll,
                        selected: _type == null,
                        onTap: () => setState(() => _type = null),
                      ),
                      for (final AnimeType type in AnimeType.values)
                        if (type != AnimeType.unknown)
                          _chip(
                            label: _typeLabel(l10n, type),
                            selected: _type == type,
                            onTap: () => setState(() => _type = type),
                          ),
                    ],
                  ),
                ),
                _section(
                  context,
                  l10n.filterYear,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_yearFrom.round()} – ${_yearTo.round()}',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: _yearsActive
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      RangeSlider(
                        values: RangeValues(_yearFrom, _yearTo),
                        min: _yearMin.toDouble(),
                        max: _yearMax.toDouble(),
                        divisions: _yearMax - _yearMin,
                        labels: RangeLabels(
                          '${_yearFrom.round()}',
                          '${_yearTo.round()}',
                        ),
                        onChanged: (RangeValues values) => setState(() {
                          _yearsActive = true;
                          _yearFrom = values.start;
                          _yearTo = values.end;
                        }),
                      ),
                    ],
                  ),
                ),
                _section(
                  context,
                  l10n.filterSort,
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      _chip(
                        label: l10n.sortNewest,
                        selected: _sort == AnimeSort.newest,
                        onTap: () => setState(() => _sort = AnimeSort.newest),
                      ),
                      _chip(
                        label: l10n.sortTopRated,
                        selected: _sort == AnimeSort.topRated,
                        onTap: () => setState(() => _sort = AnimeSort.topRated),
                      ),
                      _chip(
                        label: l10n.sortAlphabetical,
                        selected: _sort == AnimeSort.alphabetical,
                        onTap: () =>
                            setState(() => _sort = AnimeSort.alphabetical),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _reset,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppRadii.pillShape,
                        ),
                        textStyle: theme.textTheme.labelLarge,
                      ),
                      child: Text(l10n.filtersReset),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _apply,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppRadii.pillShape,
                        ),
                        textStyle: theme.textTheme.labelLarge,
                      ),
                      child: Text(l10n.filtersApply),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(BuildContext context, String title, Widget child) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.sm),
          child,
        ],
      ),
    );
  }

  Widget _chip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      selectedColor: scheme.primary,
      backgroundColor: AppColors.transparent,
      side: BorderSide(
        color: selected ? AppColors.transparent : scheme.outlineVariant,
      ),
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.pillShape),
      labelStyle: theme.textTheme.labelMedium?.copyWith(
        color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      ),
    );
  }

  static String _statusLabel(AppLocalizations l10n, AnimeStatus status) =>
      switch (status) {
        AnimeStatus.ongoing => l10n.statusOngoing,
        AnimeStatus.completed => l10n.statusCompleted,
        AnimeStatus.upcoming => l10n.statusUpcoming,
        AnimeStatus.paused => l10n.statusPaused,
        AnimeStatus.unknown => l10n.filterAll,
      };

  static String _typeLabel(AppLocalizations l10n, AnimeType type) =>
      switch (type) {
        AnimeType.tv => l10n.typeTv,
        AnimeType.movie => l10n.typeMovie,
        AnimeType.ova => l10n.typeOva,
        AnimeType.ona => l10n.typeOna,
        AnimeType.special => l10n.typeSpecial,
        AnimeType.unknown => l10n.filterAll,
      };
}
