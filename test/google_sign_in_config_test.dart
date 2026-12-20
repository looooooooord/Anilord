import 'dart:convert';
import 'dart:io';

import 'package:anilord/features/auth/domain/google_client_id.dart';
import 'package:flutter_test/flutter_test.dart';

/// Guards the Google Sign-In configuration: the app talks to the same Firebase
/// project as the checked-in google-services.json, the Android OAuth client is
/// there for this package, and the server client id is the web client of that
/// project. A drift between any of them makes Google sign-in fail at runtime
/// with a configuration error.
void main() {
  late Map<String, dynamic> services;

  setUpAll(() {
    final File file = File('android/app/google-services.json');
    expect(
      file.existsSync(),
      isTrue,
      reason: 'google-services.json is missing',
    );
    services = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  });

  List<Map<String, dynamic>> oauthClients() {
    final List<Map<String, dynamic>> all = <Map<String, dynamic>>[];
    for (final Object? client in services['client'] as List<dynamic>) {
      final Map<String, dynamic> entry = client! as Map<String, dynamic>;
      for (final Object? oauth
          in entry['oauth_client'] as List<dynamic>? ?? const <dynamic>[]) {
        all.add(oauth! as Map<String, dynamic>);
      }
    }
    return all;
  }

  test('the Android OAuth client is registered for this package', () {
    final List<Map<String, dynamic>> android = oauthClients()
        .where((Map<String, dynamic> c) => c['client_type'] == 1)
        .toList();
    expect(android, isNotEmpty, reason: 'no android oauth_client (type 1)');
    final Map<String, dynamic> match = android.firstWhere(
      (Map<String, dynamic> c) =>
          (c['android_info'] as Map<String, dynamic>?)?['package_name'] ==
          kAndroidPackageName,
      orElse: () =>
          throw StateError('no android oauth_client for $kAndroidPackageName'),
    );
    final String hash =
        ((match['android_info'] as Map<String, dynamic>)['certificate_hash']
            as String? ??
        '');
    expect(
      hash.replaceAll(':', '').toLowerCase(),
      matches(RegExp(r'^[0-9a-f]{40}$')),
      reason: 'the android client needs the SHA-1 of the signing certificate',
    );
  });

  test('the web client exists and is the one used as serverClientId', () {
    final List<String> web = oauthClients()
        .where((Map<String, dynamic> c) => c['client_type'] == 3)
        .map((Map<String, dynamic> c) => c['client_id'] as String)
        .toList();
    expect(web, isNotEmpty, reason: 'no web oauth_client (type 3)');
    expect(
      web,
      contains(kGoogleServerClientId),
      reason: 'kGoogleServerClientId must be the web client of this project',
    );
  });

  test('the package name matches the Android application id', () {
    final String gradle = File('android/app/build.gradle.kts')
        .readAsStringSync();
    expect(gradle, contains('applicationId = "$kAndroidPackageName"'));
  });
}
