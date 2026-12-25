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
  String get errorNotFound => 'This content is not available at the moment.';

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
  String get authEmailInUseSignIn =>
      'This email is already registered. Please sign in.';

  @override
  String get emailChangeTaken =>
      'This email belongs to another account. Choose a different one.';

  @override
  String get registerEmailInUseResumeTitle => 'An unfinished registration?';

  @override
  String get registerEmailInUseResumeBody =>
      'Sign in with the same address and password to pick up the remaining steps.';

  @override
  String get registerResumeAction => 'Sign in to finish it';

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
  String shareText(String title) {
    return 'Watch $title on Anilord';
  }

  @override
  String get watchNow => 'Watch now';

  @override
  String get shareCardWatch => 'Watch now on Anilord';

  @override
  String shareCardRating(String value) {
    return 'Rating $value';
  }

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
  String get settingsSectionContent => 'Content';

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
      'Notifications are blocked in system settings';

  @override
  String get openSettingsAction => 'Settings';

  @override
  String get notificationNewEpisodesChannel => 'New episodes';

  @override
  String get notificationLibraryChannel => 'My library';

  @override
  String get settingsCheckUpdates => 'Check for updates';

  @override
  String get settingsChangelog => 'Changelog';

  @override
  String versionLabel(String version) {
    return 'Version $version';
  }

  @override
  String updateAvailableTitle(String version) {
    return 'A new version is available';
  }

  @override
  String get updateDownload => 'Download';

  @override
  String get upToDate => 'You\'re on the latest version';

  @override
  String get updateCheckFailed => 'Couldn\'t check for updates';

  @override
  String get changelogEmpty => 'No notes for this release';

  @override
  String get profileSaved => 'Profile updated';

  @override
  String get avatarPickFailed => 'Couldn\'t pick that image';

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
  String get downloadCorrupt => 'The file is damaged';

  @override
  String get downloadRedownload => 'Download again';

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
  String get birthDateLockedToast => 'The birth date can\'t be changed';

  @override
  String get countryLockedToast => 'The country can\'t be changed';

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
  String get deleteAccountAction => 'Delete account';

  @override
  String get deleteAccountTitle => 'Delete your account?';

  @override
  String get deleteAccountBody =>
      'Your account and its data on this device will be permanently deleted.';

  @override
  String get deleteAccountFieldLabel => 'Type the word to confirm';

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
  String get actionFailed => 'That action could not be completed';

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
  String get updateSheetTitle => 'A new update is ready';

  @override
  String get updateSheetSubtitle =>
      'A newer version of Anilord is ready to download.';

  @override
  String get updateCurrentVersion => 'Current version';

  @override
  String get updateNewVersion => 'New version';

  @override
  String get updateSizeLabel => 'Update size';

  @override
  String get updateHighlightsTitle => 'What is new';

  @override
  String get updateHighlightsFallback => 'Speed and stability fixes.';

  @override
  String get updateDownloadingLabel => 'Downloading';

  @override
  String updateDownloadPercent(int percent) {
    return '$percent%';
  }

  @override
  String get updateDownloadFailed =>
      'The update could not download. Check your connection and try again.';

  @override
  String get updateInstallNow => 'Install update';

  @override
  String get updateReadyToInstall =>
      'Download finished. Complete the install in the system window.';

  @override
  String get updateOpenPage => 'Open the release page';

  @override
  String get updateNotificationTitle => 'A new update is ready';

  @override
  String updateNotificationBody(String version) {
    return 'Anilord $version is available now. Tap to download and install.';
  }

  @override
  String get updateNotificationChannel => 'App updates';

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
  String get librarySaveFailed => 'Could not save to the library';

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
  String episodeAvailableBanner(int number) {
    return 'Episode $number is now available 🎉🎉';
  }

  @override
  String get movieAvailableBanner => 'New movie available now 🎉🎉';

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
  String get setupPermissionsAction => 'Review permissions';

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
  String get contentUnavailable => 'Unavailable';

  @override
  String get detailsUnavailableTitle => 'This title is no longer available';

  @override
  String get detailsUnavailableBody =>
      'It stays in your library and history, but it is no longer available to watch.';

  @override
  String get sourceHealthTitle => 'Source check';

  @override
  String get sourceHealthRun => 'Run check';

  @override
  String get sourceHealthCopy => 'Copy report';

  @override
  String get sourceHealthCopied => 'Report copied';

  @override
  String get sourceHealthEmpty => 'Run the check first';

  @override
  String get sourceHealthHint =>
      'A quick check per source with timing and result. The report holds no personal data.';

  @override
  String get privacyTitle => 'Privacy and security';

  @override
  String get termsTitle => 'Terms and conditions';

  @override
  String get settingsApply => 'Apply';

  @override
  String get downloadPausedNotification => 'Paused';

  @override
  String downloadCompletedNotification(int number) {
    return 'Episode $number downloaded ✅';
  }

  @override
  String downloadsRunningTitle(int count) {
    return '$count downloads running';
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
  String get titleCopied => 'Name copied';

  @override
  String get permissionsTitle => 'Before we start';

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
  String get permissionMicrophoneTitle => 'Microphone';

  @override
  String get permissionMicrophoneBody =>
      'For voice search. Optional — voice search is hidden if not granted.';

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
  String get emailVerificationTitle => 'Verify your email';

  @override
  String emailVerificationBody(String email) {
    return 'We sent a link to $email. Open it to verify your account, then come back.';
  }

  @override
  String get emailVerificationSent => 'Verification email sent';

  @override
  String get emailVerificationResend => 'Resend verification email';

  @override
  String get reportProblemTitle => 'Report a problem';

  @override
  String get reportProblemHint => 'Describe what went wrong…';

  @override
  String get reportProblemSubmit => 'Send';

  @override
  String get reportProblemAction => 'Report a problem';

  @override
  String get reportProblemSuccess => 'Thanks for the report';

  @override
  String get reportProblemLimitReached => 'You reached the daily report limit';

  @override
  String get reportProblemSignInRequired => 'Sign in to report a problem';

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
  String get photoTooLarge => 'The photo is too large';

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
      'Verification link sent to the new address';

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
  String get editDisplayNameTitle => 'Edit display name';

  @override
  String get editUsernameTitle => 'Edit username';

  @override
  String get displayNameUpdated => 'Display name updated';

  @override
  String get usernameUpdated => 'Username updated';

  @override
  String get okAction => 'OK';

  @override
  String get countdownDays => 'days';

  @override
  String get countdownHours => 'hours';

  @override
  String get countdownMinutes => 'min';

  @override
  String get countdownSeconds => 'sec';

  @override
  String nextChangeDate(String date) {
    return 'Available again on $date';
  }

  @override
  String authErrorDisplayNameCooldown(String date) {
    return 'You can change your display name from $date.';
  }

  @override
  String get syncStatusIdle => 'Waiting to sync';

  @override
  String get syncStatusError => 'Sync failed';

  @override
  String get syncStatusThrottled => 'Reduced sync';

  @override
  String get syncDiagnosticsTitle => 'Sync report';

  @override
  String get syncDiagnosticsSummary => 'Summary';

  @override
  String get syncDiagnosticsDay => 'Day';

  @override
  String get syncDiagnosticsState => 'State';

  @override
  String get syncDiagnosticsReads => 'Reads today';

  @override
  String get syncDiagnosticsWrites => 'Writes today';

  @override
  String get syncDiagnosticsCollections => 'Collections (start / today)';

  @override
  String get syncDiagnosticsCursors => 'Cursors';

  @override
  String get syncDiagnosticsOutbox => 'Outbox size';

  @override
  String get syncDiagnosticsListeners => 'Attached listeners';

  @override
  String get syncDiagnosticsLastFullRead => 'Last full read';

  @override
  String get syncDiagnosticsSafetyValve => 'Safety valve triggers';

  @override
  String get syncDiagnosticsNone => 'None';

  @override
  String get syncModeTitle => 'Sync mode';

  @override
  String get syncModeSubtitle =>
      'Choose how this device syncs with your account';

  @override
  String get syncModeOff => 'Sync off';

  @override
  String get syncModeOffHint =>
      'Stop uploads, downloads and listeners; local data stays untouched';

  @override
  String get syncModeInstant => 'Instant (default)';

  @override
  String get syncModeInstantHint =>
      'Your changes reach the cloud at once and other devices show up live';

  @override
  String get syncModeHourly => 'Every hour';

  @override
  String get syncModeSixHours => 'Every 6 hours';

  @override
  String get syncModeDaily => 'Every day';

  @override
  String get syncModeChanged => 'Sync mode changed';

  @override
  String get syncLastTimeTitle => 'Last successful sync';

  @override
  String get syncNever => 'Not yet';

  @override
  String get syncPendingTitle => 'Pending changes';

  @override
  String syncPendingCount(int count) {
    return '$count';
  }

  @override
  String get syncNowAction => 'Sync now';

  @override
  String get syncNowSuccess => 'Sync completed';

  @override
  String get syncNowFailed => 'Sync failed';

  @override
  String get syncModeScheduledHint =>
      'Changes stay local and upload/download on schedule';

  @override
  String get authErrorPermissionDenied =>
      'The data could not be saved because of account permissions. Update the app or check Firestore rules.';

  @override
  String get authErrorWrongPassword =>
      'The password is wrong. Check it and try again.';

  @override
  String get authErrorExpiredLink =>
      'This link has expired or was already used. Request a new one.';

  @override
  String get completionContinue => 'Continue';

  @override
  String get completionFinish => 'Finish';

  @override
  String get completionUsernameTitle => 'Choose a username';

  @override
  String get completionDisplayTitle => 'Display name';

  @override
  String get completionBirthTitle => 'Birth date';

  @override
  String get completionCountryTitle => 'Country';

  @override
  String get completionPhotoChange => 'Change photo';

  @override
  String get completionPhotoRemove => 'Remove photo';

  @override
  String get completionSignOutConfirmTitle => 'Sign out?';

  @override
  String get completionSignOutConfirmBody =>
      'If you sign out now your account stays incomplete. You will finish the profile when you sign in again.';

  @override
  String get unlinkAction => 'Unlink';

  @override
  String unlinkProviderTitle(String provider) {
    return 'Unlink $provider?';
  }

  @override
  String unlinkProviderBody(String provider) {
    return 'You will no longer be able to use $provider to sign in to this account.';
  }

  @override
  String get providerUnlinked => 'Provider unlinked';

  @override
  String get backToTopTooltip => 'Back to top';

  @override
  String get settingsGroupWatch => 'Watching';

  @override
  String get settingsGroupApp => 'App';

  @override
  String get settingsGroupOther => 'More';

  @override
  String get settingsSectionPrivacy => 'Privacy & security';

  @override
  String get settingsSectionHelp => 'Help';

  @override
  String get settingsHelpGuide => 'How to use the app';

  @override
  String get settingsHelpFaq => 'Frequently asked questions';

  @override
  String get settingsHelpGuideHint => 'How to watch, download and save titles';

  @override
  String get settingsReset => 'Reset settings';

  @override
  String get settingsResetTitle => 'Reset settings?';

  @override
  String get settingsResetBody =>
      'Appearance, language, player, download and notification options return to their defaults. Your library, downloads and account stay as they are.';

  @override
  String get settingsResetDone => 'Settings were reset';

  @override
  String get helpContactTitle => 'Contact us';

  @override
  String helpContactBody(Object email) {
    return 'Did not find an answer? Write to us at $email.';
  }

  @override
  String get offlineStrip => 'No internet connection — showing saved content.';

  @override
  String get newBadge => 'New';

  @override
  String get playerLoading => 'Preparing the episode…';

  @override
  String get playbackErrorOffline => 'No internet connection';

  @override
  String get playbackErrorNoLinks => 'No links are available for this episode';

  @override
  String get playbackErrorGeo => 'This episode is not available in your region';

  @override
  String get playbackErrorExpired => 'The link expired. Try again.';

  @override
  String get playbackErrorDecode => 'The video could not be decoded';

  @override
  String get playbackErrorServer => 'Could not connect to the server';

  @override
  String get moreTooltip => 'More';

  @override
  String get episodesTooltip => 'Episodes';

  @override
  String get rotationLockOn => 'Rotation locked';

  @override
  String get rotationLockOff => 'Rotation unlocked';

  @override
  String get screenshotTooltip => 'Screenshot';

  @override
  String get screenshotSaved => 'Screenshot saved';

  @override
  String get screenshotFailed => 'Screenshot not saved';

  @override
  String get settingsSectionServer => 'Server';

  @override
  String get settingsSectionAudio => 'Audio';

  @override
  String get settingsSectionPicture => 'Picture';

  @override
  String get settingsSectionOptions => 'Options';

  @override
  String get autoQualitySmart => 'Smart auto quality';

  @override
  String get fallbackQuality => 'Fallback quality';

  @override
  String get audioTracks => 'Audio tracks';

  @override
  String get audioTrackDefault => 'Default track';

  @override
  String get loudnessNormalize => 'Loudness normalization';

  @override
  String get dialogueBoost => 'Dialogue boost';

  @override
  String get aspectFit => 'Fit';

  @override
  String get aspect169 => '16:9';

  @override
  String get aspect43 => '4:3';

  @override
  String get nightFilter => 'Warm filter';

  @override
  String get skipOutro => 'Skip outro';

  @override
  String get lastEpisode => 'Last episode';

  @override
  String nextCardStartsIn(int seconds) {
    return 'In ${seconds}s';
  }

  @override
  String get episodesPanelTitle => 'Episodes';

  @override
  String get jumpToEpisodeHint => 'Episode number';

  @override
  String seasonLabel(int number) {
    return 'Season $number';
  }

  @override
  String get allSeasons => 'All seasons';

  @override
  String get watchedStatus => 'Watched';

  @override
  String get watchingStatus => 'Watching';

  @override
  String get downloadedStatus => 'Downloaded';

  @override
  String get currentStatus => 'Current';

  @override
  String get playerNoSubtitles => 'No subtitles available';

  @override
  String get gestureDoubleTap => 'Double-tap to seek';

  @override
  String get gestureVertical => 'Volume and brightness drag';

  @override
  String get gestureBoost => 'Long-press speed boost';

  @override
  String get gesturePinch => 'Pinch to zoom';

  @override
  String get backgroundAudio => 'Continue audio in background';

  @override
  String playerEndsAt(String time) {
    return 'Ends $time';
  }

  @override
  String get pause => 'Pause';

  @override
  String get voiceSearch => 'Voice search';

  @override
  String get voicePermissionDenied =>
      'Microphone permission denied. Open settings to enable it.';

  @override
  String get voiceOpenSettings => 'Open settings';

  @override
  String get voiceNoSpeechService =>
      'Speech recognition is not available on this device.';

  @override
  String get voiceNoInternet =>
      'Speech recognition needs an internet connection.';

  @override
  String get voiceRecognitionError => 'Speech recognition failed. Try again.';

  @override
  String get voiceBusy => 'The recognition engine is busy. Try later.';

  @override
  String get voiceNoSpeechDetected => 'I did not hear anything. Try again.';

  @override
  String get voiceInitializing => 'Getting ready…';

  @override
  String get voiceListeningNow => 'Speak now';

  @override
  String get voiceProcessing => 'Processing…';

  @override
  String get voiceListeningIndicator => 'Listening…';

  @override
  String get voiceRetry => 'Try again';

  @override
  String get voiceContinue => 'Continue';

  @override
  String get voiceClose => 'Close';

  @override
  String get voiceStop => 'Finish';

  @override
  String get voiceCancel => 'Cancel voice search';

  @override
  String get voicePermissionRationale =>
      'Voice search needs the microphone to turn your speech into text. Nothing is recorded after the search ends.';

  @override
  String get voicePermanentlyDenied =>
      'Microphone access is blocked. Enable it in the app settings, then try again.';

  @override
  String get voiceNoLocales =>
      'No speech language is installed on this device.';

  @override
  String get voiceLanguageTitle => 'Voice search language';

  @override
  String get voiceLanguageApp => 'App language';

  @override
  String get voiceLanguageMore => 'More languages';

  @override
  String get voiceLanguageSearch => 'Search for a language';

  @override
  String get voiceLanguageEmpty => 'No matching language.';

  @override
  String get serverQualityGood => 'Good';

  @override
  String get serverQualityMedium => 'Fair';

  @override
  String get serverQualityWeak => 'Weak';

  @override
  String get serverQualityUnavailable => 'Unavailable';

  @override
  String get serverQualityUnmeasured => 'Unmeasured';

  @override
  String get serverManualSelection => 'Manual selection';

  @override
  String get serversAutoSorted => 'Sorted automatically';

  @override
  String get reportProblemTypePlayback => 'Episode not working';

  @override
  String get reportProblemTypeQuality => 'Bad quality';

  @override
  String get reportProblemTypeSubtitles => 'Wrong subtitles';

  @override
  String get reportProblemTypeAudioSync => 'Audio out of sync';

  @override
  String get reportProblemTypeWrongInfo => 'Wrong information';

  @override
  String get reportProblemTypeOther => 'Other';

  @override
  String get reportProblemFailed => 'Could not send the report';

  @override
  String get authErrorTransient => 'The server is busy. Try again.';

  @override
  String get profileUnknownTitle => 'Checking your account…';

  @override
  String get profileUnknownBody =>
      'Could not read your profile now. We will retry automatically.';

  @override
  String get deletionResumeTitle => 'Finish deleting your account';

  @override
  String get deletionResumeBody =>
      'Your account deletion started but did not finish. Sign in again to complete it.';

  @override
  String get toastOffline => 'No connection';

  @override
  String get toastTimeout => 'Timed out';

  @override
  String get toastSourceDown => 'Source unavailable now';

  @override
  String get toastPermission => 'Not permitted';

  @override
  String get toastQuota => 'Limit reached';

  @override
  String get toastNotFound => 'Not found';

  @override
  String get toastUnknown => 'That didn\'t work';

  @override
  String get toastRetry => 'Retry';

  @override
  String get downloadNoLinks => 'No links are available for this episode';

  @override
  String get downloadOffline => 'There is no internet connection';

  @override
  String get downloadPermissionNeeded => 'Storage permission is missing';

  @override
  String get downloadSourceUnavailable => 'The source is unavailable right now';

  @override
  String get downloadExists => 'This episode is already downloading';

  @override
  String get downloadOptionsFailed => 'Could not read the download options';

  @override
  String get downloadRetryOptions => 'Try again';

  @override
  String get downloadResolving => 'Reading the qualities…';

  @override
  String downloadFallbackCount(int count) {
    return 'Fallback quality will be used for $count episodes';
  }

  @override
  String get downloadPartialAvailability => 'Not available for some episodes';

  @override
  String get downloadUnknownPartNote => '+ some episodes have no estimate';

  @override
  String get downloadContinueMobile => 'Continue on mobile data';

  @override
  String get downloadStorageLocation => 'Download location';

  @override
  String get downloadStorageExternal => 'Device storage';

  @override
  String get downloadStorageApp => 'App storage';

  @override
  String downloadResolvedLabel(String quality) {
    return 'Downloaded quality: $quality';
  }

  @override
  String downloadApproxSize(String size) {
    return '≈ $size';
  }

  @override
  String get diagnosticsDownloads => 'Downloads';

  @override
  String get diagnosticsDownloadsHint =>
      'Download setting values and the last ten start errors, with no personal data or source names.';

  @override
  String get diagnosticsTestOptions => 'Test options';

  @override
  String get diagnosticsTestRunning => 'Testing the options…';

  @override
  String get diagnosticsTestCopy => 'Copy download report';

  @override
  String get diagnosticsTestEmpty => 'No report yet';

  @override
  String get diagnosticsTestCopied => 'Report copied';

  @override
  String get diagnosticsTestNoEpisode => 'No episode is available to test';
}
