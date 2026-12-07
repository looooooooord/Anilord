import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/devices/data/device_repository.dart';
import 'package:anilord/features/devices/domain/device_record.dart';

final deviceRepositoryProvider = Provider<DeviceRepository>((ref) {
  return DeviceRepository(
    FirebaseFirestore.instance,
    ref.read(sharedPreferencesProvider),
  );
});

/// This install's device id, generated once and kept across accounts.
final myDeviceIdProvider = FutureProvider<String>((ref) {
  return ref.read(deviceRepositoryProvider).deviceId();
});

/// Every device on one account, live.
final devicesProvider =
    StreamProvider.autoDispose.family<List<DeviceRecord>, String>(
  (ref, String uid) => ref.watch(deviceRepositoryProvider).watchAll(uid),
);
