import 'dart:convert';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One device's experience with one mirror: how often it worked and how long
/// it took to start. Kept as an opaque key so no host is ever shown.
@immutable
class ServerScore {
  const ServerScore({
    this.successes = 0,
    this.failures = 0,
    this.totalStartMs = 0,
    this.startSamples = 0,
  });

  final int successes;
  final int failures;
  final int totalStartMs;
  final int startSamples;

  int get attempts => successes + failures;

  double get successRate => attempts == 0 ? 0.5 : successes / attempts;

  double get averageStartMs => startSamples == 0 ? 2000 : totalStartMs / startSamples;

  bool get measured => attempts > 0;

  ServerScore copyWith({
    int? successes,
    int? failures,
    int? totalStartMs,
    int? startSamples,
  }) => ServerScore(
    successes: successes ?? this.successes,
    failures: failures ?? this.failures,
    totalStartMs: totalStartMs ?? this.totalStartMs,
    startSamples: startSamples ?? this.startSamples,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    's': successes,
    'f': failures,
    't': totalStartMs,
    'n': startSamples,
  };

  static ServerScore fromJson(Map<String, Object?> json) => ServerScore(
    successes: (json['s'] as num?)?.toInt() ?? 0,
    failures: (json['f'] as num?)?.toInt() ?? 0,
    totalStartMs: (json['t'] as num?)?.toInt() ?? 0,
    startSamples: (json['n'] as num?)?.toInt() ?? 0,
  );
}

/// Opaque identity for a mirror on this device: the host and first path
/// segment hashed, never stored or shown as a host.
String serverIdentity(VideoServer server) {
  for (final VideoStream stream in server.streams) {
    final Uri? uri = Uri.tryParse(stream.url);
    if (uri == null || uri.host.isEmpty) continue;
    final String first = uri.pathSegments.isEmpty
        ? ''
        : uri.pathSegments.first;
    final String raw = '${uri.host}/$first';
    return _fnv1a(raw).toRadixString(16);
  }
  return 'unknown';
}

int _fnv1a(String value) {
  int hash = 0x811c9dc5;
  for (final int unit in value.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash;
}

/// The device's per-mirror scores, with a stable ranking rule.
@immutable
class ServerScoreBook {
  const ServerScoreBook([this.scores = const <String, ServerScore>{}]);

  final Map<String, ServerScore> scores;

  ServerScore scoreFor(String key) => scores[key] ?? const ServerScore();

  ServerScoreBook record(String key, {required bool success, int startMs = 0}) {
    final ServerScore previous = scoreFor(key);
    final int clampedStart = startMs.clamp(0, 60000);
    final ServerScore next = previous.copyWith(
      successes: success ? previous.successes + 1 : previous.successes,
      failures: success ? previous.failures : previous.failures + 1,
      totalStartMs: success ? previous.totalStartMs + clampedStart : previous.totalStartMs,
      startSamples: success ? previous.startSamples + 1 : previous.startSamples,
    );
    return ServerScoreBook(<String, ServerScore>{...scores, key: next});
  }

  Map<String, Object?> toJson() => <String, Object?>{
    for (final MapEntry<String, ServerScore> entry in scores.entries)
      entry.key: entry.value.toJson(),
  };

  static ServerScoreBook fromJson(Map<String, Object?> json) {
    final Map<String, ServerScore> parsed = <String, ServerScore>{};
    for (final MapEntry<String, Object?> entry in json.entries) {
      if (entry.value is Map) {
        parsed[entry.key] = ServerScore.fromJson(
          (entry.value as Map).cast<String, Object?>(),
        );
      }
    }
    return ServerScoreBook(parsed);
  }
}

/// Smart server order: failed mirrors last; on this network a mirror that
/// worked and started fast comes before an unmeasured one, and an unmeasured
/// one before a mirror that only failed. Stable on ties.
List<int> rankServerIndexes({
  required List<String> keys,
  required ServerScoreBook book,
  Set<int> failed = const <int>{},
  int? manual,
}) {
  final List<int> order = List<int>.generate(keys.length, (int i) => i);
  order.sort((int a, int b) {
    final bool failedA = failed.contains(a);
    final bool failedB = failed.contains(b);
    if (failedA != failedB) return failedA ? 1 : -1;
    if (failedA && failedB) return a.compareTo(b);
    final ServerScore scoreA = book.scoreFor(keys[a]);
    final ServerScore scoreB = book.scoreFor(keys[b]);
    final int groupA = _group(scoreA);
    final int groupB = _group(scoreB);
    if (groupA != groupB) return groupA.compareTo(groupB);
    if (groupA == 0) {
      final int rate = scoreB.successRate.compareTo(scoreA.successRate);
      if (rate != 0) return rate;
      final int start = scoreA.averageStartMs.compareTo(scoreB.averageStartMs);
      if (start != 0) return start;
    }
    return a.compareTo(b);
  });
  if (manual != null && manual >= 0 && manual < keys.length) {
    order.remove(manual);
    order.insert(0, manual);
  }
  return order;
}

/// 0: worked here, 1: not measured, 2: only failed here.
int _group(ServerScore score) {
  if (!score.measured) return 1;
  if (score.successRate >= 0.5) return 0;
  return 2;
}

class ServerScoreController extends Notifier<ServerScoreBook> {
  @override
  ServerScoreBook build() {
    try {
      final String? raw = ref
          .read(sharedPreferencesProvider)
          .getString(StorageKeys.playerServerScores);
      if (raw == null) return const ServerScoreBook();
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map) {
        return ServerScoreBook.fromJson(
          decoded.map<String, Object?>(
            (Object? key, Object? value) =>
                MapEntry<String, Object?>(key.toString(), value),
          ),
        );
      }
    } on Object {
      // A broken score list is ignored.
    }
    return const ServerScoreBook();
  }

  Future<void> record(String key, {required bool success, int startMs = 0}) async {
    final ServerScoreBook next = state.record(
      key,
      success: success,
      startMs: startMs,
    );
    state = next;
    try {
      await ref
          .read(sharedPreferencesProvider)
          .setString(StorageKeys.playerServerScores, jsonEncode(next.toJson()));
    } on Object {
      // Scores stay in memory when storage is unavailable.
    }
  }
}

final serverScoreBookProvider =
    NotifierProvider<ServerScoreController, ServerScoreBook>(
      ServerScoreController.new,
    );

/// Coarse quality label for a server, derived from local score data only.
enum ServerQuality { good, medium, weak, unavailable, unmeasured }

ServerQuality serverQualityFor(ServerScore score, {bool recentFailure = false}) {
  if (recentFailure) return ServerQuality.unavailable;
  if (!score.measured) return ServerQuality.unmeasured;
  if (score.successRate >= 0.8 && score.averageStartMs <= 1500) {
    return ServerQuality.good;
  }
  if (score.successRate >= 0.5 && score.averageStartMs <= 3000) {
    return ServerQuality.medium;
  }
  return ServerQuality.weak;
}
