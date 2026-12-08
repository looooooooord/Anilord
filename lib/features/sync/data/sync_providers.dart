import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/watch_stats/data/watch_stats_providers.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/features/library/data/continue_watching.dart';
import 'package:anilord/features/sync/data/sync_service.dart';

final syncServiceProvider = Provider<SyncService>((ref) {
  final SyncService service = SyncService(
    firestore: FirebaseFirestore.instance,
    library: ref.read(libraryRepositoryProvider),
    progress: ref.read(watchProgressRepositoryProvider),
    preferences: ref.read(sharedPreferencesProvider),
    stats: ref.read(watchStatsRepositoryProvider),
    tokenReady: () async {
      // A forced refresh before the first listener: a cached token minted
      // before verification lacks the `email_verified` claim and every sync
      // read and write is then refused, which looked like an empty account.
      try {
        await FirebaseAuth.instance.currentUser?.getIdToken(true);
      } on Object {
        // Offline: the cached token is tried; the next attach refreshes it.
      }
    },
    onSettingsApplied: () {
      ref.invalidate(themeControllerProvider);
      ref.invalidate(amoledModeProvider);
      ref.invalidate(localeControllerProvider);
      ref.invalidate(contentPreferencesProvider);
      ref.invalidate(appSettingsProvider);
      // A hidden continue-watching flag changed on another device; the shelf
      // must rebuild instead of keeping the old list until a restart.
      ref.invalidate(continueWatchingProvider);
    },
  );
  ref.onDispose(service.detach);
  return service;
});
