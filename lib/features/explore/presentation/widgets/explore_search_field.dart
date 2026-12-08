import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/motion.dart';

/// The Explore tab's search field: a filled pill with the magnifier, a clear
/// action while text exists, and the filter action carrying its count. While
/// it is empty and unfocused, the hint cycles through real titles.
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
    this.hints = const <String>[],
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

  /// Example titles, already filtered by the content gate.
  final List<String> hints;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isDark = theme.brightness == Brightness.dark;

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (BuildContext context, TextEditingValue value, Widget? child) {
        final bool hasText = value.text.trim().isNotEmpty;
        return ListenableBuilder(
          listenable: focusNode,
          builder: (BuildContext context, Widget? child) {
            final bool active = !focusNode.hasFocus && !hasText;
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
                  hintText: hints.isEmpty ? hint : null,
                  hint: hints.isEmpty
                      ? null
                      : RotatingHint(
                          hints: hints,
                          fallback: hint,
                          active: active,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: 0.8,
                            ),
                          ),
                        ),
                  hintStyle: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                  ),
                  prefixIcon: Icon(
                    PhosphorIconsRegular.magnifyingGlass,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                  ),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (hasText)
                        IconButton(
                          onPressed: onClear,
                          tooltip: clearTooltip,
                          icon: Icon(
                            PhosphorIconsRegular.xCircle,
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
      },
    );
  }
}

/// Cycles the empty field's hint through example titles every four seconds,
/// with a soft slide and fade. It pauses while the field is focused or has
/// text, and stays still under reduce-motion.
class RotatingHint extends StatefulWidget {
  const RotatingHint({
    required this.hints,
    required this.fallback,
    required this.active,
    this.style,
    super.key,
  });

  final List<String> hints;
  final String fallback;
  final bool active;
  final TextStyle? style;

  @override
  State<RotatingHint> createState() => _RotatingHintState();
}

class _RotatingHintState extends State<RotatingHint> {
  Timer? _timer;
  int _index = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The ticker mode is an inherited value: it can only be read once the
    // dependencies are ready, and it changes when the tab is hidden.
    _sync();
  }

  @override
  void didUpdateWidget(covariant RotatingHint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active ||
        oldWidget.hints.length != widget.hints.length) {
      _sync();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _sync() {
    _timer?.cancel();
    _timer = null;
    if (!widget.active ||
        widget.hints.length < 2 ||
        !TickerMode.valuesOf(context).enabled ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 4), (Timer _) {
      if (!mounted) return;
      setState(() => _index = (_index + 1) % widget.hints.length);
    });
  }

  @override
  Widget build(BuildContext context) {
    final String text = widget.hints.isEmpty
        ? widget.fallback
        : widget.hints[_index % widget.hints.length];
    final Duration duration = prefersReducedMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 300);
    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (Widget child, Animation<double> animation) =>
          FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.18),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
      child: Text(
        text,
        key: ValueKey<String>(text),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: widget.style,
      ),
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
            PhosphorIconsRegular.slidersHorizontal,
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
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xxs,
                ),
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
