import 'dart:async';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/features/downloads/data/download_options_hub.dart';
import 'package:anilord/features/downloads/data/download_probe.dart';
import 'package:flutter_test/flutter_test.dart';

Episode _episode(int n, {String? key}) => Episode(
  ref: EpisodeRef(
    sourceId: 's1',
    animeKey: 'a1',
    key: key ?? 'e$n',
  ),
  number: n,
);

DownloadEstimate _estimate(Map<int, int?> sizes) => DownloadEstimate(
  qualities: <ProbedQuality>[
    for (final MapEntry<int, int?> entry in sizes.entries)
      ProbedQuality(
        height: entry.key,
        label: '${entry.key}p',
        bytes: entry.value,
      ),
  ],
  duration: const Duration(minutes: 24),
);

void main() {
  test('partial results merge add-only, sorted descending', () async {
    final Completer<void> gate = Completer<void>();
    final List<DownloadEstimate> partials = <DownloadEstimate>[];
    late void Function(DownloadEstimate) emit;
    final DownloadOptionsHub hub = DownloadOptionsHub(
      probeFn: (
        Episode episode, {
        void Function(DownloadEstimate estimate)? onPartial,
        bool refresh = false,
        dynamic cancelToken,
      }) async {
        emit = onPartial!;
        await gate.future;
        return _estimate(<int, int?>{720: 550, 480: 300, 360: 100});
      },
    );
    final List<DownloadOptionsSnapshot> snapshots =
        <DownloadOptionsSnapshot>[];
    hub.watch(_episode(1), snapshots.add);
    emit(_estimate(<int, int?>{720: 500}));
    emit(_estimate(<int, int?>{480: 300}));
    // An out-of-order, thinner partial answer must never remove a height.
    emit(_estimate(<int, int?>{720: 550}));
    expect(
      snapshots.last.estimate.heights,
      <int>[720, 480],
      reason: 'earlier partial answers stay and sort descending',
    );
    expect(snapshots.last.estimate.exact(720)?.bytes, 500);
    gate.complete();
    await Future<void>.delayed(Duration.zero);
    expect(snapshots.last.stage, DownloadOptionsStage.complete);
    expect(snapshots.last.estimate.heights, <int>[720, 480, 360]);
    off(partials);
  });

  test('complete resolution is authoritative and may drop gone heights',
      () async {
    final Completer<void> gate = Completer<void>();
    late void Function(DownloadEstimate) emit;
    final DownloadOptionsHub hub = DownloadOptionsHub(
      probeFn: (
        Episode episode, {
        void Function(DownloadEstimate estimate)? onPartial,
        bool refresh = false,
        dynamic cancelToken,
      }) async {
        emit = onPartial!;
        await gate.future;
        return _estimate(<int, int?>{720: 500});
      },
    );
    final List<DownloadOptionsSnapshot> snapshots =
        <DownloadOptionsSnapshot>[];
    hub.watch(_episode(1), snapshots.add);
    emit(_estimate(<int, int?>{480: 300}));
    gate.complete();
    await Future<void>.delayed(Duration.zero);
    expect(snapshots.last.stage, DownloadOptionsStage.complete);
    expect(snapshots.last.estimate.heights, <int>[720]);
  });

  test('stale response from an older request id is discarded', () async {
    final Completer<void> firstGate = Completer<void>();
    final Completer<void> secondGate = Completer<void>();
    late void Function(DownloadEstimate) secondEmit;
    int calls = 0;
    final DownloadOptionsHub hub = DownloadOptionsHub(
      probeFn: (
        Episode episode, {
        void Function(DownloadEstimate estimate)? onPartial,
        bool refresh = false,
        dynamic cancelToken,
      }) async {
        calls++;
        final bool first = calls == 1;
        if (!first) secondEmit = onPartial!;
        await (first ? firstGate : secondGate).future;
        return _estimate(<int, int?>{
          if (first) 360: 100 else 1080: 900,
        });
      },
    );
    final List<DownloadOptionsSnapshot> first = <DownloadOptionsSnapshot>[];
    final List<DownloadOptionsSnapshot> second = <DownloadOptionsSnapshot>[];
    final Episode episode = _episode(1);
    hub.watch(episode, first.add);
    // Re-watch without cache: a new request supersedes the first one.
    hub.watch(episode, second.add);
    firstGate.complete();
    await Future<void>.delayed(Duration.zero);
    expect(
      first.where((DownloadOptionsSnapshot s) =>
          s.stage == DownloadOptionsStage.complete),
      isEmpty,
      reason: 'the stale request completes into the void',
    );
    expect(
      second.where((DownloadOptionsSnapshot s) => s.stage == DownloadOptionsStage.complete),
      isEmpty,
    );
    secondGate.complete();
    await Future<void>.delayed(Duration.zero);
    expect(second.last.stage, DownloadOptionsStage.complete);
    expect(second.last.estimate.heights, <int>[1080]);
    secondEmit(_estimate(<int, int?>{480: 200}));
    expect(
      second.last.estimate.heights,
      <int>[1080],
      reason: 'a late partial after the complete answer is ignored',
    );
  });

  test('cache shows instantly and a fresh cache avoids another probe', () async {
    int calls = 0;
    final DownloadOptionsHub hub = DownloadOptionsHub(
      probeFn: (
        Episode episode, {
        void Function(DownloadEstimate estimate)? onPartial,
        bool refresh = false,
        dynamic cancelToken,
      }) async {
        calls++;
        return _estimate(<int, int?>{720: 500});
      },
    );
    final Episode episode = _episode(2);
    final List<DownloadOptionsSnapshot> first = <DownloadOptionsSnapshot>[];
    hub.watch(episode, first.add);
    await Future<void>.delayed(Duration.zero);
    expect(first.last.stage, DownloadOptionsStage.complete);
    expect(calls, 1);

    final List<DownloadOptionsSnapshot> second = <DownloadOptionsSnapshot>[];
    hub.watch(episode, second.add);
    expect(second, isNotEmpty);
    expect(second.first.fromCache, isTrue);
    expect(second.first.stage, DownloadOptionsStage.complete);
    expect(second.first.estimate.heights, <int>[720]);
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1, reason: 'a fresh cache skips the quiet refresh');
  });

  test('an empty resolution fails with a typed error', () async {
    final DownloadOptionsHub hub = DownloadOptionsHub(
      probeFn: (
        Episode episode, {
        void Function(DownloadEstimate estimate)? onPartial,
        bool refresh = false,
        dynamic cancelToken,
      }) async => DownloadEstimate.empty,
    );
    final List<DownloadOptionsSnapshot> snapshots =
        <DownloadOptionsSnapshot>[];
    hub.watch(_episode(3), snapshots.add);
    await Future<void>.delayed(Duration.zero);
    expect(snapshots.last.stage, DownloadOptionsStage.failed);
    expect(snapshots.last.error, DownloadOptionsError.noLinks);
  });
}

void off(List<Object?> _) {}
