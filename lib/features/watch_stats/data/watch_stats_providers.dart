import 'package:anilord/core/session/session_providers.dart';
import 'package:anilord/features/watch_stats/data/hive_watch_stats_repository.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_models.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';

const String _watchStatsBoxName = 'watch_stats';

Future<void> openWatchStatsStorage() async {
  try {
    if (!Hive.isBoxOpen(_watchStatsBoxName)) {
      await Hive.openBox<dynamic>(_watchStatsBoxName);
    }
  } on Object {
    // Stats stay empty when storage cannot open.
  }
}

final watchStatsRepositoryProvider = Provider<WatchStatsRepository>((ref) {
  ref.watch(sessionScopeProvider);
  final HiveWatchStatsRepository repository = HiveWatchStatsRepository(
    Hive.box<dynamic>(_watchStatsBoxName),
  );
  ref.onDispose(repository.dispose);
  return repository;
});

final watchStatsDailyProvider = StreamProvider<List<DailyWatchStats>>((ref) {
  return ref.watch(watchStatsRepositoryProvider).watchDaily();
});

final watchStatsTotalsProvider = StreamProvider<WatchStatsTotals>((ref) {
  return ref.watch(watchStatsRepositoryProvider).watchTotals();
});
