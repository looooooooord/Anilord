import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/features/devices/domain/device_record.dart';

/// The account's devices, kept as `users/{uid}/devices/{deviceId}`.
///
/// The id is generated once per install and never changes with an account, so
/// the same phone keeps one identity across sign-outs; signing in after a
/// revoke replaces the revoked document with a fresh one.
class DeviceRepository {
  DeviceRepository(
    this._firestore,
    this._preferences, {
    @visibleForTesting this.deviceNameOverride,
    @visibleForTesting this.appVersionOverride,
    @visibleForTesting this.platformOverride,
  });

  static const String _idKey = 'device.id';
  static const String _touchKey = 'device.lastTouch';
  static const Duration _touchInterval = Duration(hours: 6);

  final FirebaseFirestore _firestore;
  final SharedPreferences _preferences;
  final String? deviceNameOverride;
  final String? appVersionOverride;
  final String? platformOverride;

  String? _deviceId;

  /// A stable identity for this physical device.
  ///
  /// The id used to be a UUID kept only in the preferences. Android's auto
  /// backup restores those preferences on a new phone, so two phones ended up
  /// sharing one id and the second overwrote the first's device document —
  /// the list then showed one entry, and each phone looked like the other.
  /// The platform's own installation id (ANDROID_ID / identifierForVendor)
  /// belongs to the hardware, so it is used whenever it is available.
  Future<String?> _hardwareId() async {
    try {
      final DeviceInfoPlugin info = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final AndroidDeviceInfo android = await info.androidInfo;
        final String id = android.id;
        if (id.isNotEmpty) return 'android-$id';
      } else if (Platform.isIOS) {
        final IosDeviceInfo ios = await info.iosInfo;
        final String? id = ios.identifierForVendor;
        if (id != null && id.isNotEmpty) return 'ios-$id';
      }
    } on Object catch (error) {
      DiagnosticsLog.instance.error('devices', error);
    }
    return null;
  }

  Future<String> deviceId() async {
    final String? cached = _deviceId;
    if (cached != null) return cached;
    final String? hardware = await _hardwareId();
    if (hardware != null) {
      await _preferences.setString(_idKey, hardware);
      _deviceId = hardware;
      return hardware;
    }
    final String? stored = _preferences.getString(_idKey);
    if (stored != null && stored.isNotEmpty) {
      _deviceId = stored;
      return stored;
    }
    final String created = const Uuid().v4();
    await _preferences.setString(_idKey, created);
    _deviceId = created;
    return created;
  }

  /// A readable name and version, from the platform when available.
  Future<(String, String)> _describe() async {
    String name = deviceNameOverride ?? 'Android';
    if (deviceNameOverride == null) {
      try {
        final DeviceInfoPlugin info = DeviceInfoPlugin();
        if (Platform.isAndroid) {
          final AndroidDeviceInfo android = await info.androidInfo;
          name = '${android.manufacturer} ${android.model}'.trim();
        } else if (Platform.isIOS) {
          final IosDeviceInfo ios = await info.iosInfo;
          name = ios.name.isNotEmpty ? ios.name : ios.utsname.machine;
        } else if (Platform.isWindows) {
          final WindowsDeviceInfo windows = await info.windowsInfo;
          name = windows.computerName;
        } else if (Platform.isMacOS) {
          final MacOsDeviceInfo mac = await info.macOsInfo;
          name = mac.computerName;
        } else if (Platform.isLinux) {
          final LinuxDeviceInfo linux = await info.linuxInfo;
          name = linux.prettyName;
        }
      } on Object catch (error) {
        DiagnosticsLog.instance.error('devices', error);
      }
    }
    String version = appVersionOverride ?? '';
    if (version.isEmpty) {
      try {
        final PackageInfo package = await PackageInfo.fromPlatform();
        version = package.version;
      } on Object catch (error) {
        DiagnosticsLog.instance.error('devices', error);
      }
    }
    return (name.isEmpty ? 'Device' : name, version.isEmpty ? '0.0.0' : version);
  }

  Future<DeviceRecord> register(String uid) async {
    // The legacy id a restored backup may have carried; its document is
    // removed once this phone registers under its real hardware id.
    final String? previous = _preferences.getString(_idKey);
    final String id = await deviceId();
    final (String name, String appVersion) = await _describe();
    final String platform = platformOverride ?? Platform.operatingSystem;
    final DocumentReference<Map<String, dynamic>> ref =
        _firestore.collection('users/$uid/devices').doc(id);
    try {
      final Map<String, Object?> live = <String, Object?>{
        'name': name,
        'platform': platform,
        'appVersion': appVersion,
        'lastActiveAt': FieldValue.serverTimestamp(),
        'revoked': false,
      };
      final Map<String, Object?> fresh = <String, Object?>{
        ...live,
        'createdAt': FieldValue.serverTimestamp(),
      };
      // The server read only tells us whether the document is already there.
      // When it cannot be reached the write below still registers the device
      // instead of leaving this account with an empty devices list.
      DocumentSnapshot<Map<String, dynamic>>? existing;
      try {
        existing = await ref.get(const GetOptions(source: Source.server));
      } on Object catch (error) {
        DiagnosticsLog.instance.error('devices', error);
      }
      if (existing != null &&
          existing.exists &&
          existing.data()?['revoked'] != true) {
        try {
          await ref.set(live, SetOptions(merge: true));
        } on Object catch (error) {
          // A document written by an older build can refuse the merge (an
          // immutable field differs, e.g. after an app update). Replacing it
          // is allowed for the owner and keeps the phone in the list.
          DiagnosticsLog.instance.error('devices', error);
          await ref.delete();
          await ref.set(fresh);
        }
      } else {
        // A revoked device that signs in again starts with a fresh document.
        if (existing?.exists == true) {
          try {
            await ref.delete();
          } on Object {
            // The create below still reports the real failure.
          }
        }
        try {
          await ref.set(fresh);
        } on Object catch (error) {
          // The document existed after all (the read was offline): createdAt is
          // immutable, so it is merged instead of created again.
          DiagnosticsLog.instance.error('devices', error);
          // The reason travels to the caller instead of being swallowed: an
          // empty devices list with no message was impossible to diagnose.
          await ref.set(live, SetOptions(merge: true));
        }
      }
      if (previous != null && previous != id && previous.length >= 8) {
        try {
          await _firestore
              .collection('users/$uid/devices')
              .doc(previous)
              .delete();
        } on Object {
          // A ghost left behind is harmless; the new document is the one the
          // list and the revocation checks read.
        }
      }
      await _preferences.setString(
        '$_touchKey.$uid',
        DateTime.now().toIso8601String(),
      );
      return DeviceRecord(
        id: id,
        name: name,
        platform: platform,
        appVersion: appVersion,
        createdAt: DateTime.now(),
        lastActiveAt: DateTime.now(),
        revoked: false,
      );
    } on Object catch (error) {
      DiagnosticsLog.instance.error('devices', error);
      rethrow;
    }
  }

  /// Keeps `lastActiveAt` fresh without spending quota: at most once per six
  /// hours, unless [force] (a long resume) asks.
  Future<void> touch(String uid, {bool force = false}) async {
    final String? last = _preferences.getString('$_touchKey.$uid');
    final DateTime? at = last == null ? null : DateTime.tryParse(last);
    if (!force &&
        at != null &&
        DateTime.now().difference(at) < _touchInterval) {
      return;
    }
    try {
      final String id = await deviceId();
      await _firestore.collection('users/$uid/devices').doc(id).update(
        <String, Object?>{'lastActiveAt': FieldValue.serverTimestamp()},
      );
      await _preferences.setString(
        '$_touchKey.$uid',
        DateTime.now().toIso8601String(),
      );
    } on Object catch (error) {
      DiagnosticsLog.instance.error('devices', error);
    }
  }

  Stream<DeviceRecord?> watchOwn(String uid) async* {
    final String id = await deviceId();
    yield* _firestore
        .collection('users/$uid/devices')
        .doc(id)
        .snapshots()
        .map(
          (DocumentSnapshot<Map<String, dynamic>> snap) =>
              DeviceRecord.fromDoc(id, snap.data()),
        );
  }

  Stream<List<DeviceRecord>> watchAll(String uid) {
    return _firestore
        .collection('users/$uid/devices')
        .snapshots()
        .map(
          (QuerySnapshot<Map<String, dynamic>> snap) => snap.docs
              .map(
                (QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
                    DeviceRecord.fromDoc(doc.id, doc.data()),
              )
              .whereType<DeviceRecord>()
              .toList(growable: false),
        );
  }

  Future<void> revoke(String uid, String deviceId) async {
    await _firestore
        .collection('users/$uid/devices')
        .doc(deviceId)
        .update(<String, Object?>{'revoked': true});
  }

  Future<void> revokeAllOthers(String uid) async {
    final String mine = await deviceId();
    final QuerySnapshot<Map<String, dynamic>> snap =
        await _firestore.collection('users/$uid/devices').get();
    final WriteBatch batch = _firestore.batch();
    int changes = 0;
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
      if (doc.id == mine || doc.data()['revoked'] == true) continue;
      batch.update(doc.reference, <String, Object?>{'revoked': true});
      changes++;
    }
    if (changes > 0) await batch.commit();
  }

  /// The cold-start check: is this device revoked on the server right now?
  ///
  /// `null` means the server could not be asked, which never ends a session.
  Future<bool?> ownRevokedOnServer(String uid) async {
    final String id = await deviceId();
    try {
      final DocumentSnapshot<Map<String, dynamic>> snap =
          await _firestore
              .collection('users/$uid/devices')
              .doc(id)
              .get(const GetOptions(source: Source.server))
              .timeout(const Duration(seconds: 5));
      if (!snap.exists) return false;
      return snap.data()?['revoked'] == true;
    } on Object catch (error) {
      DiagnosticsLog.instance.error('devices', error);
      return null;
    }
  }
}
