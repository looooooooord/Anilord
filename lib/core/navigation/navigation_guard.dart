import 'dart:async';

import 'package:anilord/core/navigation/focus_policy.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Guards every push so one intent opens one screen.
///
/// A rapid double tap on a card, a poster or a popup action used to push the
/// same route twice and leave a duplicate under the back button. The guard
/// keeps the last push per location for [window] and drops the repeat.
abstract final class AppNavigation {
  static const Duration window = Duration(milliseconds: 500);

  static final Map<String, int> _lastPushMicros = <String, int>{};

  @visibleForTesting
  static void reset() => _lastPushMicros.clear();

  /// True when this location may be pushed now. Records the push when it says
  /// yes, so an immediate repeat says no.
  static bool allows(String location) {
    final int now = DateTime.now().microsecondsSinceEpoch;
    if (_lastPushMicros.length > 24) {
      _lastPushMicros.removeWhere(
        (String _, int at) => now - at > window.inMicroseconds * 4,
      );
    }
    final int? last = _lastPushMicros[location];
    if (last != null && now - last < window.inMicroseconds) return false;
    _lastPushMicros[location] = now;
    return true;
  }

  /// Pushes once, after dismissing the keyboard. The tap that navigates away
  /// from a search never leaves the keyboard on the new screen.
  static void pushOnce(BuildContext context, String location, {Object? extra}) {
    if (!allows(location)) return;
    AppFocusPolicy.dismissKeyboard();
    unawaited(context.push<void>(location, extra: extra));
  }
}
