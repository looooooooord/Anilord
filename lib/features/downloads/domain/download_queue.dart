import 'package:flutter/foundation.dart';

import 'package:anilord/features/downloads/domain/download_item.dart';

/// What the scheduler decided: which items to start and which running items to
/// let go, so the number of transfers never exceeds the setting.
@immutable
class QueuePlan {
  const QueuePlan({this.start = const <String>[], this.stop = const <String>[]});

  final List<String> start;
  final List<String> stop;

  bool get isEmpty => start.isEmpty && stop.isEmpty;
}

/// The order episodes wait in, and who runs next.
///
/// One batch keeps the episode order the viewer chose (1, 2, 3 …), a later
/// batch queues behind an earlier one, and «ابدأ الآن» moves one item in front
/// without reordering the rest. The list is ordered by the batch it belongs
/// to, then by the position inside that batch, never by the order the rows happened to be written.
class DownloadQueue {
  const DownloadQueue._();

  static const int _defaultPriority = 0;

  /// The queue order: priority first, then the batch's arrival, then the
  /// episode's place in it.
  static int compare(DownloadItem a, DownloadItem b) {
    final int byPriority = b.priority.compareTo(a.priority);
    if (byPriority != 0) return byPriority;
    final DateTime aBatch = a.batchStartedAt ?? a.enqueuedAt ?? _epoch;
    final DateTime bBatch = b.batchStartedAt ?? b.enqueuedAt ?? _epoch;
    final int byBatch = aBatch.compareTo(bBatch);
    if (byBatch != 0) return byBatch;
    final int byOrder = a.orderIndex.compareTo(b.orderIndex);
    if (byOrder != 0) return byOrder;
    final int byEpisode = a.episodeNumber.compareTo(b.episodeNumber);
    if (byEpisode != 0) return byEpisode;
    return a.id.compareTo(b.id);
  }

  static final DateTime _epoch = DateTime.fromMillisecondsSinceEpoch(0);

  /// [items] in the order they will run. Finished items keep their place at
  /// the end and are filtered by the caller.
  static List<DownloadItem> ordered(List<DownloadItem> items) =>
      <DownloadItem>[...items]..sort(compare);

  /// The waiting items, ready to run, in order.
  static List<DownloadItem> waiting(List<DownloadItem> items) => <DownloadItem>[
    for (final DownloadItem item in ordered(items))
      if (item.status == DownloadStatus.queued) item,
  ];

  /// How many items the scheduler may run at once, clamped to the setting's
  /// own range.
  static int limitOf(int concurrentDownloads) => concurrentDownloads.clamp(1, 3);

  /// Decides the next step for the whole queue.
  ///
  /// Running items are [DownloadStatus.preparing] or [DownloadStatus.downloading].
  /// When the limit dropped, the extras are stopped newest-first, so the oldest
  /// transfers keep their progress; when it rose, waiting items start in queue
  /// order. [canStart] lets the caller veto an item for a per-item reason.
  static QueuePlan plan({
    required List<DownloadItem> items,
    required int limit,
    bool Function(DownloadItem item)? canStart,
  }) {
    final int capped = limitOf(limit);
    final List<DownloadItem> order = ordered(items);
    final List<DownloadItem> running = <DownloadItem>[
      for (final DownloadItem item in order)
        if (item.status == DownloadStatus.downloading ||
            item.status == DownloadStatus.preparing)
          item,
    ];

    final List<String> stop = <String>[];
    final List<DownloadItem> keep = <DownloadItem>[...running];
    if (running.length > capped) {
      // Keep the oldest, stop the ones that started last.
      for (int index = capped; index < running.length; index++) {
        stop.add(running[index].id);
        keep.remove(running[index]);
      }
    }

    final int slots = capped - keep.length;
    final List<String> start = <String>[];
    if (slots > 0) {
      for (final DownloadItem item in order) {
        if (start.length >= slots) break;
        if (item.status != DownloadStatus.queued) continue;
        if (canStart != null && !canStart(item)) continue;
        start.add(item.id);
      }
    }
    return QueuePlan(start: start, stop: stop);
  }

  /// The position a waiting item shows: 1 for the next one to run, counting
  /// the running items first.
  static int positionOf(DownloadItem target, List<DownloadItem> items) {
    final List<DownloadItem> order = ordered(items);
    int position = 0;
    for (final DownloadItem item in order) {
      if (item.status == DownloadStatus.downloading ||
          item.status == DownloadStatus.preparing) {
        position++;
        continue;
      }
      if (item.status != DownloadStatus.queued) continue;
      position++;
      if (item.id == target.id) return position;
    }
    return position;
  }

  /// Moves an item to the front without touching any other order.
  static int frontPriority(List<DownloadItem> items) {
    int highest = _defaultPriority;
    for (final DownloadItem item in items) {
      if (item.priority > highest) highest = item.priority;
    }
    return highest + 1;
  }
}
