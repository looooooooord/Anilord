import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// The network a measurement belongs to. A server that is fast on Wi-Fi can be
/// unusable on mobile data, so the two never share a score.
enum NetworkKind {
  wifi,
  mobile,
  unknown;

  static NetworkKind of({required bool onWifi, required bool online}) {
    if (!online) return unknown;
    return onWifi ? wifi : mobile;
  }
}

/// Rolling, time-decayed evidence about one server on one network.
///
/// Only counts and durations are kept; the identity is an internal hash, so a
/// host can never reach a screen or the diagnostics log.
@immutable
class ServerStats {
  const ServerStats({
    this.success = 0,
    this.failure = 0,
    this.latencyMs = 0,
    this.throughput = 0,
    this.rebuffers = 0,
    this.lastSeen,
  });

  final double success;
  final double failure;

  /// Time to the first byte, in milliseconds, smoothed.
  final double latencyMs;

  /// Effective bytes per second, smoothed.
  final double throughput;
  final int rebuffers;
  final DateTime? lastSeen;

  bool get isCold => success + failure < 1;

  /// Forgets the past the way a viewer does: a sample from a day ago counts
  /// much less than one from a minute ago.
  ServerStats decayedTo(DateTime now, {Duration halfLife = const Duration(hours: 6)}) {
    final DateTime? seen = lastSeen;
    if (seen == null) return this;
    final double age = now.difference(seen).inMilliseconds.toDouble();
    final double half = halfLife.inMilliseconds.toDouble();
    if (age <= 0) return this;
    final double weight = math.pow(0.5, age / half).toDouble();
    if (weight > 0.999) return this;
    return ServerStats(
      success: success * weight,
      failure: failure * weight,
      latencyMs: latencyMs,
      throughput: throughput,
      rebuffers: rebuffers,
      lastSeen: lastSeen,
    );
  }

  ServerStats merged({
    required bool ok,
    required DateTime now,
    double? latency,
    double? speed,
    bool stalled = false,
  }) {
    final ServerStats base = decayedTo(now);
    return ServerStats(
      // An exponential average keeps the newest outcomes meaningful without
      // letting one bad minute erase a healthy week.
      success: ok ? base.success * 0.7 + 1 : base.success * 0.7,
      failure: ok ? base.failure * 0.7 : base.failure * 0.7 + 1,
      latencyMs: latency == null
          ? base.latencyMs
          : (base.latencyMs <= 0 ? latency : base.latencyMs * 0.7 + latency * 0.3),
      throughput: speed == null
          ? base.throughput
          : (base.throughput <= 0 ? speed : base.throughput * 0.7 + speed * 0.3),
      rebuffers: base.rebuffers + (stalled ? 1 : 0),
      lastSeen: now,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    's': success,
    'f': failure,
    'l': latencyMs,
    't': throughput,
    'r': rebuffers,
    'at': lastSeen?.millisecondsSinceEpoch,
  };

  static ServerStats fromJson(Map<String, Object?> json) => ServerStats(
    success: (json['s'] as num?)?.toDouble() ?? 0,
    failure: (json['f'] as num?)?.toDouble() ?? 0,
    latencyMs: (json['l'] as num?)?.toDouble() ?? 0,
    throughput: (json['t'] as num?)?.toDouble() ?? 0,
    rebuffers: (json['r'] as num?)?.toInt() ?? 0,
    lastSeen: json['at'] is num
        ? DateTime.fromMillisecondsSinceEpoch((json['at'] as num).toInt())
        : null,
  );
}

/// The health model the player and the downloader both read.
///
/// It lives on the device, keyed by internal ids and the network kind, and is
/// never synced: a phone on a slow mobile network learns its own answers.
class ServerHealth {
  ServerHealth({Map<String, ServerStats>? values, DateTime Function()? clock})
    : _values = values ?? <String, ServerStats>{},
      _clock = clock ?? DateTime.now;

  /// The cold-start prior: an unknown server is treated as average, so it is
  /// probed and ranked in the middle instead of last.
  static const double priorAvailability = 0.5;
  static const double priorSpeed = 0.25;

  /// The speed that earns a full speed score.
  static const double _targetSpeed = 4 * 1024 * 1024;

  final Map<String, ServerStats> _values;
  final DateTime Function() _clock;

