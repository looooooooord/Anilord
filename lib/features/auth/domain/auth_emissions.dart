/// Sequences the async handlers behind token-change events.
///
/// Every token event starts a new generation. A handler may emit only while
/// its generation is still the latest, so a slower older handler can never
/// overwrite the result of a newer one.
class AuthEmissionGate {
  int _generation = 0;

  int begin() => ++_generation;

  bool isCurrent(int generation) => generation == _generation;

  /// Drops every in-flight handler (listener cancelled or disposed).
  void invalidate() => _generation++;
}
