import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/system/launcher_icon.dart';
import 'package:anilord/core/theme/theme_controller.dart';

void main() {
  test('an appearance asks for its own launcher icon', () {
    expect(launcherIconFor(AppThemeMode.system), LauncherIconMode.system);
    expect(launcherIconFor(AppThemeMode.light), LauncherIconMode.light);
    // AMOLED is a dark appearance: both use the logo on black.
    expect(launcherIconFor(AppThemeMode.dark), LauncherIconMode.dark);
  });

  test('a platform without the channel is not an error', () async {
    await syncLauncherIcon(LauncherIconMode.dark);
  });
}
