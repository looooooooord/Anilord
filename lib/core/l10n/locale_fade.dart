import 'dart:async';

import 'package:anilord/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Runs the soft language switch and owns which locale is on screen.
///
/// The old effect captured the screen into an image, so the app froze while
/// touches still worked. This controller fades the live tree instead: quickly
/// out, swap the locale, then back in. Nothing is snapshotted, no key changes,
/// and the widget tree — scroll offsets, text field contents, the selected tab
/// and the navigation stack — stays the same instance. A second switch while
/// one is running cancels it and starts from the current opacity.
class LocaleFadeController {
  LocaleFadeController({
    required TickerProvider vsync,
    required Locale initial,
    required this.onApply,
  }) : applied = initial,
       animation = AnimationController(
         vsync: vsync,
         duration: AppDurations.localeIn,
         value: 1,
       );

  /// Drives the content opacity: 1 fully visible, 0 fully faded out.
  final AnimationController animation;

  /// The locale the tree is currently built for.
  Locale applied;

  /// Called when the new locale must be built.
  final VoidCallback onApply;
  int _token = 0;
  bool _disposed = false;

  /// True while a switch is in progress (visible for tests).
  bool get switching => animation.isAnimating;

  Future<void> switchTo(Locale next, {bool reduceMotion = false}) async {
    if (next == applied) return;
    final int token = ++_token;
    if (reduceMotion) {
      applied = next;
      animation.value = 1;
      onApply();
      return;
    }
    animation.duration = AppDurations.localeOut;
    try {
      await animation.reverse();
    } on TickerCanceled {
      return;
    }
    if (_disposed || token != _token) return;
    applied = next;
    onApply();
    // One frame with the new direction at the old opacity: the layout is
    // measured before it fades back in, so nothing jumps or clips.
    await WidgetsBinding.instance.endOfFrame;
    if (_disposed || token != _token) return;
    animation.duration = AppDurations.localeIn;
    try {
      await animation.forward();
    } on TickerCanceled {
      // A newer switch owns the animation now.
    }
  }

  void dispose() {
    _disposed = true;
    animation.dispose();
  }
}
