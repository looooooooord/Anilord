import 'package:material_ui/material_ui.dart';

/// The warm amber the night filter lays over the picture. It is painted above
/// the video and below the controls — never a colour filter, never a save
/// layer — so it costs one plain rectangle.
const Color nightFilterWarm = Color(0xFFFFB74D);

/// The strongest the filter may go: a light wash, never a heavy tint.
const double nightFilterMaxAlpha = 0.28;

/// The alpha of the overlay for a strength of 0–100.
double nightFilterAlpha(int strength) {
  final int clamped = strength.clamp(0, 100);
  return (clamped / 100) * nightFilterMaxAlpha;
}

/// The overlay colour for a strength of 0–100; fully transparent at 0.
Color nightFilterColor(int strength) =>
    nightFilterWarm.withValues(alpha: nightFilterAlpha(strength));
