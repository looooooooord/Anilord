import 'package:anilord/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// The one rule for the floating dock's visibility.
///
/// Several things used to move the dock: a scroll listener that listened to
/// every scrollable under the shell, the keyboard inset, selection mode, and a
/// hidden flag that nothing reset when a page was popped. The dock then stayed
/// gone after returning from a title, or jumped on a tiny scroll. This class
/// owns the decision instead, with one fixed priority:
///
/// 1. a forced context hides it (the keyboard, selection mode, a full-screen
///    page) — nothing else can show it meanwhile;
/// 2. otherwise only the active tab's own vertical scroll can hide it, and
///    only after a clear downward move; a clear upward move, the top of the
///    list, or content that cannot scroll brings it back;
/// 3. a tab change, a page change, the end of the keyboard, and an app resume
///    clear every scroll-made decision;
/// 4. a popup never reaches this class, so opening or closing one cannot
///    change the dock.
class DockVisibilityMachine extends ChangeNotifier {
  DockVisibilityMachine({
    this.threshold = AppMotion.navDockScrollThreshold,
    this.topZone = AppMotion.navDockTopZone,
  });

  /// Pixels of scroll in one direction before the dock reacts.
  final double threshold;

  /// While the list is this close to its start it always shows the dock.
  final double topZone;

  bool _scrollHidden = false;
  bool _keyboardOpen = false;
  bool _selectionActive = false;
  bool _fullScreen = false;
  double _accumulated = 0;

  /// True while any forced context is active.
  bool get forced => _keyboardOpen || _selectionActive || _fullScreen;

  /// True while the dock must stay out of the way.
  bool get hidden => forced || _scrollHidden;

  bool get scrollHidden => _scrollHidden;

  void keyboard(bool open) {
    if (open == _keyboardOpen) return;
    _keyboardOpen = open;
    if (!open) _resetScroll();
    notifyListeners();
  }

  void selection(bool active) {
    if (active == _selectionActive) return;
    _selectionActive = active;
    if (!active) _resetScroll();
    notifyListeners();
  }

  void fullScreenPage(bool active) {
    if (active == _fullScreen) return;
    _fullScreen = active;
    if (!active) _resetScroll();
    notifyListeners();
  }

  /// A tab change always brings the dock back.
  void tabChanged() {
    if (_scrollHidden || _accumulated != 0) {
      _resetScroll();
      notifyListeners();
      return;
    }
    _resetScroll();
  }

  /// Returning to the shell (a page was popped, the app resumed, or the branch
  /// location changed) also brings it back: the new page starts at its top.
  void returned() {
    if (_scrollHidden || _accumulated != 0) {
      _resetScroll();
      notifyListeners();
      return;
    }
    _resetScroll();
  }

  void resumed() => returned();

  /// One vertical scroll of the active tab.
  ///
  /// [canScroll] must be false when the content is shorter than the viewport
  /// or the list is already at an edge, where hiding would strand the person
  /// with no content to read.
  void scrolled({
    required double pixels,
    required double delta,
    required bool canScroll,
  }) {
    if (forced) return;
    if (!canScroll) {
      _setScrollHidden(false);
      _accumulated = 0;
      return;
    }
    if (pixels <= topZone) {
      _accumulated = 0;
      _setScrollHidden(false);
      return;
    }
    // A wheel notch or a tiny drag must not toggle the dock.
    if (delta.abs() < 1) return;
    if (delta.sign != _accumulated.sign) _accumulated = 0;
    _accumulated += delta;
    if (_accumulated > threshold) {
      _accumulated = 0;
      _setScrollHidden(true);
    } else if (_accumulated < -threshold) {
      _accumulated = 0;
      _setScrollHidden(false);
    }
  }

  void _resetScroll() {
    _accumulated = 0;
    _scrollHidden = false;
  }

  void _setScrollHidden(bool hidden) {
    if (hidden == _scrollHidden) return;
    _scrollHidden = hidden;
    notifyListeners();
  }

  @visibleForTesting
  double get accumulated => _accumulated;
}
