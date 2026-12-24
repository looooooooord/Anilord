import 'package:anilord/core/system/launcher_icon.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Changing a launcher alias under a running app is what closed it. These
/// cases pin every scheduling rule: nothing while resumed, one call on pause,
/// nothing when the variant did not change, and the latest request wins.
class _FakeLauncher implements LauncherIconPlatform {
  final List<bool> calls = <bool>[];

  @override
  Future<void> apply({required bool dark}) async => calls.add(dark);
}

void main() {
  late _FakeLauncher platform;
  late LauncherIconScheduler scheduler;

  setUp(() {
    platform = _FakeLauncher();
    scheduler = LauncherIconScheduler(
      platform: platform,
      debounce: const Duration(milliseconds: 500),
    );
  });

  tearDown(() => scheduler.dispose());

  testWidgets('a theme change while resumed never touches the icon', (
    WidgetTester tester,
  ) async {
    scheduler.request(dark: true);
    await tester.pump(const Duration(seconds: 2));
    expect(platform.calls, isEmpty);
    expect(scheduler.pending, isTrue);
  });

  testWidgets('one call after the app pauses, for the newest variant', (
    WidgetTester tester,
  ) async {
    scheduler.request(dark: true);
    scheduler.request(dark: false);
    scheduler.request(dark: true);
    scheduler.lifecycle(AppLifecycleState.paused);
    await tester.pump(const Duration(milliseconds: 100));
    expect(platform.calls, isEmpty);
    await tester.pump(const Duration(milliseconds: 500));
    expect(platform.calls, <bool>[true]);
    expect(scheduler.pending, isNull);
  });

  testWidgets('no second call when the variant did not change', (
    WidgetTester tester,
  ) async {
    scheduler.request(dark: true);
    scheduler.lifecycle(AppLifecycleState.paused);
    await tester.pump(const Duration(milliseconds: 600));
    expect(platform.calls, <bool>[true]);

    scheduler.lifecycle(AppLifecycleState.resumed);
    scheduler.lifecycle(AppLifecycleState.paused);
    await tester.pump(const Duration(milliseconds: 600));
    expect(platform.calls, <bool>[true]);
  });

  testWidgets('a resume before the debounce cancels the change', (
    WidgetTester tester,
  ) async {
    scheduler.request(dark: true);
    scheduler.lifecycle(AppLifecycleState.inactive);
    scheduler.lifecycle(AppLifecycleState.paused);
    await tester.pump(const Duration(milliseconds: 200));
    scheduler.lifecycle(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    expect(platform.calls, isEmpty);
    expect(scheduler.resumed, isTrue);
  });

  testWidgets('a blocked flow keeps the current icon', (
    WidgetTester tester,
  ) async {
    scheduler.blocked(true);
    scheduler.request(dark: true);
    scheduler.lifecycle(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 1));
    expect(platform.calls, isEmpty);

    scheduler.blocked(false);
    scheduler.request(dark: false);
    scheduler.lifecycle(AppLifecycleState.paused);
    await tester.pump(const Duration(milliseconds: 600));
    expect(platform.calls, <bool>[false]);
  });

  testWidgets('a request made while already in the background is applied', (
    WidgetTester tester,
  ) async {
    scheduler.lifecycle(AppLifecycleState.paused);
    scheduler.request(dark: true);
    await tester.pump(const Duration(milliseconds: 600));
    expect(platform.calls, <bool>[true]);
  });
}
