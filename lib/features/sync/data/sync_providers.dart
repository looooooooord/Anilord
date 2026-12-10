import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:anilord/core/session/session_providers.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/watch_stats/data/watch_stats_providers.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/features/library/data/continue_watching.dart';
import 'package:anilord/features/sync/data/sync_service.dart';

/// The Firestore instance the app syncs through. A test can replace it with a
/// fake server, so the wiring itself is exercised and not only the rules.
final firestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);

final syncServiceProvider = Provider<SyncService>((ref) {
  // The service reads and writes through the stores of one session scope.
  // Those stores are rebuilt when the scope changes — a sign-out, a different
  // account, a guest becoming an account — and the rebuilt store closes the
  // old one. A service that kept the first store therefore stopped seeing
  // every local change after sign-in and pushed nothing, while its status
  // still said «synced». Watching the scope rebuilds the service with the
  // stores that are current, so a library change always reaches the queue.
  ref.watch(sessionScopeProvider);
  final SyncService service = SyncService(
    firestore: ref.watch(firestoreProvider),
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
