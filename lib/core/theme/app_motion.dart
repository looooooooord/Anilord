import 'package:material_ui/material_ui.dart';
import 'package:motor/motor.dart';

import 'package:anilord/core/utils/motion.dart';

/// The app's motion, in three presets and nothing else.
///
/// [fast] answers a touch (a press, a selection), [standard] moves a whole
/// layer (a bar, a popup) and [gentle] settles something that should feel
/// physical with almost no rebound. Every preset collapses to no motion when
/// the system asks for reduced motion, so nothing anywhere has to remember to
/// check it.
abstract final class AppMotionTokens {
  /// A touch: quick enough to feel immediate.
  static const Motion fast = CurvedMotion(
    Duration(milliseconds: 160),
    Curves.easeOutCubic,
  );

  /// A moving layer: a bar sliding away, a popup appearing.
  static const Motion standard = CurvedMotion(
    Duration(milliseconds: 240),
    Curves.easeOutCubic,
  );

  /// A physical settle: softly, with no visible bounce.
  static const Motion gentle = SpringMotion(
    SpringDescription(mass: 1, stiffness: 520, damping: 40),
    snapToEnd: true,
  );

  /// [motion], or none when the device asks for reduced motion.
  static Motion respect(BuildContext context, Motion motion) =>
      prefersReducedMotion(context) ? const NoMotion() : motion;

  static Motion pressMotion(BuildContext context) => respect(context, fast);

  static Motion layerMotion(BuildContext context) => respect(context, standard);

  static Motion settleMotion(BuildContext context) => respect(context, gentle);
}
