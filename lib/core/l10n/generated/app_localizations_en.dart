// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get timeJustNow => 'Just now';

  @override
  String timeMinuteAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count min ago',
      one: '1 min ago',
      zero: 'Just now',
    );
    return '$_temp0';
  }

  @override
  String timeHourAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours ago',
      one: '1 hour ago',
      zero: 'Just now',
    );
    return '$_temp0';
  }

  @override
  String get timeYesterday => 'Yesterday';

  @override
  String timeDayAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days ago',
      one: '1 day ago',
    );
    return '$_temp0';
  }

  @override
  String get appName => 'Anilord';

  @override
  String get latestTab => 'Latest';

  @override
  String get exploreTab => 'Explore';

  @override
  String get libraryTab => 'My Library';

  @override
  String get settingsTab => 'Settings';

  @override
  String get errorNetwork =>
      'Could not reach the network. Check your connection and try again.';

  @override
  String get errorNotFound => 'This content is not available at the moment.';

  @override
  String get errorNoServers =>
      'No servers are available for this episode right now.';

  @override
  String get errorUnexpected => 'Something went wrong. Try again.';

  @override
  String get signInTitle => 'Sign in';

  @override
  String get registerTitle => 'Create an account';

  @override
  String get completeProfileTitle => 'Finish your profile';

  @override
  String get forgotTitle => 'Reset your password';

  @override
  String get labelEmail => 'Email';

  @override
  String get labelPassword => 'Password';

  @override
  String get labelDisplayName => 'Display name';

  @override
  String get labelUsername => 'Username';

  @override
  String get labelConfirmPassword => 'Confirm password';

  @override
  String get forgotPassword => 'Forgot your password?';

  @override
  String get forgotPasswordHint =>
      'That password does not match — you can reset it with a link sent to your address.';

  @override
  String get signInAction => 'Sign in';

  @override
  String get registerAction => 'Create account';

  @override
  String get orDivider => 'or';

  @override
  String get continueWithGoogle => 'Continue with Google';

  @override
  String get continueAsGuest => 'Continue as a guest';

  @override
  String get noAccountPrompt => 'Don\'t have an account? ';

  @override
  String get noAccountAction => 'Create one';

  @override
  String get haveAccountPrompt => 'Already have an account? ';

  @override
  String get haveAccountAction => 'Sign in';

  @override
  String get sendResetAction => 'Send recovery link';

  @override
  String get resetSent => 'We sent a recovery link to your inbox.';

  @override
  String get backToSignIn => 'Back to sign in';

  @override
  String get guestName => 'Guest';

  @override
  String get passwordVisibility => 'Show or hide the password';

  @override
  String get authBack => 'Back';

  @override
  String get authEmailRequired => 'Enter your email.';

  @override
  String get authEmailInvalid => 'That email address doesn\'t look right.';

  @override
  String get authPasswordRequired => 'Enter your password.';

  @override
  String get authPasswordTooShort => 'Use at least 6 characters.';

  @override
  String get authDisplayNameRequired => 'Enter a display name.';

  @override
  String get authUsernameRequired => 'Enter a username.';

  @override
  String get authUsernameInvalid =>
      '3–20 characters: lowercase letters, numbers, dot or underscore.';

  @override
  String get authPasswordMismatch => 'The passwords don\'t match.';

  @override
  String get passwordRuleLength => '8 characters or more';

  @override
  String get passwordRuleLetter => 'a letter';

  @override
  String get passwordRuleNumber => 'a number';

  @override
  String get passwordRuleSymbol => 'a symbol';

  @override
  String get authErrorInvalidCredentials =>
      'The email or password is incorrect.';

  @override
  String get authErrorEmailInUse => 'That email is already registered.';

  @override
  String get registerResumeTitle => 'Finish your registration';

  @override
  String get registerEmailInUseResumeTitle => 'An unfinished registration?';

  @override
  String get registerEmailInUseResumeBody =>
      'Sign in with the same address and password to pick up the remaining steps.';

  @override
  String get registerResumeAction => 'Sign in to finish it';

  @override
  String get registerEmailTaken =>
      'This email already has an account. Sign in instead of creating a new one.';

  @override
  String get authErrorUsernameTaken => 'That username is taken.';

  @override
  String get usernameChecking => 'checking…';

  @override
  String get usernameAvailable => 'available';

  @override
  String get usernameTaken => 'taken';

  @override
  String get authErrorWeakPassword =>
      'Choose a stronger password: at least 6 characters.';

  @override
  String get authErrorNetwork =>
      'Could not connect. Check your connection and try again.';

  @override
  String get authErrorUserNotFound => 'No account exists for that email.';

  @override
  String get authErrorUnknown => 'Something went wrong. Try again.';

  @override
  String get latestEpisodesSection => 'Latest episodes';

  @override
  String get heroWatchNow => 'Watch now';

  @override
  String episodeBadge(int number) {
    return 'Episode $number';
  }

  @override
  String get statusOngoing => 'Ongoing';

  @override
  String get statusCompleted => 'Completed';

  @override
  String get statusUpcoming => 'Upcoming';

  @override
  String get statusPaused => 'Paused';

  @override
  String get emptyLatest => 'No new episodes right now.';

  @override
  String get errorLoad => 'Couldn\'t load this content.';

  @override
  String get retry => 'Try again';

  @override
  String get searchHint => 'Search anime';

  @override
  String get clearSearch => 'Clear search';

  @override
  String get openFilters => 'Filters';

  @override
  String filtersActive(int count) {
    return '$count active filters';
  }

  @override
  String get suggestionsTitle => 'Suggestions';

  @override
  String get emptySuggestions => 'No suggestions right now.';

  @override
  String get emptySearch => 'No matching results.';

  @override
  String get clearAll => 'Clear all';

  @override
  String get filterGenres => 'Genres';

  @override
  String get filterStatus => 'Status';

  @override
  String get filterType => 'Type';

  @override
  String get filterYear => 'Year';

  @override
  String get filterSort => 'Sort';

  @override
  String get filterAll => 'All';

  @override
  String get typeTv => 'TV';

  @override
  String get typeMovie => 'Movie';

  @override
  String get typeOva => 'OVA';

  @override
  String get typeOna => 'ONA';

  @override
  String get typeSpecial => 'Special';

  @override
  String get sortNewest => 'Newest';

  @override
  String get sortTopRated => 'Top rated';

  @override
  String get sortAlphabetical => 'Alphabetical';

  @override
  String get filtersReset => 'Reset';

  @override
  String get filtersApply => 'Apply';

  @override
  String get backLabel => 'Back';

  @override
  String get shareAction => 'Share';

  @override
  String get shareAsText => 'Share as text';

  @override
  String get shareAsImage => 'Share as image';

  @override
  String get sharePreparing => 'Preparing the image…';

  @override
  String get shareFailed => 'Could not create the image. Try again.';

  @override
  String seasonChip(Object number) {
    return 'Season $number';
  }

  @override
  String get finalEpisodeTag => 'Final';

  @override
  String get jumpToEpisode => 'Go to episode';

  @override
  String get episodeNumberField => 'Episode number';

  @override
  String get jumpEpisodeMissing => 'There is no episode with that number.';

  @override
  String get goAction => 'Go';

  @override
  String shareText(String title) {
    return 'Watch $title on Anilord';
  }

  @override
  String get watchNow => 'Watch now';

  @override
  String continueWatching(int number) {
    return 'Continue episode $number';
  }

  @override
  String episodeCountLabel(int count) {
    return '$count episodes';
  }

  @override
  String episodesTitle(int count) {
    return 'Episodes ($count)';
  }

  @override
  String get episodeSort => 'Sort episodes';

  @override
  String get infoStudio => 'Studio';

  @override
  String get infoSeason => 'Season';

  @override
  String get infoEpisodeDuration => 'Episode duration';

  @override
  String durationMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get showMore => 'Show more';

  @override
  String get showLess => 'Show less';

  @override
  String get markWatched => 'Mark as watched';

  @override
  String get markUnwatched => 'Mark as unwatched';

  @override
  String get relatedTitle => 'You might also like';

  @override
  String get sectionWatching => 'Watching';

  @override
  String get sectionLater => 'Later';

  @override
  String get sectionCompleted => 'Completed';

  @override
  String get sectionSoon => 'Watch soon';

  @override
  String emptySection(String section) {
    return 'No titles in $section';
  }

  @override
  String lastWatchedEpisode(int number) {
    return 'Last watched: episode $number';
  }

  @override
  String get librarySheetTitle => 'Add to library';

  @override
  String get removeFromLibrary => 'Remove from library';

  @override
  String libraryAddedTo(String section) {
    return 'Added to $section';
  }

  @override
  String get libraryRemoved => 'Removed from the library';

  @override
  String get undo => 'Undo';

  @override
  String get playbackFailed => 'This episode couldn\'t play';

  @override
  String get play => 'Play';

  @override
  String get cancel => 'Cancel';

  @override
  String get nextEpisodeTitle => 'Next episode';

  @override
  String get previousEpisode => 'Previous episode';

  @override
  String get nextEpisode => 'Next episode';

  @override
  String get skipIntro => 'Skip intro';

  @override
  String resumeFrom(Object time) {
    return 'Resume from $time';
  }

  @override
  String get playFromStart => 'From the start';

  @override
  String get switchingServer => 'Switching to another server';

  @override
  String serverLabel(Object number) {
    return 'Server $number';
  }

  @override
  String get qualityTitle => 'Quality';

  @override
  String get qualityAuto => 'Auto';

  @override
  String get playerMemoryReset => 'Reset to defaults';

  @override
  String get playerMemoryResetDone => 'This title is back to its defaults.';

  @override
  String get ccTooltip => 'Subtitles';

  @override
  String get rotationLockTooltip => 'Lock rotation';

  @override
  String get rotationUnlockTooltip => 'Unlock rotation';

  @override
  String endsAt(Object time) {
    return 'Ends $time';
  }

  @override
  String get speedTitle => 'Speed';

  @override
  String get subtitlesTitle => 'Subtitles';

  @override
  String get subtitlesOff => 'Off';

  @override
  String get subtitleSize => 'Subtitle size';

  @override
  String get subtitleSizeSmall => 'Small';

  @override
  String get subtitleSizeMedium => 'Medium';

  @override
  String get subtitleSizeLarge => 'Large';

  @override
  String get subtitleColor => 'Subtitle color';

  @override
  String get subtitleBackground => 'Subtitle background';

  @override
  String get sleepTimerTitle => 'Sleep timer';

  @override
  String get sleepOff => 'Off';

  @override
  String sleepMinutes(Object minutes) {
    return 'After $minutes minutes';
  }

  @override
  String get sleepEndOfEpisode => 'End of episode';

  @override
  String get sleepActiveTooltip => 'Sleep timer is on';

  @override
  String get lockTooltip => 'Lock screen';

  @override
  String get unlockTooltip => 'Unlock screen';

  @override
  String get settingsTooltip => 'Settings';

  @override
  String get serversTooltip => 'Servers';

  @override
  String get pipTooltip => 'Picture in picture';

  @override
  String get aspectTooltip => 'Aspect ratio';

  @override
  String get fitContain => 'Fit';

  @override
  String get fitCover => 'Fill';

  @override
  String get fitStretch => 'Stretch';

  @override
  String seekBackSeconds(Object seconds) {
    return 'Back $seconds seconds';
  }

  @override
  String seekForwardSeconds(Object seconds) {
    return 'Forward $seconds seconds';
  }

  @override
  String get settingsSectionAppearance => 'Appearance & display';

  @override
  String get settingsSectionContent => 'Content shown';

  @override
  String get contentSheetHint =>
      'Sources you don\'t pick are fully switched off.';

  @override
  String get googleCancelledToast => 'Google sign-in was cancelled';

  @override
  String get googleSignedIn => 'Signed in';

  @override
  String get contentBlockedTitle => 'This title is hidden';

  @override
  String get contentBlockedBody => 'It is kept behind the +18 content setting.';

  @override
  String get adultContentTitle => '+18 content';

  @override
  String get adultContentHint => 'Not available under 18';

  @override
  String get adultLockedToast => 'Not available under 18';

  @override
  String get adultConfirmTitle => 'Show +18 content?';

  @override
  String get adultConfirmBody =>
      'It will appear across every screen. You can hide it again at any time.';

  @override
  String get settingsSectionPlayer => 'Player';

  @override
  String get settingsSectionDownloads => 'Downloads & storage';

  @override
  String get settingsSectionNotifications => 'Notifications';

  @override
  String get randomAnimeAction => 'Show a random title';

  @override
  String get dataSaverTitle => 'Data saver';

  @override
  String get dataSaverOff => 'Off';

  @override
  String get dataSaverMobile => 'On mobile data only';

  @override
  String get dataSaverAlways => 'Always';

  @override
  String get detailsAction => 'Details';

  @override
  String get addToLibrary => 'Add to library';

  @override
  String get copyTitleAction => 'Copy name';

  @override
  String get selectAction => 'Select';

  @override
  String get selectAll => 'Select all';

  @override
  String stepOf(int current, int total) {
    return 'Step $current of $total';
  }

  @override
  String selectionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selected',
      one: 'One selected',
    );
    return '$_temp0';
  }

  @override
  String get deleteSelectedTitle => 'Delete the selected episodes?';

  @override
  String deleteSelectedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes are removed from this device.',
      one: 'One episode is removed from this device.',
    );
    return '$_temp0';
  }

  @override
  String libraryMoved(String section) {
    return 'Moved to $section';
  }

  @override
  String get moveToSection => 'Move to another section';

  @override
  String get deleteDownloadAction => 'Delete download';

  @override
  String get continueAction => 'Continue watching';

  @override
  String get settingsSectionAbout => 'About';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get languageArabic => 'Arabic';

  @override
  String get languageEnglish => 'English';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get themeSystem => 'System default';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get settingsAmoled => 'Black mode';

  @override
  String get settingsAmoledHint => 'Recommended for AMOLED screens';

  @override
  String get settingsFontSize => 'Text size';

  @override
  String get fontSizeSmall => 'Small';

  @override
  String get fontSizeDefault => 'Default';

  @override
  String get fontSizeLarge => 'Large';

  @override
  String get settingsCardLayout => 'Card layout';

  @override
  String get cardLayoutList => 'List';

  @override
  String get cardLayoutGrid => 'Grid';

  @override
  String get settingsDigits => 'Numbers';

  @override
  String get digitsWestern => 'Western (0123)';

  @override
  String get digitsArabic => 'Arabic-Indic (٠١٢٣)';

  @override
  String get settingsDensity => 'List density';

  @override
  String get densityComfortable => 'Comfortable';

  @override
  String get densityCompact => 'Compact';

  @override
  String get newBadge => 'New';

  @override
  String get backToTop => 'Back to top';

  @override
  String get tryTheseChips => 'Try';

  @override
  String get todayHeader => 'Today';

  @override
  String get yesterdayHeader => 'Yesterday';

  @override
  String get thisWeekHeader => 'This week';

  @override
  String durationMinutesShort(int count) {
    return '$count m';
  }

  @override
  String durationHoursShort(int count) {
    return '$count h';
  }

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '$hours h $minutes m';
  }

  @override
  String get settingsDefaultQuality => 'Default quality';

  @override
  String get qualityHighest => 'Highest available';

  @override
  String get settingsDefaultSpeed => 'Default speed';

  @override
  String get settingsSeekDuration => 'Double-tap seek';

  @override
  String secondsShort(int seconds) {
    return '${seconds}s';
  }

  @override
  String get settingsGestures => 'Gestures';

  @override
  String get settingsAutoPlayNext => 'Auto-play next episode';

  @override
  String get settingsSkipIntro => 'Skip intro button';

  @override
  String get settingsTitleCard => 'Episode title card';

  @override
  String get nextPlayNow => 'Play now';

  @override
  String get nightFilterTitle => 'Night filter';

  @override
  String get nightFilterStrength => 'Strength';

  @override
  String get settingsResume => 'Resume from last position';

  @override
  String get settingsAutoPip => 'Auto picture-in-picture';

  @override
  String get settingsSubtitles => 'Subtitles';

  @override
  String get subtitleBackgroundNone => 'None';

  @override
  String get subtitleBackgroundSoft => 'Semi-transparent';

  @override
  String get subtitleBackgroundSolid => 'Solid';

  @override
  String get subtitlePreview => 'This is how subtitles appear';

  @override
  String get subtitleBackgroundLabel => 'Background';

  @override
  String get settingsDownloadQuality => 'Default download quality';

  @override
  String get settingsFallbackQuality => 'Fallback quality';

  @override
  String get settingsWifiOnly => 'Wi-Fi only downloads';

  @override
  String get settingsMaxSpeed => 'Download speed limit';

  @override
  String get speedUnlimited => 'Unlimited';

  @override
  String speedLimit(String speed) {
    return '$speed MB/s';
  }

  @override
  String get settingsConcurrent => 'Simultaneous downloads';

  @override
  String get settingsDeleteAfterWatch => 'Delete episode after watching';

  @override
  String get settingsShowInGallery => 'Show episodes in the device gallery';

  @override
  String get downloadGalleryDenied =>
      'Storage access was refused, so the episode stays inside the app';

  @override
  String get downloadRemoved => 'The file was removed from the device';

  @override
  String get settingsStorageUsed => 'Storage used';

  @override
  String get settingsClearCache => 'Clear cache';

  @override
  String get cacheClearTitle => 'Clear cache';

  @override
  String get cacheClearBody =>
      'Cached images and source data will be removed. Your library and progress stay untouched.';

  @override
  String cacheCleared(String size) {
    return 'Freed $size';
  }

  @override
  String get actionClear => 'Clear';

  @override
  String sizeKb(String value) {
    return '$value KB';
  }

  @override
  String sizeMb(String value) {
    return '$value MB';
  }

  @override
  String get settingsNewEpisodes => 'New episode alerts';

  @override
  String get settingsLibraryAlerts => 'My library alerts';

  @override
  String get settingsQuietHours => 'Quiet hours';

  @override
  String get settingsQuietFrom => 'From';

  @override
  String get settingsQuietTo => 'To';

  @override
  String get notificationsDenied =>
      'Notifications are blocked in your system settings.';

  @override
  String get openSettingsAction => 'Settings';

  @override
  String get notificationNewEpisodesChannel => 'New episodes';

  @override
  String get notificationLibraryChannel => 'My library';

  @override
  String get notificationUpdatesChannel => 'Updates';

  @override
  String get notificationPermissionRow => 'Notification permission';

  @override
  String get notificationPermissionOn => 'Allowed';

  @override
  String get notificationPermissionOff => 'Blocked';

  @override
  String get notificationBatteryRow => 'Battery optimization';

  @override
  String get notificationBatteryOn => 'Unrestricted';

  @override
  String get notificationBatteryOff => 'Restricted';

  @override
  String get notificationLastCheckRow => 'Last check';

  @override
  String get notificationNever => 'Not yet';

  @override
  String get notificationSendTest => 'Send a test notification';

  @override
  String get notificationCheckNow => 'Check now';

  @override
  String get notificationChecking => 'Checking…';

  @override
  String get notificationTestTitle => 'Anilord';

  @override
  String get notificationTestBody =>
      'This is a test notification from Anilord.';

  @override
  String notificationCheckDone(int count) {
    return '$count new episodes';
  }

  @override
  String get notificationBatteryAskTitle => 'Allow background checks?';

  @override
  String get notificationBatteryAskBody =>
      'The system may delay the episode check to save battery. Let Anilord run without limits so alerts arrive on time.';

  @override
  String get notificationBatteryAllow => 'Allow';

  @override
  String get notificationBatteryLater => 'Later';

  @override
  String get notificationDiagnosticsTitle => 'Notification log';

  @override
  String get notificationDiagnosticsHint =>
      'Stored on this device only, with no source names or tokens. Tap to export.';

  @override
  String notificationEpisodeAvailable(int number) {
    return 'Episode $number is now available';
  }

  @override
  String notificationEpisodesCount(int count) {
    return '$count new episodes';
  }

  @override
  String get settingsCheckUpdates => 'Check for updates';

  @override
  String get settingsChangelog => 'Changelog';

  @override
  String get settingsLicenses => 'Licenses';

  @override
  String versionLabel(String version) {
    return 'Version $version';
  }

  @override
  String get updateAvailableTitle => 'A new version is available';

  @override
  String get updateDownload => 'Download';

  @override
  String get upToDate => 'You\'re on the latest version';

  @override
  String get updateCheckFailed => 'Couldn\'t check for updates right now.';

  @override
  String get changelogEmpty => 'No notes for this release.';

  @override
  String get editProfile => 'Edit profile';

  @override
  String get editProfileAction => 'Save';

  @override
  String get profileSaved => 'Profile updated';

  @override
  String get avatarChange => 'Change photo';

  @override
  String get avatarPickFailed => 'Couldn\'t pick that image.';

  @override
  String get avatarSaveFailed => 'Couldn\'t save the image.';

  @override
  String get profilePhoto => 'Profile photo';

  @override
  String get signOutAction => 'Sign out';

  @override
  String get signOutTitle => 'Sign out';

  @override
  String get signOutBody => 'Do you want to sign out of your account?';

  @override
  String get signOutUnsyncedBody =>
      'Some changes have not been synced and will be lost when you sign out.';

  @override
  String get downloadsTitle => 'Downloads';

  @override
  String get downloadsTabActive => 'Downloading';

  @override
  String get downloadsTabCompleted => 'Completed';

  @override
  String get downloadAction => 'Download';

  @override
  String get downloadAll => 'Download all';

  @override
  String get downloadAllTitle => 'Download every episode?';

  @override
  String downloadAllBody(int count) {
    return '$count episodes from the selected range will be downloaded at the default quality.';
  }

  @override
  String get downloadNext => 'Next episode';

  @override
  String get downloadNextThree => 'Next three episodes';

  @override
  String get downloadNextFive => 'Next five episodes';

  @override
  String get downloadRemaining => 'All remaining episodes';

  @override
  String get downloadPause => 'Pause';

  @override
  String get downloadResume => 'Resume';

  @override
  String get downloadCancel => 'Cancel download';

  @override
  String get downloadDelete => 'Delete download';

  @override
  String get downloadPlay => 'Play';

  @override
  String get downloadPausedAll => 'Every download was paused';

  @override
  String get downloadsPauseAll => 'Pause all';

  @override
  String get downloadsResumeAll => 'Resume all';

  @override
  String get downloadQueued => 'Queued';

  @override
  String get downloadPaused => 'Paused';

  @override
  String get downloadFailed => 'The download could not finish';

  @override
  String get downloadUnavailable => 'This title cannot be downloaded right now';

  @override
  String get downloadStorageFull =>
      'There is not enough space to start the download';

  @override
  String get downloadPausedOffWifi => 'Downloads paused until Wi-Fi returns';

  @override
  String get downloadStartFailed => 'The download could not start';

  @override
  String get downloadStarted => 'Download started';

  @override
  String get downloadsEmptyActive => 'Nothing is downloading right now';

  @override
  String get downloadsEmptyCompleted => 'No episode has been downloaded yet';

  @override
  String downloadsStorageSummary(String used, String free) {
    return '$used used by downloads • $free free';
  }

  @override
  String downloadsGroupCount(int count, String size) {
    return '$count episodes • $size';
  }

  @override
  String downloadEpisodeLine(int number, String quality) {
    return 'Episode $number • $quality';
  }

  @override
  String downloadOfTotal(String done, String total) {
    return '$done of $total';
  }

  @override
  String downloadSpeedLabel(String speed) {
    return '$speed/s';
  }

  @override
  String get downloadDeleteGroupTitle => 'Delete these episodes?';

  @override
  String downloadDeleteGroupBody(int count, String title) {
    return '$count episodes of “$title” will be removed from downloads.';
  }

  @override
  String get downloadsDeleteAllTitle => 'Delete every download?';

  @override
  String get downloadsDeleteAllBody =>
      'All downloaded episodes will be removed. Your library and watch history stay as they are.';

  @override
  String get downloadDeleted => 'Download deleted';

  @override
  String get downloadUndo => 'Undo';

  @override
  String get downloadRetry => 'Try again';

  @override
  String get downloadOfflineReady => 'Available offline';

  @override
  String get downloadNotificationChannel => 'Downloads';

  @override
  String downloadCompleteBody(int number) {
    return 'Episode $number is ready to watch offline';
  }

  @override
  String get settingsDeleteAllDownloads => 'Delete all downloads';

  @override
  String get profileTitle => 'Profile';

  @override
  String get accountInfoSection => 'Account info';

  @override
  String get accountSettingsSection => 'Account settings';

  @override
  String get displayNameLabel => 'Display name';

  @override
  String get usernameLabel => 'Username';

  @override
  String get emailLabel => 'Email address';

  @override
  String get ageLabel => 'Age';

  @override
  String get monthJanuary => 'January';

  @override
  String get monthFebruary => 'February';

  @override
  String get monthMarch => 'March';

  @override
  String get monthApril => 'April';

  @override
  String get monthMay => 'May';

  @override
  String get monthJune => 'June';

  @override
  String get monthJuly => 'July';

  @override
  String get monthAugust => 'August';

  @override
  String get monthSeptember => 'September';

  @override
  String get monthOctober => 'October';

  @override
  String get monthNovember => 'November';

  @override
  String get monthDecember => 'December';

  @override
  String get confirmAction => 'Confirm';

  @override
  String get birthDateTooYoung =>
      'The minimum age is 13 — pick an earlier date';

  @override
  String get birthDateLockedToast =>
      'The birth date is saved and can\'t be changed';

  @override
  String get countryLockedToast => 'The country is saved and can\'t be changed';

  @override
  String get birthDateCountryImmutableTitle =>
      'The birth date and country can\'t be changed after saving';

  @override
  String get birthDateCountryImmutableBody =>
      'Check the date and country before confirming; neither can be edited later.';

  @override
  String get countryLabel => 'Country';

  @override
  String get appLanguageLabel => 'Preferred language';

  @override
  String get joinedLabel => 'Joined';

  @override
  String get notSet => 'Not set';

  @override
  String ageYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count years old',
      one: '1 year old',
    );
    return '$_temp0';
  }

  @override
  String get agePickerTitle => 'Choose your age';

  @override
  String get countryPickerTitle => 'Choose your country';

  @override
  String get searchCountry => 'Search countries';

  @override
  String get saveChanges => 'Save';

  @override
  String get changePasswordTitle => 'Change password';

  @override
  String get currentPasswordLabel => 'Current password';

  @override
  String get newPasswordLabel => 'New password';

  @override
  String get confirmPasswordLabel => 'Confirm password';

  @override
  String get passwordUpdated => 'Password changed';

  @override
  String get linkingTitle => 'Linked accounts';

  @override
  String get linkedStatus => 'Linked';

  @override
  String get googleProviderLabel => 'Google';

  @override
  String get emailProviderLabel => 'Email';

  @override
  String get linkAction => 'Link';

  @override
  String get providerLinked => 'Account linked';

  @override
  String get syncLabel => 'Sync';

  @override
  String get syncSubtitle =>
      'Keep your library and progress on all your devices';

  @override
  String get deleteAccountAction => 'Delete account';

  @override
  String get deleteAccountTitle => 'Delete your account?';

  @override
  String get deleteAccountBody =>
      'Your account and its data on every device will be permanently deleted.';

  @override
  String get deleteAccountFieldLabel => 'Enter your username';

  @override
  String get deleteAccountConfirmWord => 'delete';

  @override
  String get deleteAccountMismatch => 'The word does not match.';

  @override
  String get accountDeleted => 'Account deleted';

  @override
  String get chooseFromGallery => 'Choose from gallery';

  @override
  String get removePhoto => 'Remove photo';

  @override
  String get photoRemoved => 'Photo removed';

  @override
  String get guestProfileBody =>
      'Sign in to keep your library and your anime on all your devices.';

  @override
  String get guestSyncPromptTitle => 'Sync requires an account';

  @override
  String get guestSyncPromptBody =>
      'Create an account to sync your library, watch progress and stats across your devices.';

  @override
  String get continueWatchingSection => 'Continue watching';

  @override
  String continueNextEpisode(int number) {
    return 'Next episode $number';
  }

  @override
  String continueEpisodeRemaining(int number, int minutes) {
    return 'Episode $number • $minutes min left';
  }

  @override
  String get continueRemove => 'Remove from continue watching';

  @override
  String get continueRemoved => 'Removed from continue watching';

  @override
  String get actionFailed => 'That action could not be completed.';

  @override
  String get markWatchedAction => 'Mark as watched';

  @override
  String get librarySearchHint => 'Search your library';

  @override
  String get librarySearchEmpty => 'Nothing matches your search';

  @override
  String get sortByTitle => 'Sort';

  @override
  String get sortLastUpdated => 'Last updated';

  @override
  String get sortDateAdded => 'Date added';

  @override
  String get sortAlphabeticalLabel => 'Alphabetical';

  @override
  String get sortTopRatedLabel => 'Top rated';

  @override
  String get sortAscending => 'Ascending';

  @override
  String get sortDescending => 'Descending';

  @override
  String get recentSearchesTitle => 'Recent searches';

  @override
  String get clearAllSearches => 'Clear all';

  @override
  String get removeSearchAction => 'Remove';

  @override
  String updateAvailableBody(String version) {
    return 'Anilord $version is ready with fixes and improvements.';
  }

  @override
  String get updateRequiredTitle => 'Update required';

  @override
  String updateRequiredBody(String version) {
    return 'This version can no longer load content. Update to Anilord $version to continue.';
  }

  @override
  String get updateNowAction => 'Update';

  @override
  String get updateLaterAction => 'Later';

  @override
  String get newVersionTitle => 'New version available';

  @override
  String get playerFailedTitle => 'This episode could not start';

  @override
  String get playerFailedBody =>
      'Try again, or pick another server from the details page.';

  @override
  String get routeFailedTitle => 'This page is not available';

  @override
  String get routeFailedBody =>
      'The link was not valid. Go back and try again.';

  @override
  String get backToHome => 'Back to home';

  @override
  String get librarySaveFailed => 'Could not save to the library. Try again.';

  @override
  String get notificationsTitle => 'Notifications';

  @override
  String get notificationsMarkAllRead => 'Mark all as read';

  @override
  String get notificationsClearAllTitle => 'Clear every notification?';

  @override
  String get notificationsClearAllBody =>
      'The list is emptied. This cannot be undone.';

  @override
  String get notificationsToday => 'Today';

  @override
  String get notificationsYesterday => 'Yesterday';

  @override
  String get notificationsOlder => 'Older';

  @override
  String get notificationsEmpty => 'No notifications yet';

  @override
  String notificationsDownloadDone(int number) {
    return 'Episode $number finished downloading';
  }

  @override
  String notificationsDownloadFailed(int number) {
    return 'Episode $number could not be downloaded';
  }

  @override
  String get downloadPreparing => 'Preparing';

  @override
  String get downloadWaitingWifi => 'Waiting for Wi-Fi';

  @override
  String downloadEtaMinutes(int minutes) {
    return '$minutes min left';
  }

  @override
  String get settingsDownloadNotifications => 'Download notifications';

  @override
  String get settingsAutoResume => 'Resume downloads automatically';

  @override
  String get downloadSelectEpisodes => 'Choose episodes';

  @override
  String get downloadSelectAll => 'All';

  @override
  String get downloadSelectUnwatched => 'Unwatched';

  @override
  String get downloadSelectCurrentRange => 'Current range';

  @override
  String get downloadSelectFromTo => 'From – to';

  @override
  String downloadSelectedCount(int count) {
    return 'Download ($count)';
  }

  @override
  String get downloadSelectTitle => 'Choose episodes';

  @override
  String get downloadSelectQuality => 'Quality';

  @override
  String downloadEstimatedSize(String size) {
    return '~ $size';
  }

  @override
  String episodeAvailableBanner(int number) {
    return 'Episode $number is now available 🎉🎉';
  }

  @override
  String get notificationFromLibrary => 'From your library';

  @override
  String notificationsEpisodeGroup(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new episodes',
      one: '1 new episode',
      zero: 'No new episodes',
    );
    return '$_temp0';
  }

  @override
  String get timeNow => 'Now';

  @override
  String timeMinutesAgo(int minutes) {
    return '$minutes min ago';
  }

  @override
  String timeHoursAgo(int hours) {
    return '$hours h ago';
  }

  @override
  String timeDaysAgo(int days) {
    return '$days d ago';
  }

  @override
  String get notificationDeleted => 'Notification removed';

  @override
  String get setupLanguageTitle => 'Choose your language';

  @override
  String get setupAppearanceTitle => 'How should it look?';

  @override
  String get setupContentTitle => 'What do you like to watch?';

  @override
  String get setupNotificationsTitle => 'New episode alerts';

  @override
  String get setupNotificationsCard => 'Tell me when a new episode arrives';

  @override
  String get setupLater => 'You can change this later in Settings.';

  @override
  String get setupNext => 'Next';

  @override
  String get setupBack => 'Back';

  @override
  String get setupStart => 'Start';

  @override
  String get setupBlack => 'Black';

  @override
  String get contentTitle => 'Content';

  @override
  String get contentAll => 'Everything';

  @override
  String get contentAnime => 'Anime';

  @override
  String get contentDubbed => 'Dubbed anime';

  @override
  String get contentCartoons => 'Cartoons and classics';

  @override
  String get privacyTitle => 'Privacy and security';

  @override
  String get termsTitle => 'Terms and conditions';

  @override
  String get settingsApply => 'Apply';

  @override
  String get downloadPausedNotification => 'متوقف مؤقتاً';

  @override
  String downloadCompletedNotification(int number) {
    return 'تم تنزيل الحلقة $number ✅';
  }

  @override
  String downloadsRunningTitle(int count) {
    return '$count تنزيلات قيد التشغيل';
  }

  @override
  String sizeGb(String value) {
    return '$value GB';
  }

  @override
  String get saveAction => 'Save';

  @override
  String get downloadNameLabel => 'File name';

  @override
  String get downloadNameForAll => 'Name for all episodes';

  @override
  String get downloadRenameAction => 'Rename';

  @override
  String get downloadApproximate => '≈';

  @override
  String downloadTotalLine(String size) {
    return 'Total $size';
  }

  @override
  String downloadFreeSpace(String free) {
    return '$free free';
  }

  @override
  String downloadEpisodesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
    );
    return '$_temp0';
  }

  @override
  String get diagnosticsTitle => 'Diagnostics';

  @override
  String get diagnosticsHint =>
      'An internal log of states, errors and timings. It holds no source names or addresses.';

  @override
  String get diagnosticsExport => 'Export log';

  @override
  String get diagnosticsClear => 'Clear log';

  @override
  String get diagnosticsCleared => 'Log cleared';

  @override
  String get diagnosticsEmpty => 'No log yet';

  @override
  String get diagnosticsExportFailed => 'Couldn\'t export the log';

  @override
  String get titleCopied => 'Title copied';

  @override
  String get permissionsTitle => 'Before we start';

  @override
  String get permissionsIntro =>
      'Each permission is asked for at its own moment, in plain words, and used only for what it says.';

  @override
  String permissionsStep(int step, int total) {
    return 'Permission $step of $total';
  }

  @override
  String get permissionsAllow => 'Allow';

  @override
  String get permissionsOpenSettings => 'Open settings';

  @override
  String get permissionsLater => 'Later';

  @override
  String get permissionsGranted => 'Done';

  @override
  String get permissionsDenied =>
      'Not granted — you can turn it on in the device settings';

  @override
  String get permissionNotificationsTitle => 'Notifications';

  @override
  String get permissionNotificationsBody =>
      'So downloads and their progress show in your device\'s notification shade, and new episodes reach you.';

  @override
  String get permissionStorageTitle => 'Storage';

  @override
  String get permissionStorageBody =>
      'To keep downloaded episodes on the device and read them offline.';

  @override
  String get permissionBackgroundTitle => 'Background work';

  @override
  String get permissionBackgroundBody =>
      'So a download and the new-episode check continue while the app is in the background.';

  @override
  String get permissionBatteryTitle => 'Battery optimisation';

  @override
  String get permissionBatteryBody =>
      'Exempting the app stops the system from cutting a long download short.';

  @override
  String get permissionAllDone => 'All set';

  @override
  String get watchStatsTitle => 'My Statistics';

  @override
  String get watchStatsQuickLabel => 'Watch time';

  @override
  String get watchStatsEpisodesLabel => 'Episodes';

  @override
  String get watchStatsStreakLabel => 'Day streak';

  @override
  String get watchStatsThisWeek => 'This week';

  @override
  String get watchStatsThisMonth => 'This month';

  @override
  String get watchStatsAllTime => 'All time';

  @override
  String get watchStatsWatchTime => 'Watch time';

  @override
  String get watchStatsEpisodesWatched => 'Episodes watched';

  @override
  String get watchStatsCompleted => 'Completed works';

  @override
  String get watchStatsInProgress => 'In progress';

  @override
  String watchStatsLongestStreak(Object days) {
    return 'Longest streak: $days days';
  }

  @override
  String get watchStatsEmpty => 'No views in this period';

  @override
  String get watchStatsAveragePerDay => 'Daily average';

  @override
  String get watchStatsMostWatchedTime => 'You watch mostly';

  @override
  String get watchStatsMostActiveDay => 'Most active day';

  @override
  String get watchStatsMorning => 'Morning (5–12)';

  @override
  String get watchStatsAfternoon => 'Afternoon (12–17)';

  @override
  String get watchStatsEvening => 'Evening (17–21)';

  @override
  String get watchStatsNight => 'Night (21–5)';

  @override
  String get watchStatsOther => 'Other';

  @override
  String get watchStatsTopGenre => 'Top genre';

  @override
  String get watchStatsMostWatched => 'Most watched';

  @override
  String watchStatsEpisodesCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
      zero: '0 episodes',
    );
    return '$_temp0';
  }

  @override
  String watchStatsDaysCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
      zero: '0 days',
    );
    return '$_temp0';
  }

  @override
  String get emailVerificationTitle => 'Verify your email';

  @override
  String emailVerificationBody(String email) {
    return 'We sent a link to $email. Open it to verify your account, then come back.';
  }

  @override
  String get emailVerificationSent => 'Verification email sent.';

  @override
  String get emailVerificationResend => 'Resend verification email';

  @override
  String get emailVerificationCheck => 'I\'ve verified it';

  @override
  String get reportProblemTitle => 'Report a problem';

  @override
  String get reportProblemHint => 'Describe what went wrong…';

  @override
  String get reportProblemSubmit => 'Send';

  @override
  String get reportProblemAction => 'Report a problem';

  @override
  String get reportProblemSuccess => 'Thanks, we received your report.';

  @override
  String get reportProblemLimitReached =>
      'You reached the daily limit (5 reports).';

  @override
  String get reportProblemSignInRequired => 'Sign in to report a problem.';

  @override
  String get usernameTooShort => 'too short (at least 3 characters)';

  @override
  String get usernameTooLong => 'too long (max 20 characters)';

  @override
  String get usernameMustStartWithLetter => 'must start with a letter';

  @override
  String get usernameInvalidChars => 'invalid characters';

  @override
  String get usernameReserved => 'reserved name';

  @override
  String get usernameRepeatedSeparators => 'no repeated dot or underscore';

  @override
  String get usernameTrailingSeparator => 'cannot end with a dot or underscore';

  @override
  String get usernameBlocked => 'that name is not allowed';

  @override
  String get usernameCheckFailed => 'Couldn\'t check';

  @override
  String get authDisplayNameTooShort => 'At least 2 characters';

  @override
  String get authDisplayNameTooLong => 'At most 30 characters';

  @override
  String get authErrorGoogleSignIn =>
      'Google sign-in failed. Please try again.';

  @override
  String get authErrorGoogleConfig =>
      'Google sign-in is misconfigured in this build. Make sure the app is the official build.';

  @override
  String get authErrorGoogleNetwork =>
      'Google could not be reached. Check your connection and try again.';

  @override
  String get authErrorGoogleToken =>
      'Google did not return sign-in data. Update Google Play services and try again.';

  @override
  String authErrorUsernameCooldown(String date) {
    return 'You can change your username from $date.';
  }

  @override
  String get authErrorAgeRestricted => 'You must be at least 13 years old.';

  @override
  String get authErrorDifferentCredential =>
      'That email already signs in another way. Sign in with your password, then link Google.';

  @override
  String get authErrorEmailNotVerified => 'Verify your email address first.';

  @override
  String get authErrorPlayServices =>
      'Google Play services is missing or out of date.';

  @override
  String get authErrorTooManyRequests =>
      'Too many attempts. Wait a moment and try again.';

  @override
  String get authErrorOperationNotAllowed =>
      'That sign-in method is not enabled right now.';

  @override
  String get authErrorUserDisabled =>
      'This account has been disabled. Contact support.';

  @override
  String get authErrorRequiresRecentLogin =>
      'Sign in again to finish this step.';

  @override
  String get authOfflineNotice =>
      'No internet connection. Check your connection to continue.';

  @override
  String get offlineCachedNotice => 'No connection — showing saved data';

  @override
  String get authSessionEnded => 'Your session ended. Sign in again.';

  @override
  String get authNext => 'Next';

  @override
  String get photoLabel => 'Photo';

  @override
  String get photoChooseOptional => 'Choose a photo (optional)';

  @override
  String get skipAction => 'Skip';

  @override
  String get birthDateChoose => 'Choose your birth date';

  @override
  String get labelCountry => 'Country';

  @override
  String get cropImageTitle => 'Crop photo';

  @override
  String get photoTooLarge =>
      'The photo could not be compressed enough. Pick another one.';

  @override
  String get registerDiscardTitle => 'Leave registration?';

  @override
  String get registerDiscardBody =>
      'What you entered here is lost. You can resume later by signing in with the same email.';

  @override
  String get discardAction => 'Leave';

  @override
  String get emailChangeTitle => 'Change email address';

  @override
  String get emailVerificationNewEmail => 'New email';

  @override
  String get emailVerificationOpenMail => 'Open email';

  @override
  String emailVerificationResendIn(int seconds) {
    return 'Resend in ${seconds}s';
  }

  @override
  String get emailVerificationChangeEmail => 'Change email';

  @override
  String get emailVerificationChangeSent =>
      'We sent a verification link to the new address.';

  @override
  String get emailVerificationCheckNow => 'I\'ve verified';

  @override
  String get emailVerificationWaiting => 'Waiting for confirmation…';

  @override
  String get emailVerificationDone => 'Your address is verified';

  @override
  String get emailVerificationPending =>
      'Not verified yet — open the link in the email';

  @override
  String get emailVerificationOffline =>
      'Couldn\'t reach the network — check it and try again';

  @override
  String emailVerificationRetryIn(int seconds) {
    return 'Retry in $seconds';
  }

  @override
  String get sendAction => 'Send';

  @override
  String get syncStatusSynced => 'Synced';

  @override
  String get syncStatusSyncing => 'Syncing…';

  @override
  String get syncStatusOffline => 'Offline';

  @override
  String get syncStatusOff => 'Sync is off';

  @override
  String get linkEmailBody => 'Add a password so this email can sign in too.';

  @override
  String get emailChangeBody =>
      'We will send a verification link to the new address. Your current email stays active until you verify it.';

  @override
  String get deleteAccountProgressing => 'Deleting your account…';

  @override
  String get authLinkGoogleTitle => 'Link Google to your account';

  @override
  String authLinkGoogleBody(String email) {
    return 'That email already has a password. Enter it to link Google to the account.';
  }

  @override
  String get undatedReleases => 'No release date';

  @override
  String get thisWeek => 'This week';

  @override
  String get trySearch => 'Try';

  @override
  String get accountDeletedTitle => 'This account was deleted';

  @override
  String get diagnosticsSyncTitle => 'Sync inspector';

  @override
  String get syncNow => 'Sync now';

  @override
  String get syncRetry => 'Retry';

  @override
  String get syncFailureHint =>
      'Your changes stay on this device and upload when the connection returns.';

  @override
  String syncStatusSyncedAt(String time) {
    return 'Synced · $time';
  }

  @override
  String get syncStatusError => 'Sync failed';

  @override
  String syncPendingChanges(String count) {
    return 'Pending changes · $count';
  }

  @override
  String syncLastError(String code) {
    return 'Last error: $code';
  }

  @override
  String get syncNeverSynced => 'Not synced yet';

  @override
  String get cooldownCanChangeNow => 'You can change it now';

  @override
  String get completionNameTitle => 'Your name';

  @override
  String get completionPhotoTitle => 'Your photo';

  @override
  String get completionAboutTitle => 'About you';

  @override
  String get nextAction => 'Next';

  @override
  String get useGooglePhoto => 'Use Google photo';

  @override
  String get useSuggestion => 'Use suggestion';

  @override
  String get permanentFieldsConfirm =>
      'I confirm the birth date and country are correct and cannot be changed later';

  @override
  String get completionSaving => 'Saving…';

  @override
  String get completionReady => 'All set';

  @override
  String get devicesTitle => 'My devices';

  @override
  String get thisDevice => 'This device';

  @override
  String lastActiveAt(String time) {
    return 'Last active: $time';
  }

  @override
  String get devicesEmpty => 'No other devices on this account';

  @override
  String get deviceSignedOut => 'Signed out';

  @override
  String get copyrightLabel => '© 2026 Anilord';

  @override
  String get devicesError => 'Couldn\'t load your devices';

  @override
  String get signOutOthers => 'Sign out of all other devices';

  @override
  String get signOutDeviceTitle => 'Sign out of this device?';

  @override
  String get signOutDeviceBody =>
      'The session on this device ends immediately.';

  @override
  String get signOutOthersTitle => 'Sign out of the other devices?';

  @override
  String get signOutOthersBody =>
      'Every other device on this account will be signed out.';

  @override
  String cooldownNextDate(String date) {
    return 'You can change it on $date';
  }

  @override
  String get unitDay => 'day';

  @override
  String get unitHour => 'hour';

  @override
  String get unitMinute => 'minute';

  @override
  String get unitSecond => 'second';

  @override
  String authErrorDisplayNameCooldown(String date) {
    return 'The name can change after $date.';
  }

  @override
  String get deviceRevokedTitle => 'You were signed out of this device';

  @override
  String get okay => 'OK';

  @override
  String get downloadWaitingConnection => 'Waiting for connection';

  @override
  String get downloadWaitingCharging => 'Waiting for the charger';

  @override
  String get downloadWaitingBattery => 'Battery is low';

  @override
  String get downloadWaitingStorage => 'Storage is full';

  @override
  String get downloadStartNow => 'Start now';

  @override
  String get downloadRetryAll => 'Retry all';

  @override
  String downloadQueuePosition(int position) {
    return 'Waiting · $position';
  }

  @override
  String get settingsDownloadAutoResume =>
      'Resume automatically when the connection returns';

  @override
  String get settingsDownloadChargingOnly => 'Download while charging only';

  @override
  String get settingsDownloadLowBattery =>
      'Pause downloads when the battery is low';

  @override
  String get settingsSmartServer => 'Smart server';

  @override
  String get settingsAutoQuality => 'Automatic quality';

  @override
  String get movieBadge => 'Movie';

  @override
  String get watchMovie => 'Watch the movie';

  @override
  String get continueMovie => 'Continue the movie';

  @override
  String movieRuntimeHours(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String movieRuntimeMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String movieRemaining(int minutes) {
    return '$minutes min left';
  }

  @override
  String get incognitoMode => 'Incognito mode';

  @override
  String get incognitoBody => 'Nothing is recorded while it is on';

  @override
  String get incognitoOn => 'Incognito is on';

  @override
  String get incognitoOff => 'Turn off incognito';

  @override
  String get clearRecentSearches => 'Clear recent searches';

  @override
  String get clearContinueWatching => 'Clear continue watching';

  @override
  String get privacyClearTitle => 'Clear this history?';

  @override
  String get privacyClearBody =>
      'It is hidden from this device; clearing can be undone.';

  @override
  String get privacyCleared => 'Cleared';

  @override
  String get clearAction => 'Clear';

  @override
  String get settingsGroupWatching => 'Watching';

  @override
  String get settingsGroupApp => 'App';

  @override
  String get settingsGroupOther => 'Other';

  @override
  String get settingsAppearanceLanguage => 'Appearance & language';

  @override
  String get privacySecurityTitle => 'Privacy';

  @override
  String get helpTitle => 'Help';

  @override
  String get resetSettingsAction => 'Reset settings';

  @override
  String get resetSettingsTitle => 'Reset all settings?';

  @override
  String get resetSettingsBody =>
      'Appearance, player, download and notification choices return to their defaults. Your account, library and downloads are kept.';

  @override
  String get resetSettingsDone => 'Settings reset';

  @override
  String get setPasswordTitle => 'Set a password';

  @override
  String updateSheetTitle(String version) {
    return 'Version $version';
  }

  @override
  String updateSizeLabel(String size) {
    return 'Size $size';
  }

  @override
  String get updateAdditionsTitle => 'What\'s new';

  @override
  String get updateFixesTitle => 'Fixes';

  @override
  String get updateDownloadingLabel => 'Downloading the update';

  @override
  String get updateVerifyingLabel => 'Verifying the file';

  @override
  String get updateInstallingLabel => 'Opening the installer';

  @override
  String get updatePausedLabel =>
      'Download paused. You can continue where it stopped.';

  @override
  String get updateResumeAction => 'Resume';

  @override
  String get updateCancelAction => 'Cancel';

  @override
  String get updateRetryAction => 'Retry';

  @override
  String get updateNoConnection =>
      'No internet connection. Check your network and try again.';

  @override
  String get updateLowStorage =>
      'Not enough free space to finish the download. Free some space and try again.';

  @override
  String get updateDownloadFailed =>
      'Couldn\'t download the update. Try again.';

  @override
  String get updateCorrupted =>
      'The downloaded file was corrupted and has been deleted. Download it again.';

  @override
  String get updateInstallBlocked =>
      'Allow Anilord to install apps in the device settings, then try again.';

  @override
  String get updateInstallerFailed =>
      'Couldn\'t open the installer. Try again.';

  @override
  String get permissionInstallTitle => 'Install apps';

  @override
  String get permissionInstallBody =>
      'To install the app updates downloaded inside Anilord.';

  @override
  String get searchGroupSeasons => 'Seasons';

  @override
  String get searchGroupMovies => 'Movies';

  @override
  String get searchGroupSpecials => 'Specials';

  @override
  String get searchGroupDubbed => 'Dubbed';

  @override
  String get searchCancel => 'Cancel';

  @override
  String get clearFilters => 'Clear filters';

  @override
  String get offlineShowingSaved => 'No connection. Showing saved results.';

  @override
  String get offlineTitle => 'No connection';

  @override
  String get topResultLabel => 'Top result';

  @override
  String get remindMe => 'Remind me when available';

  @override
  String get remindMeOn => 'You will be notified when it is available';

  @override
  String get remindMeCancel => 'Cancel reminder';

  @override
  String get notificationMovieAvailable => 'The movie is now available 🎉🎉';

  @override
  String get notificationUpcomingAvailable => 'Now available 🎉🎉';

  @override
  String get unofficialCopyMessage =>
      'This is an unofficial copy of the app and cannot continue';

  @override
  String get unofficialCopyDownload => 'Download the official copy';

  @override
  String get unofficialCopyExit => 'Exit';
}
