import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

/// How far back a birth date may reach.
const int kOldestAge = 100;

/// The youngest age the app accepts; mirrors the rules and the client.
const int kYoungestAge = kMinimumAge;

/// The month names in the app's own strings, January first.
List<String> monthNames(AppLocalizations l10n) => <String>[
  l10n.monthJanuary,
  l10n.monthFebruary,
  l10n.monthMarch,
  l10n.monthApril,
  l10n.monthMay,
  l10n.monthJune,
  l10n.monthJuly,
  l10n.monthAugust,
  l10n.monthSeptember,
  l10n.monthOctober,
  l10n.monthNovember,
  l10n.monthDecember,
];

/// `15 مارس 2008` — the one place a birth date is written down.
String formatBirthDate(AppLocalizations l10n, DateTime date) =>
    '${date.day} ${monthNames(l10n)[date.month - 1]} ${date.year}';

/// Opens the birth date wheels and returns the confirmed date, or null.
Future<DateTime?> pickBirthDate(
  BuildContext context, {
  DateTime? current,
  String? title,
  String? action,
}) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final DateTime? result = await AppSheets.raw<DateTime>(
    context,
    builder: (BuildContext context) => BirthDatePickerSheet(
      current: current,
      title: title ?? l10n.birthDateChoose,
      action: action ?? l10n.confirmAction,
    ),
  );
  return result;
}

/// Day · month · year, each a wheel that keeps its own position, under a
/// highlighted band and above a live preview of the chosen date.
class BirthDatePickerSheet extends StatefulWidget {
  const BirthDatePickerSheet({
    super.key,
    required this.title,
    required this.action,
    this.current,
    this.now,
    this.onConfirm,
  });

  final String title;
  final String action;
  final DateTime? current;

  /// Fired with the chosen date right before the sheet closes.
  final ValueChanged<DateTime>? onConfirm;

  /// Injectable for tests; the wall clock otherwise.
  final DateTime? now;

  @override
  State<BirthDatePickerSheet> createState() => _BirthDatePickerSheetState();
}

class _BirthDatePickerSheetState extends State<BirthDatePickerSheet> {
  static const double _itemExtent = 46;
  static const double _wheelHeight = 202;

  late final DateTime _now;
  late final FixedExtentScrollController _dayController;
  late final FixedExtentScrollController _monthController;
  late final FixedExtentScrollController _yearController;

  late int _day;
  late int _month;
  late int _year;

  int get _firstYear => _now.year - kOldestAge;
  int get _lastYear => _now.year - kYoungestAge;

  @override
  void initState() {
    super.initState();
    final DateTime now = widget.now ?? DateTime.now();
    _now = DateTime(now.year, now.month, now.day);

    final DateTime seed =
        widget.current ?? DateTime(_now.year - 18, _now.month, _now.day);
    _year = seed.year.clamp(_firstYear, _lastYear);
    _month = seed.month.clamp(1, 12);
    _day = seed.day.clamp(1, _daysIn(_year, _month));

    // One controller per wheel, created once: a controller rebuilt inside
    // build() loses the drag in progress and the wheel can never move.
    _dayController = FixedExtentScrollController(initialItem: _day - 1);
    _monthController = FixedExtentScrollController(initialItem: _month - 1);
    _yearController = FixedExtentScrollController(
      initialItem: _year - _firstYear,
    );
  }

  @override
  void dispose() {
    _dayController.dispose();
    _monthController.dispose();
    _yearController.dispose();
    super.dispose();
  }

  int _daysIn(int year, int month) => DateUtils.getDaysInMonth(year, month);

  DateTime get _date => DateTime(_year, _month, _day);

  int get _age => ageFromBirthDate(_date, now: _now);

  bool get _tooYoung => _age < kYoungestAge;