  /// An internal, neutral key: source, server and network, hashed.
  static String keyFor({
    required String sourceId,
    required String serverId,
    required NetworkKind network,
  }) {
    int hash = 0x811c9dc5;
    for (final int unit in '$sourceId|$serverId|${network.name}'.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  ServerStats statsFor({
    required String sourceId,
    required String serverId,
    required NetworkKind network,
  }) {
    final ServerStats? stats =
        _values[keyFor(sourceId: sourceId, serverId: serverId, network: network)];
    return (stats ?? const ServerStats()).decayedTo(_clock());
  }

  /// Availability weighted by speed; an unknown server sits at the prior.
  double scoreOf({
    required String sourceId,
    required String serverId,
    required NetworkKind network,
  }) {
    final ServerStats stats = statsFor(
      sourceId: sourceId,
      serverId: serverId,
      network: network,
    );
    final double availability =
        (stats.success + priorAvailability) /
        (stats.success + stats.failure + 1);
    final double speed = stats.throughput <= 0
        ? priorSpeed
        : (stats.throughput / _targetSpeed).clamp(0.0, 1.0);
    // A stall is a real defect even when the bytes eventually arrive.
    final double stallPenalty = 1 / (1 + stats.rebuffers * 0.05);
    return availability * (0.5 + 0.5 * speed) * stallPenalty;
  }

  void recordSuccess({
    required String sourceId,
    required String serverId,
    required NetworkKind network,
    Duration? startLatency,
    int? throughputBps,
    bool stalled = false,
  }) {
    _merge(
      sourceId: sourceId,
      serverId: serverId,
      network: network,
      ok: true,
      latency: startLatency?.inMilliseconds.toDouble(),
      speed: throughputBps?.toDouble(),
      stalled: stalled,
    );
  }

  void recordFailure({
    required String sourceId,
    required String serverId,
    required NetworkKind network,
  }) {
    _merge(
      sourceId: sourceId,
      serverId: serverId,
      network: network,
      ok: false,
    );
  }

  void _merge({
    required String sourceId,
    required String serverId,
    required NetworkKind network,
    required bool ok,
    double? latency,
    double? speed,
    bool stalled = false,
  }) {
    final String key = keyFor(
      sourceId: sourceId,
      serverId: serverId,
      network: network,
    );
    final ServerStats base = _values[key] ?? const ServerStats();
    _values[key] = base.merged(
      ok: ok,
      now: _clock(),
      latency: latency,
      speed: speed,
      stalled: stalled,
    );
  }

  /// The same servers, best first. With the feature off, or with nothing
  /// learned yet, the original order is returned untouched so the first play
  /// never waits for statistics.
  List<T> rank<T>({
    required List<T> servers,
    required String sourceId,
    required String Function(T server) idOf,
    required NetworkKind network,
    bool smart = true,
  }) {
    if (!smart || servers.length < 2) return servers;
    final bool learned = servers.any((T server) {
      final ServerStats stats = statsFor(
        sourceId: sourceId,
        serverId: idOf(server),
        network: network,
      );
      return !stats.isCold;
    });
    if (!learned) return servers;

    final List<({int index, T server, double score})> scored =
        <({int index, T server, double score})>[];
    for (int index = 0; index < servers.length; index++) {
      scored.add((
        index: index,
        server: servers[index],
        score: scoreOf(
          sourceId: sourceId,
          serverId: idOf(servers[index]),
          network: network,
        ),
      ));
    }
    scored.sort((
      ({int index, T server, double score}) a,
      ({int index, T server, double score}) b,
    ) {
      final int byScore = b.score.compareTo(a.score);
      return byScore != 0 ? byScore : a.index.compareTo(b.index);
    });
    return <T>[for (final ({int index, T server, double score}) row in scored) row.server];
  }

  /// The persisted form, small enough for a preference string.
  String encode() => jsonEncode(<String, Object?>{
    for (final MapEntry<String, ServerStats> entry in _values.entries)
      entry.key: entry.value.toJson(),
  });

  static ServerHealth decode(String? raw, {DateTime Function()? clock}) {
    if (raw == null || raw.isEmpty) return ServerHealth(clock: clock);
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return ServerHealth(clock: clock);
      return ServerHealth(
        values: <String, ServerStats>{
          for (final MapEntry<Object?, Object?> entry in decoded.entries)
            if (entry.value is Map)
              entry.key.toString(): ServerStats.fromJson(
                (entry.value as Map).cast<String, Object?>(),
              ),
        },
        clock: clock,
      );
    } on Object {
      return ServerHealth(clock: clock);
    }
  }
}
