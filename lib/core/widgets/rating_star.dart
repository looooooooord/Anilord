import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/theme/app_palette.dart';
import 'package:anilord/core/theme/app_text_styles.dart';
import 'package:anilord/core/theme/app_tokens.dart';

/// A 0–10 rating: an outline star with a filled star clipped to the fraction,
/// then the value to one decimal — through [AppNumbers], in tabular figures.
class RatingStar extends ConsumerWidget {
  const RatingStar({
    required this.rating,
    this.size = 14,
    this.showValue = true,
    this.valueStyle,
    this.color,
    super.key,
  });

  /// The rating, on a 0–10 scale. Values from a 5-point source must be
  /// normalized before they reach this widget.
  final double? rating;
  final double size;
  final bool showValue;
  final TextStyle? valueStyle;

  /// Defaults to the palette's rating gold, the same in every mode.
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final double? value = rating;
    if (value == null) return const SizedBox.shrink();
    final double fraction = (value / 10).clamp(0.0, 1.0);
    final AppNumbers numbers = ref.watch(appNumbersProvider);
    final Color star = color ?? context.palette.ratingGold;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _PartialStar(fraction: fraction, size: size, color: star),
        if (showValue) ...<Widget>[
          const SizedBox(width: 3),
          Text(
            numbers.decimal(value),
            style: AppTextStyles.numeric(
              valueStyle ??
                  Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Two stacked glyphs and a clip: no shader, no save layer.
class _PartialStar extends StatelessWidget {
  const _PartialStar({
    required this.fraction,
    required this.size,
    required this.color,
  });

  final double fraction;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Icon(
            PhosphorIconsRegular.star,
            size: size,
            color: color.withValues(alpha: 0.55),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: fraction,
            child: ClipRect(
              child: Icon(
                PhosphorIconsFill.star,
                size: size,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact counts: exact under a thousand, `1.2K` / `3.4M` (or «1.2 ألف»)
/// above it, in the chosen digits.
class AppCountText extends ConsumerWidget {
  const AppCountText({required this.value, this.style, super.key});

  final num value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppNumbers numbers = ref.watch(appNumbersProvider);
    return Text(
      numbers.count(value),
      style: AppTextStyles.numeric(style),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// A small pill marking something just released.
class AppBadgePill extends StatelessWidget {
  const AppBadgePill({
    required this.label,
    required this.foreground,
    required this.background,
    this.style,
    super.key,
  });

  final String label;
  final Color foreground;
  final Color background;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadii.pillShape,
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: (style ?? Theme.of(context).textTheme.labelSmall)?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
