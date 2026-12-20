import 'package:anilord/core/theme/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

/// How many cards the active screen has selected.
///
/// The shell reads it to move the floating navigation bar out of the way while
/// a selection is running; the screen itself keeps the actual set, because the
/// selection belongs to that list and not to the app.
class SelectionModeController extends Notifier<int> {
  @override
  int build() => 0;

  void setCount(int count) => state = count < 0 ? 0 : count;

  void clear() => state = 0;
}

final selectionModeProvider = NotifierProvider<SelectionModeController, int>(
  SelectionModeController.new,
);

/// The soft check that marks a selected card. It scales and fades in with the
/// selection instead of appearing at once.
class SelectionMark extends StatelessWidget {
  const SelectionMark({required this.selected, super.key});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return AnimatedScale(
      scale: selected ? 1 : 0.9,
      duration: AppDurations.fast,
      curve: AppCurves.standard,
      child: AnimatedContainer(
        duration: AppDurations.fast,
        curve: AppCurves.standard,
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary
              : scheme.surface.withValues(alpha: 0.86),
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: 1.2,
          ),
        ),
        alignment: Alignment.center,
        child: AnimatedSwitcher(
          duration: AppDurations.fast,
          switchInCurve: AppCurves.standard,
          switchOutCurve: AppCurves.standard,
          child: selected
              ? Icon(
                  PhosphorIconsFill.check,
                  key: const ValueKey<bool>(true),
                  size: 14,
                  color: scheme.onPrimary,
                )
              : const SizedBox.shrink(key: ValueKey<bool>(false)),
        ),
      ),
    );
  }
}

/// Puts the check over a card without changing the card itself.
class SelectableCard extends StatelessWidget {
  const SelectableCard({
    required this.selecting,
    required this.selected,
    required this.child,
    super.key,
  });

  final bool selecting;
  final bool selected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!selecting) return child;
    return Stack(
      children: <Widget>[
        child,
        PositionedDirectional(
          top: AppSpacing.xxs,
          end: AppSpacing.xxs,
          child: IgnorePointer(child: SelectionMark(selected: selected)),
        ),
      ],
    );
  }
}
