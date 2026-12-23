import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/voice_search_button.dart';
import 'package:material_ui/material_ui.dart';

/// The Explore tab's search field: a filled pill with the magnifier, a clear
/// action while text exists, and the filter action carrying its count.
class ExploreSearchField extends StatelessWidget {
  const ExploreSearchField({
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.clearTooltip,
    required this.filtersTooltip,
    required this.activeFilters,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.onOpenFilters,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final String clearTooltip;
  final String filtersTooltip;
  final int activeFilters;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final VoidCallback onOpenFilters;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isDark = theme.brightness == Brightness.dark;

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (BuildContext context, TextEditingValue value, Widget? child) {
        final bool hasText = value.text.trim().isNotEmpty;

        return DecoratedBox(
          decoration: BoxDecoration(
            color: isDark
                ? scheme.surfaceContainerHighest.withValues(alpha: 0.6)
                : scheme.surfaceContainerHighest,
            borderRadius: AppRadii.pillShape,
          ),
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            textInputAction: TextInputAction.search,
            style: theme.textTheme.bodyMedium,
            cursorColor: scheme.primary,
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
              ),
              prefixIcon: Icon(
                AppIcons.magnifyingGlass,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  VoiceSearchButton(
                    controller: controller,
                    onText: onChanged,
                  ),
                  if (hasText)
                    IconButton(
                      onPressed: onClear,
                      tooltip: clearTooltip,
                      icon: Icon(
                        AppIcons.xCircle,
                        size: 20,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  _FilterAction(
                    tooltip: filtersTooltip,
                    count: activeFilters,
                    onPressed: onOpenFilters,
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                ],
              ),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 13),
            ),
          ),
        );
      },
    );
  }
}

class _FilterAction extends StatelessWidget {
  const _FilterAction({
    required this.tooltip,
    required this.count,
    required this.onPressed,
  });

  final String tooltip;
  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          onPressed: onPressed,
          tooltip: tooltip,
          icon: Icon(
            AppIcons.slidersHorizontal,
            size: 20,
            color: count > 0 ? scheme.primary : scheme.onSurfaceVariant,
          ),
        ),
        if (count > 0)
          PositionedDirectional(
            top: 6,
            end: 4,
            child: IgnorePointer(
              child: Container(
                constraints: const BoxConstraints(minWidth: 16),
                height: 16,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: AppRadii.pillShape,
                ),
                child: Text(
                  '$count',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onPrimary,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
