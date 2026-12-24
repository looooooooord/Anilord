import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The app's one focus policy.
///
/// A text field only keeps the keyboard while the person is using it. Every
/// navigation (tab change, page push or pop, popup, app to background) calls
/// [dismissKeyboard], so a field that is still mounted inside a kept-alive tab
/// can never leave the platform text input attached to a screen the person
/// has already left.
abstract final class AppFocusPolicy {
  /// Drops the primary focus and hides the platform keyboard.
  ///
  /// The focus is released to its enclosing scope, so the route or the tab
  /// that comes back does not restore it and the keyboard stays closed.
  static void dismissKeyboard() {
    final FocusNode? focus = FocusManager.instance.primaryFocus;
    if (focus != null && focus.hasFocus) {
      focus.unfocus(disposition: UnfocusDisposition.scope);
    }
    // Safety net: a text input connection can outlive the focus node (for
    // example while a sheet is closing). Asking the platform to hide it is
    // harmless when no keyboard is up.
    try {
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    } on Object {
      // No text input channel on this surface (tests, desktop).
    }
  }
}

/// Marks a route as one of the app's popups.
///
/// The sheet route is built on a page route base class, so its type alone does
/// not say it is a popup. Implementing this marker lets the focus policy and
/// the popup registry tell a popup from a page.
abstract interface class AppPopupRouteMarker {}

/// A [NavigatorObserver] that applies the focus policy on every route change
/// and keeps popups from outliving the screen that opened them.
///
/// It is registered on the router, so it sees the root navigator (pages and
/// every floating sheet) and each tab navigator.
class AppRouteObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    AppFocusPolicy.dismissKeyboard();
    if (isPopupRoute(route)) {
      AppPopups.track(route);
      return;
    }
    // A page is opening above whatever is on screen. Any popup still open
    // belongs to the screen that is being left, so it closes instead of
    // floating over the new page. The removal waits for the end of the frame:
    // a navigator must not lose a route in the middle of a push.
    WidgetsBinding.instance.addPostFrameCallback((_) => AppPopups.closeAll());
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    AppPopups.untrack(route);
    AppFocusPolicy.dismissKeyboard();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    AppPopups.untrack(route);
    AppFocusPolicy.dismissKeyboard();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) AppPopups.untrack(oldRoute);
    if (newRoute != null && isPopupRoute(newRoute)) {
      AppPopups.track(newRoute);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => AppPopups.closeAll());
    }
    AppFocusPolicy.dismissKeyboard();
  }
}

/// True when the route is one of the app's popups, whatever base class it
/// uses: the floating sheet, a centred dialog or a menu.
bool isPopupRoute(Route<dynamic> route) =>
    route is AppPopupRouteMarker || route is PopupRoute<dynamic>;

/// The popups currently open, in opening order.
///
/// The observer tracks every [PopupRoute] it sees, so one screen can close the
/// popups that belong to it without touching a page: a tab change or a
/// redirect does not leave a sheet over the wrong screen.
abstract final class AppPopups {
  static final List<Route<dynamic>> _open = <Route<dynamic>>[];

  @visibleForTesting
  static List<Route<dynamic>> get open =>
      List<Route<dynamic>>.unmodifiable(_open);

  static bool get hasOpen =>
      _open.any((Route<dynamic> route) => route.isActive);

  static void track(Route<dynamic> route) {
    if (!_open.contains(route)) _open.add(route);
  }

  static void untrack(Route<dynamic> route) {
    _open.remove(route);
  }

  /// Removes every open popup without touching the page below it.
  static void closeAll() {
    if (_open.isEmpty) return;
    for (final Route<dynamic> route in List<Route<dynamic>>.of(_open)) {
      if (route.isActive) route.navigator?.removeRoute(route);
    }
    _open.clear();
  }

  @visibleForTesting
  static void reset() => _open.clear();
}

/// One tab's focus domain: its own scope, removed from the focus tree while the
/// tab is hidden.
///
/// A tab that stays mounted but is not on screen can then neither keep nor
/// request the primary focus, so a search field left in it cannot hold the
/// keyboard while another tab is being used.
class TabFocusScope extends StatelessWidget {
  const TabFocusScope({required this.active, required this.child, super.key});

  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ExcludeFocus(
      excluding: !active,
      child: FocusScope(canRequestFocus: active, child: child),
    );
  }
}

/// Dismisses the keyboard when the person taps non-interactive space.
///
/// The tap is translucent and only wins when no button or list row handles it,
/// so scrolling, taps on cards and taps on controls keep working.
class KeyboardDismissOnTap extends StatelessWidget {
  const KeyboardDismissOnTap({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: AppFocusPolicy.dismissKeyboard,
      child: child,
    );
  }
}

/// Keeps the keyboard policy tied to the app lifecycle: a backgrounded app
/// never keeps a text input session, and the field is not focused again when
/// the app returns.
class AppFocusLifecycle extends StatefulWidget {
  const AppFocusLifecycle({required this.child, super.key});

  final Widget child;

  @override
  State<AppFocusLifecycle> createState() => _AppFocusLifecycleState();
}

class _AppFocusLifecycleState extends State<AppFocusLifecycle>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    AppFocusPolicy.dismissKeyboard();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
