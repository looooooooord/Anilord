// Preference keys used to persist the user's choices.

abstract final class StorageKeys {
  static const String themeMode = 'appearance.themeMode';
  static const String amoledBlack = 'appearance.amoledBlack';
  static const String accentTheme = 'appearance.accentTheme';
  static const String contentKinds = 'settings.contentKinds';
  static const String adultContent = 'settings.adultContent';
  static const String setupDone = 'settings.setupDone';
  static const String cardLayout = 'appearance.cardLayout';
  static const String textScale = 'appearance.textScale';
  static const String digits = 'appearance.digits';
  static const String density = 'appearance.density';
  static const String locale = 'appearance.locale';

  /// Device-level: the tab the last session ended on.
  static const String lastTab = 'appearance.lastTab';

  static const String authSession = 'auth.session';
  static const String authAccounts = 'auth.accounts';

  /// The account whose data the device currently holds.
  static const String sessionScope = 'session.scope';

  /// A Firestore cache wipe that has to be retried on the next cold start.
  static const String firestorePendingWipe = 'system.firestorePendingWipe';

  /// Local marker of an account deletion that started but did not finish.
  static const String pendingDeletion = 'auth.pendingDeletion';

  /// Last known profile completion state per account uid.
  static const String profileCompletePrefix = 'auth.profileComplete.';

  static const String playerPreferences = 'player.preferences';
  static const String playerAnimeOptions = 'player.animeOptions';
  static const String playerServerScores = 'player.serverScores';

  static const String downloadPreferences = 'downloads.preferences';

  static const String notificationPreferences = 'notifications.preferences';
  static const String notificationSeenEpisodes = 'notifications.seenEpisodes';
  static const String notificationPrimed = 'notifications.primed';
  static const String notificationLastRun = 'notifications.lastRun';
  static const String notificationDiagnostics = 'notifications.diagnostics';
  static const String notificationSchedule = 'notifications.schedule';
  static const String notificationQueue = 'notifications.queue';
  static const String notificationInbox = 'notifications.inbox';
  static const String libraryAlertIndex = 'notifications.libraryIndex';

  static const String sourceConfig = 'sources.config';
  static const String sourceConfigFetchedAt = 'sources.fetchedAt';

  /// Device-level: the language chosen for voice search (`null` = app
  /// language). Never synced.
  static const String voiceLocale = 'voice.locale';

  static const String librarySort = 'library.sort';
  static const String librarySortAscending = 'library.sortAscending';
  static const String continueWatchingHidden = 'library.continueHidden';
  static const String recentSearches = 'explore.recentSearches';

  static const String updateDismissedVersion = 'app.updateDismissed';

  /// The version the update notice was already shown and announced for.
  static const String updateNotifiedVersion = 'app.updateNotified';

  static const String dataSaverMode = 'settings.dataSaverMode';
  static const String randomHistory = 'explore.randomHistory';

  /// Device-level: the tab restored after the splash.
  static const String lastTabRestored = 'appearance.lastTabRestored';

  /// The titles the last session's suggestions opened with.
  static const String suggestionsHistory = 'explore.suggestionsHistory';

  /// Set after the one-time cleanup of the removed catalogue's local data.
  static const String removedSourceCleanup = 'migration.removedSourceV1';
}
