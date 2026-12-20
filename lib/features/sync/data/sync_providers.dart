import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/sync/data/sync_service.dart';
import 'package:anilord/features/watch_stats/data/watch_stats_providers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final syncServiceProvider = Provider<SyncService>((ref) {
  final SyncService service = SyncService(
    firestore: FirebaseFirestore.instance,
    library: ref.read(libraryRepositoryProvider),
    progress: ref.read(watchProgressRepositoryProvider),
    preferences: ref.read(sharedPreferencesProvider),
    stats: ref.read(watchStatsRepositoryProvider),
    onSettingsApplied: () {
      ref.invalidate(themeControllerProvider);
      ref.invalidate(amoledModeProvider);
      ref.invalidate(localeControllerProvider);
      ref.invalidate(contentPreferencesProvider);
    },
  );
  ref.onDispose(service.detach);
  return service;
});
