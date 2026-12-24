import 'package:anilord/core/navigation/dock_visibility.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:flutter_test/flutter_test.dart';

/// A dock that never returns is the bug; a dock that hides on a tiny jitter is
/// the other one. These sequences pin both ends.
void main() {
  late DockVisibilityMachine dock;
  int notifications = 0;

  setUp(() {
    dock = DockVisibilityMachine();
    notifications = 0;
    dock.addListener(() => notifications++);
  });

  tearDown(() => dock.dispose());

  test('starts visible', () {
    expect(dock.hidden, isFalse);
    expect(dock.forced, isFalse);
  });

  test('a small downward move does not hide it', () {
    dock.scrolled(pixels: 200, delta: 4, canScroll: true);
    dock.scrolled(pixels: 204, delta: 4, canScroll: true);
    expect(dock.hidden, isFalse);
    expect(dock.accumulated, lessThan(AppMotion.navDockScrollThreshold));
  });

  test('a clear downward move hides it, an upward one returns it', () {
    dock.scrolled(
      pixels: 400,
      delta: AppMotion.navDockScrollThreshold + 2,
      canScroll: true,
    );
    expect(dock.hidden, isTrue);
    dock.scrolled(
      pixels: 380,
      delta: -(AppMotion.navDockScrollThreshold + 2),
      canScroll: true,
    );
    expect(dock.hidden, isFalse);
  });

  test('a direction change resets the accumulation', () {
    dock.scrolled(pixels: 300, delta: 20, canScroll: true);
    dock.scrolled(pixels: 310, delta: -10, canScroll: true);
    dock.scrolled(pixels: 330, delta: 20, canScroll: true);
    // 20 down, then a reversal, then 20 down: never the full threshold.
    expect(dock.hidden, isFalse);
  });

  test('content that cannot scroll always shows the dock', () {
    dock.scrolled(
      pixels: 400,
      delta: AppMotion.navDockScrollThreshold + 20,
      canScroll: true,
    );
    expect(dock.hidden, isTrue);
    dock.scrolled(pixels: 400, delta: 0, canScroll: false);
    expect(dock.hidden, isFalse);
  });

  test('the top of the list always shows the dock', () {
    dock.scrolled(
      pixels: 400,
      delta: AppMotion.navDockScrollThreshold + 20,
      canScroll: true,
    );
    expect(dock.hidden, isTrue);
    dock.scrolled(pixels: AppMotion.navDockTopZone, delta: -5, canScroll: true);
    expect(dock.hidden, isFalse);
  });

  test('a tab change restores a scroll-hidden dock', () {
    dock.scrolled(
      pixels: 900,
      delta: AppMotion.navDockScrollThreshold + 20,
      canScroll: true,
    );
    expect(dock.hidden, isTrue);
    dock.tabChanged();
    expect(dock.hidden, isFalse);
  });

  test('returning from a page restores it', () {
    dock.scrolled(
      pixels: 600,
      delta: AppMotion.navDockScrollThreshold + 20,
      canScroll: true,
    );
    expect(dock.hidden, isTrue);
    dock.returned();
    expect(dock.hidden, isFalse);
  });

  test('the keyboard forces it out and its close restores it', () {
    dock.keyboard(true);
    expect(dock.hidden, isTrue);
    // Scrolling while the keyboard is up cannot change the scroll decision.
    dock.scrolled(pixels: 500, delta: 100, canScroll: true);
    dock.keyboard(false);
    expect(dock.hidden, isFalse);
    expect(dock.scrollHidden, isFalse);
  });

  test('selection mode forces it out and its end restores it', () {
    dock.selection(true);
    expect(dock.hidden, isTrue);
    dock.selection(false);
    expect(dock.hidden, isFalse);
  });

  test('a full-screen page wins over a scroll decision', () {
    dock.fullScreenPage(true);
    dock.scrolled(pixels: 500, delta: 100, canScroll: true);
    expect(dock.hidden, isTrue);
    dock.fullScreenPage(false);
    expect(dock.hidden, isFalse);
  });

  test('an unchanged state notifies no listener', () {
    dock.scrolled(pixels: 10, delta: 0, canScroll: true);
    dock.keyboard(false);
    dock.selection(false);
    dock.tabChanged();
    expect(notifications, 0);
    dock.keyboard(true);
    expect(notifications, 1);
  });

  test('resume restores the dock', () {
    dock.scrolled(
      pixels: 500,
      delta: AppMotion.navDockScrollThreshold + 20,
      canScroll: true,
    );
    expect(dock.hidden, isTrue);
    dock.resumed();
    expect(dock.hidden, isFalse);
  });
}
