import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wolt_modal_sheet/wolt_modal_sheet.dart';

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
  final AppLocalizations l10n = AppLocalizations.of(context);
  final _FiltersController controller = _FiltersController(filters);
  final ValueNotifier<WoltModalSheetPageListBuilder> pages =
      ValueNotifier<WoltModalSheetPageListBuilder>(
        (BuildContext sheetContext) => <SliverWoltModalSheetPage>[
          SliverWoltModalSheetPage(
            hasTopBarLayer: true,
            isTopBarLayerAlwaysVisible: true,
            pageTitle: Text(l10n.openFilters),
            resizeToAvoidBottomInset: true,
            mainContentSliversBuilder: (BuildContext _) => <Widget>[
              SliverToBoxAdapter(
                child: _FiltersBody(
                  controller: controller,
                  l10n: l10n,
                ),
              ),
            ],
            // The two actions stay on screen while the choices scroll.
            stickyActionBar: _FiltersActions(
              controller: controller,
              l10n: l10n,
              onApply: () =>
                  Navigator.of(sheetContext).pop(controller.value),
            ),
          ),
        ],
      );

  return Navigator.of(context).push<AnimeFilters>(
    WoltModalSheetRoute<AnimeFilters>(
      pageListBuilderNotifier: pages,
      modalBarrierColor: AppSheets.barrierColor(context),
      modalTypeBuilder: (BuildContext _) => const WoltBottomSheetType(),
    ),
  );
}

/// What the sheet is choosing right now. It lives outside the widget so the
/// sticky action bar and the scrolling choices read the same values.
class _FiltersController extends ChangeNotifier {
  _FiltersController(this.initial)
    : _genres = initial.genres.toSet(),
      _status = initial.status,
      _type = initial.type,
      _sort = initial.sort,
      _yearsActive = initial.yearFrom != null || initial.yearTo != null,
      _yearFrom = (initial.yearFrom ?? yearMin).toDouble(),
      _yearTo = (initial.yearTo ?? DateTime.now().year).toDouble();

  static const int yearMin = 1980;

  final AnimeFilters initial;
  final Set<String> _genres;
  AnimeStatus? _status;
  AnimeType? _type;
  AnimeSort _sort;
  bool _yearsActive;
  double _yearFrom;
  double _yearTo;

  int get yearMax => DateTime.now().year;

  AnimeFilters get value => AnimeFilters(
    genres: <String>[..._genres],
    status: _status,
    type: _type,
    yearFrom: _yearsActive ? _yearFrom.round() : null,
    yearTo: _yearsActive ? _yearTo.round() : null,
    sort: _sort,
  );

  void toggleGenre(String genre) {
    if (!_genres.add(genre)) _genres.remove(genre);
    notifyListeners();
  }

  void setStatus(AnimeStatus? status) {
    _status = status;
    notifyListeners();
  }

  void setType(AnimeType? type) {
    _type = type;
    notifyListeners();
  }

  void setSort(AnimeSort sort) {
    _sort = sort;
    notifyListeners();
  }

  void setYears(RangeValues values) {
    _yearsActive = true;
    _yearFrom = values.start;
    _yearTo = values.end;
    notifyListeners();
  }

  void dropMissingGenres(Set<String> allowed) {
    final int before = _genres.length;
    _genres.removeWhere((String genre) => !allowed.contains(genre));
    if (_genres.length != before) notifyListeners();
  }

  void reset() {
    _genres.clear();
    _status = null;
    _type = null;
    _sort = AnimeSort.newest;
    _yearsActive = false;
    _yearFrom = yearMin.toDouble();
    _yearTo = DateTime.now().year.toDouble();
    notifyListeners();
  }

  bool get isClean =>
      _genres.isEmpty &&
      _status == null &&
      _type == null &&
      _sort == AnimeSort.newest &&
      !_yearsActive;
}

class _FiltersBody extends ConsumerWidget {
  const _FiltersBody({required this.controller, required this.l10n});

  final _FiltersController controller;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ContentGate gate = ref.watch(contentGateProvider);
    final List<String> visible = <String>[
      for (final String genre in genreCatalog)
        if (!gate.hides(genres: <String>[genre], title: '')) genre,
    ];
    controller.dropMissingGenres(visible.toSet());

    return ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, Widget? child) {
        return Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.lg,
            AppSpacing.xs,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _section(
                context,
                l10n.filterGenres,
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: <Widget>[
                    for (final String genre in visible)
                      _chip(
                        context,
                        label: genre,
                        selected: controller._genres.contains(genre),
                        onTap: () => controller.toggleGenre(genre),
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
                  children: <Widget>[
                    _chip(
                      context,
                      label: l10n.filterAll,
                      selected: controller._status == null,
                      onTap: () => controller.setStatus(null),
                    ),
                    for (final AnimeStatus status in AnimeStatus.values)
                      if (status != AnimeStatus.unknown)
                        _chip(
                          context,
                          label: _statusLabel(l10n, status),
                          selected: controller._status == status,
                          onTap: () => controller.setStatus(status),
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
                  children: <Widget>[
                    _chip(
                      context,
                      label: l10n.filterAll,
                      selected: controller._type == null,
                      onTap: () => controller.setType(null),
                    ),
                    for (final AnimeType type in AnimeType.values)
                      if (type != AnimeType.unknown)
                        _chip(
                          context,
                          label: _typeLabel(l10n, type),
                          selected: controller._type == type,
                          onTap: () => controller.setType(type),
                        ),
                  ],
                ),
              ),
              _section(
                context,
                l10n.filterYear,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${controller._yearFrom.round()} – '
                      '${controller._yearTo.round()}',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: controller._yearsActive
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    RangeSlider(
                      values: RangeValues(
                        controller._yearFrom,
                        controller._yearTo,
                      ),
                      min: _FiltersController.yearMin.toDouble(),
                      max: controller.yearMax.toDouble(),
                      divisions: controller.yearMax - _FiltersController.yearMin,
                      labels: RangeLabels(
                        '${controller._yearFrom.round()}',
                        '${controller._yearTo.round()}',
                      ),
                      onChanged: controller.setYears,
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
                  children: <Widget>[
                    _chip(
                      context,
                      label: l10n.sortNewest,
                      selected: controller._sort == AnimeSort.newest,
                      onTap: () => controller.setSort(AnimeSort.newest),
                    ),
                    _chip(
                      context,
                      label: l10n.sortTopRated,
                      selected: controller._sort == AnimeSort.topRated,
                      onTap: () => controller.setSort(AnimeSort.topRated),
                    ),
                    _chip(
                      context,
                      label: l10n.sortAlphabetical,
                      selected: controller._sort == AnimeSort.alphabetical,
                      onTap: () =>
                          controller.setSort(AnimeSort.alphabetical),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _section(BuildContext context, String title, Widget child) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          child,
        ],
      ),
    );
  }

  Widget _chip(
    BuildContext context, {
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
      showCheckmark: true,
      checkmarkColor: scheme.onPrimary,
      selectedColor: scheme.primary,
      backgroundColor: Colors.transparent,
      side: BorderSide(
        color: selected ? Colors.transparent : scheme.outlineVariant,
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

class _FiltersActions extends StatelessWidget {
  const _FiltersActions({
    required this.controller,
    required this.l10n,
    required this.onApply,
  });

  final _FiltersController controller;
  final AppLocalizations l10n;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: ListenableBuilder(
            listenable: controller,
            builder: (BuildContext context, Widget? child) => Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: controller.isClean ? null : controller.reset,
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
                    onPressed: onApply,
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
      ),
    );
  }
}
