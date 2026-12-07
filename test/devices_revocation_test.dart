import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/features/devices/data/device_repository.dart';
import 'package:anilord/features/devices/data/device_session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeFirebaseFirestore firestore;
  late DeviceRepository repository;
  late SharedPreferences preferences;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    preferences = await SharedPreferences.getInstance();
    firestore = FakeFirebaseFirestore();
    repository = DeviceRepository(
      firestore,
      preferences,
      deviceNameOverride: 'Test phone',
      appVersionOverride: '0.1.0',
      platformOverride: 'android',
    );
  });

  test('a revoked document ends the open session once', () async {
    int revoked = 0;
    final DeviceSession session = DeviceSession(
      repository: repository,
      uid: 'u1',
      onRevoked: () => revoked++,
    );
    session.start();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final String id = await repository.deviceId();

    await firestore
        .collection('users/u1/devices')
        .doc(id)
        .update(<String, Object?>{'revoked': true});
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(revoked, 1);
    // The subscription stopped itself; a repeated event cannot fire twice.
    session.stop();
    expect(revoked, 1);
  });

  test('a resume registers a device whose document never landed', () async {
    final DeviceSession session = DeviceSession(
      repository: repository,
      uid: 'u1',
      onRevoked: () {},
    );
    final String id = await repository.deviceId();
    expect(
      (await firestore.collection('users/u1/devices').doc(id).get()).exists,
      isFalse,
    );

    await session.resume();

    final doc = await firestore.collection('users/u1/devices').doc(id).get();
    expect(doc.exists, isTrue);
    expect(doc.data()?['name'], 'Test phone');
  });

  test('the cold-start check sees a revoked device from the server', () async {
    final String id = await repository.deviceId();
    await firestore.collection('users/u1/devices').doc(id).set(
      <String, Object?>{
        'name': 'Old phone',
        'platform': 'android',
        'appVersion': '0.1.0',
        'createdAt': DateTime(2026, 1, 1),
        'lastActiveAt': DateTime(2026, 1, 2),
        'revoked': true,
      },
    );

    expect(await repository.ownRevokedOnServer('u1'), isTrue);
    expect(await repository.ownRevokedOnServer('u2'), isFalse);
  });
}