  void _settle(void Function() change) {
    setState(() {
      change();
      final int days = _daysIn(_year, _month);
      if (_day > days) _day = days;
    });
    // Keep the day wheel on the clamped row instead of leaving it past the
    // last day of a shorter month.
    if (_dayController.hasClients && _dayController.selectedItem != _day - 1) {
      _dayController.jumpToItem(_day - 1);
    }
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<String> months = monthNames(l10n);

    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Center(
            child: Container(
              width: 32,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                borderRadius: AppRadii.pillShape,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            height: _wheelHeight,
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                IgnorePointer(
                  child: Center(
                    child: Container(
                      height: _itemExtent,
                      margin: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.09),
                        borderRadius: AppRadii.mediumShape,
                      ),
                    ),
                  ),
                ),
                Row(
                  children: <Widget>[
                    Expanded(
                      flex: 24,
                      child: _wheel(
                        controller: _dayController,
                        count: _daysIn(_year, _month),
                        label: (int index) => '${index + 1}',
                        selected: _day - 1,
                        onChanged: (int index) =>
                            _settle(() => _day = index + 1),
                        theme: theme,
                      ),
                    ),
                    Expanded(
                      flex: 44,
                      child: _wheel(
                        controller: _monthController,
                        count: 12,
                        label: (int index) => months[index],
                        selected: _month - 1,
                        onChanged: (int index) =>
                            _settle(() => _month = index + 1),
                        theme: theme,
                      ),
                    ),
                    Expanded(
                      flex: 32,
                      child: _wheel(
                        controller: _yearController,
                        count: _lastYear - _firstYear + 1,
                        label: (int index) => '${_firstYear + index}',
                        selected: _year - _firstYear,
                        onChanged: (int index) =>
                            _settle(() => _year = _firstYear + index),
                        theme: theme,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            _tooYoung
                ? l10n.birthDateTooYoung
                : '${formatBirthDate(l10n, _date)} • ${l10n.ageYears(_age)}',
            key: const ValueKey<String>('birth-date-preview'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: _tooYoung ? scheme.error : scheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton(
            key: const ValueKey<String>('birth-date-confirm'),
            onPressed: _tooYoung
                ? null
                : () {
                    widget.onConfirm?.call(_date);
                    Navigator.of(context).pop<DateTime>(_date);
                  },
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadii.pillShape,
              ),
              textStyle: theme.textTheme.labelLarge,
            ),
            child: Text(widget.action),
          ),
        ],
      ),
    );
  }

  Widget _wheel({
    required FixedExtentScrollController controller,
    required int count,
    required String Function(int index) label,
    required int selected,
    required ValueChanged<int> onChanged,
    required ThemeData theme,
  }) {
    final ColorScheme scheme = theme.colorScheme;
    return ListWheelScrollView.useDelegate(
      controller: controller,
      itemExtent: _itemExtent,
      diameterRatio: 1.8,
      perspective: 0.003,
      physics: const FixedExtentScrollPhysics(),
      onSelectedItemChanged: (int index) {
        if (index != selected) onChanged(index);
      },
      childDelegate: ListWheelChildBuilderDelegate(
        childCount: count,
        builder: (BuildContext context, int index) {
          final bool active = index == selected;
          return Center(
            child: Text(
              label(index),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                color: active ? scheme.onSurface : scheme.onSurfaceVariant,
                fontWeight: active ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The one question asked before a permanent field is written.
Future<bool> confirmPermanentProfileFields(BuildContext context) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final bool? confirmed = await AppSheets.dialog<bool>(
    context,
    title: l10n.birthDateCountryImmutableTitle,
    message: l10n.birthDateCountryImmutableBody,
    primaryLabel: l10n.confirmAction,
    primaryValue: true,
    secondaryLabel: l10n.backLabel,
    secondaryValue: false,
  );
  return confirmed ?? false;
}

/// The small lock badge the read-only rows wear.
class LockedValueIcon extends StatelessWidget {
  const LockedValueIcon({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Icon(
      PhosphorIconsRegular.lockSimple,
      size: 15,
      color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
    );
  }
}
