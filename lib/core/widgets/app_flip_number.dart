import 'package:animated_flip_counter/animated_flip_counter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/theme/app_text_styles.dart';

/// A number that flips to its new value when it changes: statistics, a
/// download's percentage, an unread count.
///
/// The flip widget draws Latin digits, so the Arabic-Indic digits option keeps
/// a plain value in the chosen glyphs instead of a wrong one. Digits always
/// read left to right inside the interface's direction, and the figures are
/// tabular, so a value that changes never widens its row.
class AppFlipNumber extends ConsumerWidget {
  const AppFlipNumber({
    required this.value,
    this.fractionDigits = 0,
    this.suffix,
    this.style,
    this.duration = const Duration(milliseconds: 380),
    super.key,
  });

  final num value;
  final int fractionDigits;
  final String? suffix;
  final TextStyle? style;
  final Duration duration;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppNumbers numbers = ref.watch(appNumbersProvider);
    final TextStyle resolved = AppTextStyles.numeric(style);
    if (numbers.digits != AppDigits.western) {
      final String text = fractionDigits == 0
          ? numbers.integer(value)
          : numbers.decimal(value, fractionDigits: fractionDigits);
      return Text(
        '$text${suffix ?? ''}',
        style: resolved,
        maxLines: 1,
        textDirection: Directionality.of(context),
      );
    }
    return Directionality(
      textDirection: TextDirection.ltr,
      child: AnimatedFlipCounter(
        value: value,
        duration: duration,
        fractionDigits: fractionDigits,
        suffix: suffix,
        textStyle: resolved,
      ),
    );
  }
}
