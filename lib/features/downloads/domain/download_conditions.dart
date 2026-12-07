import 'package:flutter/foundation.dart';

import 'package:anilord/features/downloads/domain/download_item.dart';

/// Why a download may not run right now. Every reason maps to a waiting state
/// the interface shows, and all of them are temporary: the scheduler re-checks
/// the moment a condition changes instead of failing the episode.
enum DownloadGate {
  none,
  offline,
  wifiOnly,
  chargingOnly,
  lowBattery,
  storage;

  bool get isBlocked => this != DownloadGate.none;

  DownloadStatus? get waitingStatus => switch (this) {
    DownloadGate.none => null,
    DownloadGate.offline => DownloadStatus.waitingForNetwork,
    DownloadGate.wifiOnly => DownloadStatus.waitingForWifi,
    DownloadGate.chargingOnly => DownloadStatus.waitingForCharging,
    DownloadGate.lowBattery => DownloadStatus.waitingForBattery,
    DownloadGate.storage => DownloadStatus.waitingForStorage,
  };
}

/// Everything the scheduler needs to know about the device, captured as one
/// value so a test can move the network, the charger and the disk at will.
@immutable
class DownloadConditions {
  const DownloadConditions({
    this.online = true,
    this.onWifi = true,
    this.wifiOnly = true,
    this.chargingOnly = false,
    this.charging = false,
    this.batteryPercent = 100,
    this.pauseOnLowBattery = true,
    this.lowBatteryPercent = 15,
    this.freeBytes = 1 << 40,
    this.reserveBytes = 120 * 1024 * 1024,
  });

  final bool online;

  /// Wi-Fi or ethernet.
  final bool onWifi;
  final bool wifiOnly;
  final bool chargingOnly;
  final bool charging;
  final int batteryPercent;

  /// Pause below [lowBatteryPercent] unless the charger is connected.
  final bool pauseOnLowBattery;
  final int lowBatteryPercent;

  /// The free space the device reports, and what must stay free.
  final int freeBytes;
  final int reserveBytes;

  bool get hasStorage => freeBytes > reserveBytes;

  /// The first condition that stops everything, in the order a viewer
  /// understands: no connection, then the network kind, then power, then
  /// space. Storage comes last because it is the one that needs action.
  DownloadGate get gate {
    if (!online) return DownloadGate.offline;
    if (wifiOnly && !onWifi) return DownloadGate.wifiOnly;
    if (chargingOnly && !charging) return DownloadGate.chargingOnly;
    if (pauseOnLowBattery && !charging && batteryPercent < lowBatteryPercent) {
      return DownloadGate.lowBattery;
    }
    if (!hasStorage) return DownloadGate.storage;
    return DownloadGate.none;
  }

  /// The same conditions, read per item so an explicit download of one
  /// episode can ignore nothing: every gate is global by design.
  DownloadGate gateFor(DownloadItem item) => gate;

  DownloadConditions copyWith({
    bool? online,
    bool? onWifi,
    bool? wifiOnly,
    bool? chargingOnly,
    bool? charging,
    int? batteryPercent,
    bool? pauseOnLowBattery,
    int? lowBatteryPercent,
    int? freeBytes,
    int? reserveBytes,
  }) {
    return DownloadConditions(
      online: online ?? this.online,
      onWifi: onWifi ?? this.onWifi,
      wifiOnly: wifiOnly ?? this.wifiOnly,
      chargingOnly: chargingOnly ?? this.chargingOnly,
      charging: charging ?? this.charging,
      batteryPercent: batteryPercent ?? this.batteryPercent,
      pauseOnLowBattery: pauseOnLowBattery ?? this.pauseOnLowBattery,
      lowBatteryPercent: lowBatteryPercent ?? this.lowBatteryPercent,
      freeBytes: freeBytes ?? this.freeBytes,
      reserveBytes: reserveBytes ?? this.reserveBytes,
    );
  }
}

/// The percentage below which downloads wait for the charger.
const int lowBatteryPausePercent = 15;

/// The free space that always stays untouched, so the device keeps working.
const int downloadStorageReserveBytes = 120 * 1024 * 1024;
