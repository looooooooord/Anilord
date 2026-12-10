// Preference keys used to persist the user's choices.

abstract final class StorageKeys {
  static const String themeMode = 'appearance.themeMode';
  static const String amoledBlack = 'appearance.amoledBlack';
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

  static const String playerPreferences = 'player.preferences';

  /// Per-anime player memory of the signed-in account; account-scoped.
  static const String playerMemory = 'player.memory';

  static const String downloadPreferences = 'downloads.preferences';

  static const String notificationPreferences = 'notifications.preferences';
  static const String notificationSeenEpisodes = 'notifications.seenEpisodes';
  static const String notificationLastCheck = 'notifications.lastCheck';
  static const String notificationPermissionAsked = 'notifications.permissionAsked';
  static const String notificationBatteryAsked = 'notifications.batteryAsked';
  static const String notificationPrimed = 'notifications.primed';
  static const String notificationQueue = 'notifications.queue';
  static const String notificationInbox = 'notifications.inbox';
  static const String libraryAlertIndex = 'notifications.libraryIndex';

  static const String sourceConfig = 'sources.config';
  static const String sourceConfigFetchedAt = 'sources.fetchedAt';

  static const String librarySort = 'library.sort';
  static const String librarySortAscending = 'library.sortAscending';
  static const String continueWatchingHidden = 'library.continueHidden';
  static const String recentSearches = 'explore.recentSearches';

  static const String updateDismissedVersion = 'app.updateDismissed';

  /// When the release server was last reached for an update check.
  static const String updateCheckedAt = 'app.updateCheckedAt';

  static const String dataSaverMode = 'settings.dataSaverMode';

  /// Device-level: what this phone learned about each server.
  static const String serverHealth = 'sources.serverHealth';
  static const String randomHistory = 'explore.randomHistory';

  /// Incognito mode: device-level, never synced.
  static const String incognito = 'privacy.incognito';

  /// Device-level: the tab restored after the splash.
  static const String lastTabRestored = 'appearance.lastTabRestored';

  /// The titles the last session's suggestions opened with.
  static const String suggestionsHistory = 'explore.suggestionsHistory';
}
