import 'package:flutter/foundation.dart';

/// All buffer and demuxer sizes in one place. Every value is a named constant
/// so the profile table can be read and tuned without hunting in the screen.
abstract final class PlayerBufferLimits {
  /// Devices under this much total RAM get the low profile.
  static const int lowRamThresholdMb = 2048;

  /// Devices under this much total RAM get the balanced profile.
  static const int balancedRamThresholdMb = 4096;

  /// A measured rate at or below this counts as a weak connection.
  static const int weakNetworkKbps = 1200;

  /// A measured rate above this counts as a good connection.
  static const int goodNetworkKbps = 5000;

  // Low-memory profile.
  static const int lowBufferBytes = 24 * 1024 * 1024;
  static const int lowDemuxerMaxBytes = 8 * 1024 * 1024;
  static const int lowDemuxerBackBytes = 4 * 1024 * 1024;
  static const double lowCacheSecs = 12;
  static const double lowReadaheadSecs = 8;

  // Balanced profile.
  static const int balancedBufferBytes = 40 * 1024 * 1024;
  static const int balancedDemuxerMaxBytes = 16 * 1024 * 1024;
  static const int balancedDemuxerBackBytes = 8 * 1024 * 1024;
  static const double balancedCacheSecs = 16;
  static const double balancedReadaheadSecs = 12;

  // Generous profile: the previous fixed values, only on roomy devices.
  static const int generousBufferBytes = 64 * 1024 * 1024;
  static const int generousDemuxerMaxBytes = 32 * 1024 * 1024;
  static const int generousDemuxerBackBytes = 16 * 1024 * 1024;
  static const double generousCacheSecs = 20;
  static const double generousReadaheadSecs = 15;

  // Adjustments.
  static const int dataSaverBufferCapBytes = 20 * 1024 * 1024;
  static const int dataSaverDemuxerCapBytes = 12 * 1024 * 1024;
  static const double weakReadaheadBonusSecs = 4;
  static const double maxReadaheadSecs = 20;
  static const double weakCacheBonusSecs = 4;
  static const double goodReadaheadTrimSecs = 2;
  static const double minReadaheadSecs = 6;
  static const int lowBitrateKbps = 1500;
  static const double lowBitrateScale = 0.75;

  // Probe timeouts per connection quality.
  static const Duration goodProbeTimeout = Duration(seconds: 2);
  static const Duration normalProbeTimeout = Duration(seconds: 3);
  static const Duration weakProbeTimeout = Duration(seconds: 5);
}

/// Low / balanced / generous memory class.
enum BufferTier { low, balanced, generous }

/// The chosen player buffer settings, recorded in the diagnostics log.
@immutable
class PlayerBufferProfile {
  const PlayerBufferProfile({
    required this.tier,
    required this.bufferBytes,
    required this.demuxerMaxBytes,
    required this.demuxerBackBytes,
    required this.cacheSecs,
    required this.readaheadSecs,
    required this.weakNetwork,
    required this.dataSaver,
  });

  final BufferTier tier;
  final int bufferBytes;
  final int demuxerMaxBytes;
  final int demuxerBackBytes;
  final double cacheSecs;
  final double readaheadSecs;
  final bool weakNetwork;
  final bool dataSaver;

  String get label =>
      '${tier.name}${weakNetwork ? '+weak' : ''}${dataSaver ? '+saver' : ''}';

  String get demuxerMaxLabel => '${demuxerMaxBytes ~/ (1024 * 1024)}MiB';
  String get demuxerBackLabel => '${demuxerBackBytes ~/ (1024 * 1024)}MiB';

  Map<String, Object?> toDiagnostics() => <String, Object?>{
    'tier': tier.name,
    'bufferMb': bufferBytes ~/ (1024 * 1024),
    'demuxerMb': demuxerMaxBytes ~/ (1024 * 1024),
    'backMb': demuxerBackBytes ~/ (1024 * 1024),
    'cacheSecs': cacheSecs,
    'readaheadSecs': readaheadSecs,
    'weak': weakNetwork,
    'dataSaver': dataSaver,
  };
}

