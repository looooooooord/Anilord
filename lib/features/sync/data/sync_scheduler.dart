import 'dart:ui';

import 'package:anilord/features/library/data/hive_library_repository.dart';
import 'package:anilord/features/library/data/hive_watch_progress_repository.dart';
import 'package:anilord/features/notifications/data/notification_worker.dart';
import 'package:anilord/features/sync/data/sync_service.dart';
import 'package:anilord/features/sync/domain/sync_mode.dart';
import 'package:anilord/features/watch_stats/data/hive_watch_stats_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

/// Schedules the periodic cloud sync with the same Workmanager instance that
/// the notification worker uses. Android keeps this task across reboots and
/// runs it when the network is available, outside the app process.
abstract final class SyncScheduler {
  static Future<void> apply(SyncMode mode) async {
    await NotificationScheduler.initialize();
    try {
      if (mode.isScheduled) {
        await Workmanager().registerPeriodicTask(
          SyncModeX.taskName,
          SyncModeX.taskName,
          frequency: mode.interval!,
          constraints: Constraints(
            networkType: NetworkType.connected,
            requiresBatteryNotLow: false,
          ),
          existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
        );
      } else {
        await Workmanager().cancelByUniqueName(SyncModeX.taskName);
      }
    } on Object {
      // Scheduling retries on the next launch; the in-app timer still works.
    }
  }
}

/// Runs one scheduled sync in the Workmanager isolate.
abstract final class SyncBackgroundRunner {
  /// The auth state is restored from disk asynchronously in a cold isolate,
  /// so `currentUser` can still be null right after start-up. Wait briefly
  /// for the restored account instead of skipping the scheduled sync.
  static Future<User?> _currentUser() async {
    final FirebaseAuth auth = FirebaseAuth.instance;
    final User? current = auth.currentUser;
    if (current != null) return current;
    try {
      return await auth
          .authStateChanges()
          .firstWhere((User? user) => user != null)
          .timeout(const Duration(seconds: 5), onTimeout: () => null);
    } on Object {
      return null;
    }
  }

  static Future<void> run() async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    try {
      await Firebase.initializeApp();
    } on Object {
      // Already initialized in a warm isolate.
    }
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    final SyncMode mode = SyncModeX.fromName(
      preferences.getString(SyncModeX.preferenceKey),
    );
    if (!mode.isScheduled) return;
    final User? user = await _currentUser();
    if (user == null || !user.emailVerified) return;

    final String? lastRaw = preferences.getString(
      'sync.lastSynced.${user.uid}',
    );
    final DateTime? last = lastRaw == null ? null : DateTime.tryParse(lastRaw);
    if (!syncIntervalElapsed(lastSyncedAt: last, interval: mode.interval!)) {
      return;
    }

    try {
      await Hive.initFlutter();
      for (final String box in <String>[
        'library_entries',
        'watch_progress',
        'watch_stats',
      ]) {
        if (!Hive.isBoxOpen(box)) await Hive.openBox<dynamic>(box);
      }
    } on Object {
      return;
    }
    final HiveLibraryRepository library = HiveLibraryRepository(
      Hive.box<dynamic>('library_entries'),
    );
    final HiveWatchProgressRepository progress = HiveWatchProgressRepository(
      Hive.box<dynamic>('watch_progress'),
    );
    final HiveWatchStatsRepository stats = HiveWatchStatsRepository(
      Hive.box<dynamic>('watch_stats'),
    );
    final SyncService service = SyncService(
      firestore: FirebaseFirestore.instance,
      library: library,
      progress: progress,
      preferences: preferences,
      stats: stats,
    );
    try {
      await service.attach(
        user.uid,
        enabled: true,
        mode: mode,
        background: true,
      );
    } finally {
      await service.detach();
      library.dispose();
      progress.dispose();
      stats.dispose();
    }
  }
}
