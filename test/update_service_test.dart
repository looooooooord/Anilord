import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/updates/update_service.dart';

void main() {
  test('a launch check asks the release channel again within 30 minutes', () {
    expect(kUpdateCheckInterval, const Duration(minutes: 30));
  });

  test('the manifest lives in the public releases repository', () {
    expect(
      kUpdateManifestUrl,
      'https://github.com/lo-oord/Anilord-Releases/releases/latest/download/update.json',
    );
    expect(
      kReleasesPageUrl,
      'https://github.com/lo-oord/Anilord-Releases/releases/latest',
    );
  });

  test('a check made a moment ago is skipped, not repeated', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      StorageKeys.updateCheckedAt: DateTime.now().millisecondsSinceEpoch,
    });

    final UpdateCheckResult result = await UpdateService.instance.check();

    expect(result.status, UpdateCheckStatus.skipped);
    expect(result.hasUpdate, isFalse);
  });
}