/// Chooses a buffer profile from the device and the stream conditions.
///
/// Roomy devices keep the old values; low-memory devices get clearly smaller
/// buffers. A weak connection always keeps enough read-ahead and cache time,
/// even when the byte budget is small, so playback is never starved.
PlayerBufferProfile choosePlayerBufferProfile({
  required int totalRamMb,
  required bool lowRamDevice,
  int bitrateKbps = 0,
  bool dataSaver = false,
}) {
  final BufferTier tier;
  if (lowRamDevice ||
      (totalRamMb > 0 && totalRamMb < PlayerBufferLimits.lowRamThresholdMb)) {
    tier = BufferTier.low;
  } else if (totalRamMb > 0 &&
      totalRamMb < PlayerBufferLimits.balancedRamThresholdMb) {
    tier = BufferTier.balanced;
  } else if (totalRamMb <= 0) {
    tier = BufferTier.balanced;
  } else {
    tier = BufferTier.generous;
  }

  int bufferBytes;
  int demuxerMaxBytes;
  int demuxerBackBytes;
  double cacheSecs;
  double readaheadSecs;
  switch (tier) {
    case BufferTier.low:
      bufferBytes = PlayerBufferLimits.lowBufferBytes;
      demuxerMaxBytes = PlayerBufferLimits.lowDemuxerMaxBytes;
      demuxerBackBytes = PlayerBufferLimits.lowDemuxerBackBytes;
      cacheSecs = PlayerBufferLimits.lowCacheSecs;
      readaheadSecs = PlayerBufferLimits.lowReadaheadSecs;
    case BufferTier.balanced:
      bufferBytes = PlayerBufferLimits.balancedBufferBytes;
      demuxerMaxBytes = PlayerBufferLimits.balancedDemuxerMaxBytes;
      demuxerBackBytes = PlayerBufferLimits.balancedDemuxerBackBytes;
      cacheSecs = PlayerBufferLimits.balancedCacheSecs;
      readaheadSecs = PlayerBufferLimits.balancedReadaheadSecs;
    case BufferTier.generous:
      bufferBytes = PlayerBufferLimits.generousBufferBytes;
      demuxerMaxBytes = PlayerBufferLimits.generousDemuxerMaxBytes;
      demuxerBackBytes = PlayerBufferLimits.generousDemuxerBackBytes;
      cacheSecs = PlayerBufferLimits.generousCacheSecs;
      readaheadSecs = PlayerBufferLimits.generousReadaheadSecs;
  }

  final bool weak = bitrateKbps > 0 &&
      bitrateKbps <= PlayerBufferLimits.weakNetworkKbps;
  final bool good = bitrateKbps >= PlayerBufferLimits.goodNetworkKbps;
  final bool lowBitrate =
      bitrateKbps > 0 && bitrateKbps <= PlayerBufferLimits.lowBitrateKbps;

  if (dataSaver) {
    if (bufferBytes > PlayerBufferLimits.dataSaverBufferCapBytes) {
      bufferBytes = PlayerBufferLimits.dataSaverBufferCapBytes;
    }
    if (demuxerMaxBytes > PlayerBufferLimits.dataSaverDemuxerCapBytes) {
      demuxerMaxBytes = PlayerBufferLimits.dataSaverDemuxerCapBytes;
    }
    if (demuxerBackBytes > demuxerMaxBytes ~/ 2) {
      demuxerBackBytes = demuxerMaxBytes ~/ 2;
    }
  } else if (lowBitrate && demuxerMaxBytes > PlayerBufferLimits.lowDemuxerMaxBytes) {
    demuxerMaxBytes =
        (demuxerMaxBytes * PlayerBufferLimits.lowBitrateScale).round();
    demuxerBackBytes =
        (demuxerBackBytes * PlayerBufferLimits.lowBitrateScale).round();
  }

  if (weak) {
    // Small memory must not starve a weak link: keep more time buffered.
    readaheadSecs = (readaheadSecs + PlayerBufferLimits.weakReadaheadBonusSecs)
        .clamp(0, PlayerBufferLimits.maxReadaheadSecs);
    cacheSecs += PlayerBufferLimits.weakCacheBonusSecs;
  } else if (good) {
    readaheadSecs = (readaheadSecs - PlayerBufferLimits.goodReadaheadTrimSecs)
        .clamp(PlayerBufferLimits.minReadaheadSecs, PlayerBufferLimits.maxReadaheadSecs);
  }

  return PlayerBufferProfile(
    tier: tier,
    bufferBytes: bufferBytes,
    demuxerMaxBytes: demuxerMaxBytes,
    demuxerBackBytes: demuxerBackBytes,
    cacheSecs: cacheSecs,
    readaheadSecs: readaheadSecs,
    weakNetwork: weak,
    dataSaver: dataSaver,
  );
}

/// Adaptive probe timeout: shorter on a good connection, bounded on a weak one.
Duration probeTimeoutForKbps(int bitrateKbps) {
  if (bitrateKbps <= 0) return PlayerBufferLimits.normalProbeTimeout;
  if (bitrateKbps >= PlayerBufferLimits.goodNetworkKbps) {
    return PlayerBufferLimits.goodProbeTimeout;
  }
  if (bitrateKbps <= PlayerBufferLimits.weakNetworkKbps) {
    return PlayerBufferLimits.weakProbeTimeout;
  }
  return PlayerBufferLimits.normalProbeTimeout;
}
