import 'package:material_ui/material_ui.dart';

/// Shares how much of the floating dock is on screen with the layers that live
/// outside the shell, such as the toast overlay.
///
/// The dock itself is driven by [DockVisibilityMachine] and its animation in
/// `AppShell`, which publishes every step of the animation here. The value is
/// `1` when the dock is fully visible and `0` when it is hidden or the shell is
/// not the current page.
abstract final class DockPresence {
  static final ValueNotifier<double> visibility = ValueNotifier<double>(0);

  static void update({
    required double value,
    required bool shellCurrent,
  }) {
    final double next = shellCurrent ? value.clamp(0.0, 1.0) : 0;
    if (visibility.value == next) return;
    visibility.value = next;
  }

  @visibleForTesting
  static void reset() => visibility.value = 0;
}
