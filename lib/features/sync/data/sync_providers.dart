import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/session/session_providers.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/explore/data/recent_searches.dart';
import 'package:anilord/features/library/data/continue_watching.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/sync/data/sync_service.dart';
import 'package:anilord/features/watch_stats/data/watch_stats_providers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final syncServiceProvider = Provider<SyncService>((ref) {
  // The service watches the account's repositories. A session scope change
  // (sign-in, sign-out, another account) disposes and rebuilds those
  // repositories, so the service must be rebuilt with them; keeping the old
  // ones left it listening to a closed stream and auto-sync stopped.
  ref.watch(sessionScopeProvider);
  final SyncService service = SyncService(
    firestore: FirebaseFirestore.instance,
    library: ref.read(libraryRepositoryProvider),
    progress: ref.read(watchProgressRepositoryProvider),
    preferences: ref.read(sharedPreferencesProvider),
    stats: ref.read(watchStatsRepositoryProvider),
    onSettingsApplied: () {
      try {
        ref.invalidate(themeControllerProvider);
        ref.invalidate(amoledModeProvider);
        ref.invalidate(localeControllerProvider);
        ref.invalidate(contentPreferencesProvider);
        ref.invalidate(appSettingsProvider);
        ref.invalidate(adultContentPreferenceProvider);
        ref.invalidate(recentSearchesProvider);
        ref.invalidate(continueWatchingProvider);
      } on Object {
        // The provider can be disposed when the session scope changes.
      }
    },
  );
  ref.onDispose(service.detach);
  return service;
});
