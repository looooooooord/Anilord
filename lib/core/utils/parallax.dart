/// The hero backdrop's vertical translation: it trails the page at 30% of its
/// scroll, capped so the artwork never runs out of itself.
double parallaxShift(double offset, double height) =>
    -(offset * 0.3).clamp(0.0, height * 0.35);
