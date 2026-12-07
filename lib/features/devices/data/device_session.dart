import 'dart:async';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/features/devices/data/device_repository.dart';
import 'package:anilord/features/devices/domain/device_record.dart';

/// This device's own presence, while the app is inside the account.
///
/// It registers the device, keeps `lastActiveAt` fresh on a long resume, and
/// watches only its own document: a server-confirmed `revoked: true` ends the
/// session once.
class DeviceSession {
  DeviceSession({
    required this.repository,
    required this.uid,
    required this.onRevoked,
  });

  final DeviceRepository repository;
  final String uid;
  final VoidCallbackLike onRevoked;

  StreamSubscription<DeviceRecord?>? _sub;
  bool _fired = false;

  void start() {
    if (_sub != null) return;
    unawaited(_register());
    _sub = repository.watchOwn(uid).listen(
      (DeviceRecord? record) {
        if (record?.revoked == true) _fire();
      },
      onError: (Object error) {
        DiagnosticsLog.instance.error('devices', error);
      },
    );
  }

  Future<void> _register() async {
    try {
      await repository.register(uid);
    } on Object {
      // Registration is retried on the next resume; the list still loads.
    }
  }

  Future<void> resume() async {
    // A registration that failed (an offline launch, a refused write) is
    // retried here too, so the device always ends up on the account.
    try {
      await repository.register(uid);
    } on Object {
      // The cold-start check below still keeps a revoked device out.
    }
    final bool? revoked = await repository.ownRevokedOnServer(uid);
    if (revoked == true) _fire();
  }

  void _fire() {
    if (_fired) return;
    _fired = true;
    stop();
    DiagnosticsLog.instance.event('devices', 'this device was revoked');
    onRevoked();
  }

  void stop() {
    unawaited(_sub?.cancel());
    _sub = null;
  }
}

/// A tiny callback alias, so the domain file needs no Flutter import.
typedef VoidCallbackLike = void Function();
