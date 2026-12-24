import 'dart:ui';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:flutter/animation.dart';
import 'package:material_ui/material_ui.dart';

/// One crossfade between two states of the same screen.
///
/// A skeleton, the content, an empty answer and an error are different heights.
/// Swapping them abruptly makes the page jump. This widget crossfades the two
/// children and animates the height at the same time, so the page settles
/// smoothly and never flashes an empty frame between them.
///
/// Give the state child a stable key (the state name) so the switch fades
/// instead of rebuilding the same widget in place.
class StateSwitcher extends StatelessWidget {
  const StateSwitcher({
    required this.child,
    this.duration = AppDurations.state,
    this.alignment = Alignment.topCenter,
    super.key,
  });

  final Widget child;
  final Duration duration;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final Duration effective = reduceMotion ? Duration.zero : duration;
    return AnimatedSize(
      duration: effective,
      curve: AppCurves.standard,
      alignment: alignment,
      child: AnimatedSwitcher(
        duration: effective,
        switchInCurve: const Interval(0.5, 1, curve: AppCurves.standard),
        switchOutCurve: const Interval(0, 0.5, curve: Curves.easeIn),
        layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
          alignment: alignment,
          clipBehavior: Clip.hardEdge,
          children: <Widget>[...previous, ?current],
        ),
        transitionBuilder: (Widget child, Animation<double> animation) =>
            FadeTransition(opacity: animation, child: child),
        child: child,
      ),
    );
  }
}
