import 'package:flutter/foundation.dart';

DateTime? _date(Object? value) {
  if (value is String) return DateTime.tryParse(value);
  if (value is DateTime) return value;
  try {
    final dynamic v = value;
    final Object? result = v?.toDate();
    if (result is DateTime) return result;
  } catch (_) {}
  if (value is Map) {
    final int? seconds = (value['seconds'] as num?)?.toInt();
    if (seconds != null) {
      return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    }
  }
  return null;
}

/// One device signed in to the account.
@immutable
class DeviceRecord {
  const DeviceRecord({
    required this.id,
    required this.name,
    required this.platform,
    required this.appVersion,
    required this.createdAt,
    required this.lastActiveAt,
    required this.revoked,
  });

  final String id;
  final String name;
  final String platform;
  final String appVersion;
  final DateTime? createdAt;
  final DateTime? lastActiveAt;
  final bool revoked;

  static DeviceRecord? fromDoc(String id, Map<String, Object?>? data) {
    if (data == null) return null;
    return DeviceRecord(
      id: id,
      name: (data['name'] as String?) ?? '',
      platform: (data['platform'] as String?) ?? 'android',
      appVersion: (data['appVersion'] as String?) ?? '',
      createdAt: _date(data['createdAt']),
      lastActiveAt: _date(data['lastActiveAt']),
      revoked: data['revoked'] == true,
    );
  }

  bool get isPhone =>
      platform == 'android' || platform == 'ios';
}
