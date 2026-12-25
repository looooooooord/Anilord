// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get timeJustNow => 'الآن';

  @override
  String timeMinuteAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'قبل $count دقيقة',
      many: 'قبل $count دقيقة',
      few: 'قبل $count دقائق',
      two: 'قبل دقيقتين',
      one: 'قبل دقيقة',
      zero: 'الآن',
    );
    return '$_temp0';
  }

  @override
  String timeHourAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'قبل $count ساعة',
      many: 'قبل $count ساعة',
      few: 'قبل $count ساعات',
      two: 'قبل ساعتين',
      one: 'قبل ساعة',
      zero: 'الآن',
    );
    return '$_temp0';
  }

  @override
  String get timeYesterday => 'أمس';

  @override
  String timeDayAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'قبل $count يوم',
      many: 'قبل $count يومًا',
      few: 'قبل $count أيام',
      two: 'قبل يومين',
      one: 'قبل يوم',
      zero: 'اليوم',
    );
    return '$_temp0';
  }

  @override
  String get appName => 'Anilord';

  @override
  String get latestTab => 'الأحدث';

  @override
  String get exploreTab => 'استكشف';

  @override
  String get libraryTab => 'مكتبتي';

  @override
  String get settingsTab => 'الإعدادات';

  @override
  String get errorNotFound => 'هذا المحتوى غير متوفر حاليًا.';

  @override
  String get errorUnexpected => 'حدث خطأ غير متوقع. حاول مجددًا.';

  @override
  String get signInTitle => 'تسجيل الدخول';

  @override
  String get registerTitle => 'إنشاء حساب';

  @override
  String get completeProfileTitle => 'أكمل ملفك';

  @override
  String get forgotTitle => 'استعادة كلمة المرور';

  @override
  String get labelEmail => 'البريد الإلكتروني';

  @override
  String get labelPassword => 'كلمة المرور';

  @override
  String get labelDisplayName => 'الاسم الظاهر';

  @override
  String get labelUsername => 'اسم المستخدم';

  @override
  String get labelConfirmPassword => 'تأكيد كلمة المرور';

  @override
  String get forgotPassword => 'نسيت كلمة المرور؟';

  @override
  String get forgotPasswordHint =>
      'كلمة المرور غير مطابقة — يمكنك إعادة تعيينها الآن برابط يصلك على بريدك.';

  @override
  String get signInAction => 'دخول';

  @override
  String get registerAction => 'إنشاء الحساب';

  @override
  String get orDivider => 'أو';

  @override
  String get continueWithGoogle => 'المتابعة باستخدام Google';

  @override
  String get continueAsGuest => 'المتابعة كضيف';

  @override
  String get noAccountPrompt => 'ليس لديك حساب؟ ';

  @override
  String get noAccountAction => 'إنشاء حساب';

  @override
  String get haveAccountPrompt => 'لديك حساب؟ ';

  @override
  String get haveAccountAction => 'تسجيل الدخول';

  @override
  String get sendResetAction => 'إرسال رابط الاستعادة';

  @override
  String get resetSent => 'أرسلنا رابط الاستعادة إلى بريدك.';

  @override
  String get backToSignIn => 'العودة لتسجيل الدخول';

  @override
  String get guestName => 'ضيف';

  @override
  String get passwordVisibility => 'إظهار كلمة المرور أو إخفاؤها';

  @override
  String get authBack => 'رجوع';

  @override
  String get authEmailRequired => 'أدخل بريدك الإلكتروني.';

  @override
  String get authEmailInvalid => 'صيغة البريد الإلكتروني غير صحيحة.';

  @override
  String get authPasswordRequired => 'أدخل كلمة المرور.';

  @override
  String get authPasswordTooShort =>
      'كلمة المرور قصيرة جدًا: ٦ أحرف على الأقل.';

  @override
  String get authDisplayNameRequired => 'أدخل اسمًا ظاهرًا.';

  @override
  String get authUsernameRequired => 'أدخل اسم المستخدم.';

  @override
  String get authUsernameInvalid =>
      '٣–٢٠ حرفًا: أحرف صغيرة وأرقام ونقطة وشرطة سفلية.';

  @override
  String get authPasswordMismatch => 'كلمتا المرور غير متطابقتين.';

  @override
  String get passwordRuleLength => '٨ أحرف أو أكثر';

  @override
  String get passwordRuleLetter => 'حرف';

  @override
  String get passwordRuleNumber => 'رقم';

  @override
  String get passwordRuleSymbol => 'رمز';

  @override
  String get authErrorInvalidCredentials =>
      'البريد الإلكتروني أو كلمة المرور غير صحيحة.';

  @override
  String get authErrorEmailInUse => 'هذا البريد الإلكتروني مسجل بالفعل.';

  @override
  String get authEmailInUseSignIn =>
      'هذا الإيميل مسجل بالفعل، برجاء تسجيل الدخول.';

  @override
  String get emailChangeTaken =>
      'هذا الإيميل مرتبط بحساب آخر، اختر إيميلاً غيره.';

  @override
  String get registerEmailInUseResumeTitle => 'لديك تسجيل غير مكتمل؟';

  @override
  String get registerEmailInUseResumeBody =>
      'سجّل دخولك بنفس البريد وكلمة المرور لتكمل الخطوات المتبقية من حسابك.';

  @override
  String get registerResumeAction => 'سجّل دخولك لإكماله';

  @override
  String get authErrorUsernameTaken => 'اسم المستخدم هذا محجوز.';

  @override
  String get usernameChecking => 'جارٍ التحقق…';

  @override
  String get usernameAvailable => 'متوفر';

  @override
  String get usernameTaken => 'مأخوذ';

  @override
  String get authErrorWeakPassword => 'اختر كلمة مرور أقوى: ٦ أحرف على الأقل.';

  @override
  String get authErrorNetwork => 'تعذر الاتصال. تحقق من اتصالك وحاول مجددًا.';

  @override
  String get authErrorUserNotFound => 'لا يوجد حساب بهذا البريد الإلكتروني.';

  @override
  String get authErrorUnknown => 'حدث خطأ غير متوقع. حاول مجددًا.';

  @override
  String get latestEpisodesSection => 'أحدث الحلقات';

  @override
  String get heroWatchNow => 'شاهد الآن';

  @override
  String episodeBadge(int number) {
    return 'الحلقة $number';
  }

  @override
  String get statusOngoing => 'مستمر';

  @override
  String get statusCompleted => 'مكتمل';

  @override
  String get statusUpcoming => 'قريباً';

  @override
  String get statusPaused => 'متوقف';

  @override
  String get emptyLatest => 'لا توجد حلقات جديدة الآن.';

  @override
  String get errorLoad => 'تعذر تحميل المحتوى.';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get searchHint => 'ابحث عن أنمي';

  @override
  String get clearSearch => 'مسح البحث';

  @override
  String get openFilters => 'الفلاتر';

  @override
  String filtersActive(int count) {
    return '$count فلاتر نشطة';
  }

  @override
  String get suggestionsTitle => 'مقترحات';

  @override
  String get emptySuggestions => 'لا توجد اقتراحات الآن.';

  @override
  String get emptySearch => 'لا توجد نتائج مطابقة.';

  @override
  String get clearAll => 'مسح الكل';

  @override
  String get filterGenres => 'التصنيفات';

  @override
  String get filterStatus => 'الحالة';

  @override
  String get filterType => 'النوع';

  @override
  String get filterYear => 'سنة الإصدار';

  @override
  String get filterSort => 'الترتيب';

  @override
  String get filterAll => 'الكل';

  @override
  String get typeTv => 'مسلسل';

  @override
  String get typeMovie => 'فيلم';

  @override
  String get typeOva => 'أوفا';

  @override
  String get typeOna => 'ONA';

  @override
  String get typeSpecial => 'حلقة خاصة';

  @override
  String get sortNewest => 'الأحدث';

  @override
  String get sortTopRated => 'الأعلى تقييماً';

  @override
  String get sortAlphabetical => 'أبجدياً';

  @override
  String get filtersReset => 'إعادة تعيين';

  @override
  String get filtersApply => 'تطبيق';

  @override
  String get backLabel => 'رجوع';

  @override
  String get shareAction => 'مشاركة';

  @override
  String shareText(String title) {
    return 'شاهد $title على Anilord';
  }

  @override
  String get watchNow => 'شاهد الآن';

  @override
  String get shareCardWatch => 'شاهد الآن على Anilord';

  @override
  String shareCardRating(String value) {
    return 'التقييم $value';
  }

  @override
  String continueWatching(int number) {
    return 'تابع الحلقة $number';
  }

  @override
  String episodeCountLabel(int count) {
    return '$count حلقة';
  }

  @override
  String episodesTitle(int count) {
    return 'الحلقات ($count)';
  }

  @override
  String get episodeSort => 'ترتيب الحلقات';

  @override
  String get infoStudio => 'الاستوديو';

  @override
  String get infoSeason => 'الموسم';

  @override
  String get infoEpisodeDuration => 'مدة الحلقة';

  @override
  String durationMinutes(int minutes) {
    return '$minutes د';
  }

  @override
  String get showMore => 'عرض المزيد';

  @override
  String get showLess => 'عرض أقل';

  @override
  String get markWatched => 'تعليم كمُشاهدة';

  @override
  String get markUnwatched => 'تعليم كغير مُشاهدة';

  @override
  String get relatedTitle => 'قد يعجبك أيضاً';

  @override
  String get sectionWatching => 'أُشاهده';

  @override
  String get sectionLater => 'لاحقاً';

  @override
  String get sectionCompleted => 'مكتمل';

  @override
  String get sectionSoon => 'سأشاهده قريباً';

  @override
  String emptySection(String section) {
    return 'لا توجد أعمال في $section';
  }

  @override
  String lastWatchedEpisode(int number) {
    return 'آخر مشاهدة: الحلقة $number';
  }

  @override
  String get librarySheetTitle => 'إضافة إلى المكتبة';

  @override
  String get removeFromLibrary => 'إزالة من المكتبة';

  @override
  String libraryAddedTo(String section) {
    return 'أُضيف إلى $section';
  }

  @override
  String get libraryRemoved => 'أُزيل من المكتبة';

  @override
  String get undo => 'تراجع';

  @override
  String get playbackFailed => 'تعذّر تشغيل هذه الحلقة';

  @override
  String get play => 'تشغيل';

  @override
  String get cancel => 'إلغاء';

  @override
  String get nextEpisodeTitle => 'الحلقة التالية';

  @override
  String get previousEpisode => 'الحلقة السابقة';

  @override
  String get nextEpisode => 'الحلقة التالية';

  @override
  String get skipIntro => 'تخطّي المقدمة';

  @override
  String resumeFrom(Object time) {
    return 'استئناف من $time';
  }

  @override
  String get playFromStart => 'من البداية';

  @override
  String get switchingServer => 'جارٍ التبديل إلى سيرفر آخر';

  @override
  String serverLabel(Object number) {
    return 'سيرفر $number';
  }

  @override
  String get qualityTitle => 'الجودة';

  @override
  String get qualityAuto => 'تلقائي';

  @override
  String get speedTitle => 'السرعة';

  @override
  String get subtitlesTitle => 'الترجمة';

  @override
  String get subtitlesOff => 'إيقاف';

  @override
  String get subtitleSize => 'حجم الترجمة';

  @override
  String get subtitleSizeSmall => 'صغير';

  @override
  String get subtitleSizeMedium => 'متوسط';

  @override
  String get subtitleSizeLarge => 'كبير';

  @override
  String get subtitleColor => 'لون الترجمة';

  @override
  String get subtitleBackground => 'خلفية الترجمة';

  @override
  String get sleepTimerTitle => 'مؤقت النوم';

  @override
  String get sleepOff => 'إيقاف';

  @override
  String sleepMinutes(Object minutes) {
    return 'بعد $minutes دقيقة';
  }

  @override
  String get sleepEndOfEpisode => 'نهاية الحلقة';

  @override
  String get sleepActiveTooltip => 'مؤقت النوم مفعّل';

  @override
  String get lockTooltip => 'قفل الشاشة';

  @override
  String get unlockTooltip => 'فتح الشاشة';

  @override
  String get settingsTooltip => 'الإعدادات';

  @override
  String get serversTooltip => 'السيرفرات';

  @override
  String get pipTooltip => 'صورة داخل صورة';

  @override
  String get aspectTooltip => 'نسبة العرض';

  @override
  String get fitContain => 'ملء الشاشة';

  @override
  String get fitCover => 'تغطية';

  @override
  String get fitStretch => 'تمديد';

  @override
  String seekBackSeconds(Object seconds) {
    return 'رجوع $seconds ثانية';
  }

  @override
  String seekForwardSeconds(Object seconds) {
    return 'تقديم $seconds ثانية';
  }

  @override
  String get settingsSectionAppearance => 'الظهور والعرض';

  @override
  String get settingsSectionContent => 'المحتوى';

  @override
  String get contentSheetHint => 'المصادر غير المختارة تصبح غير مفعّلة تماماً.';

  @override
  String get googleCancelledToast => 'تم إلغاء تسجيل الدخول بجوجل';

  @override
  String get googleSignedIn => 'تم تسجيل الدخول';

  @override
  String get contentBlockedTitle => 'هذا المحتوى محجوب';

  @override
  String get contentBlockedBody => 'هو محجوب بسبب إعداد المحتوى +18.';

  @override
  String get adultContentTitle => 'المحتوى +18';

  @override
  String get adultContentHint => 'غير متاح لأقل من 18 سنة';

  @override
  String get adultLockedToast => 'غير متاح لأقل من 18 سنة';

  @override
  String get adultConfirmTitle => 'إظهار المحتوى +18؟';

  @override
  String get adultConfirmBody =>
      'سيظهر هذا المحتوى في كل شاشات التطبيق. يمكنك إخفاؤه في أي وقت.';

  @override
  String get settingsSectionPlayer => 'المشغل';

  @override
  String get settingsSectionDownloads => 'التنزيل والتخزين';

  @override
  String get settingsSectionNotifications => 'الإشعارات';

  @override
  String get randomAnimeAction => 'عرض أنمي عشوائي';

  @override
  String get dataSaverTitle => 'توفير البيانات';

  @override
  String get dataSaverOff => 'إيقاف';

  @override
  String get dataSaverMobile => 'عند استخدام بيانات الهاتف فقط';

  @override
  String get dataSaverAlways => 'دائمًا';

  @override
  String get detailsAction => 'التفاصيل';

  @override
  String get addToLibrary => 'إضافة للمكتبة';

  @override
  String get copyTitleAction => 'نسخ الاسم';

  @override
  String get selectAction => 'تحديد';

  @override
  String get selectAll => 'تحديد الكل';

  @override
  String stepOf(int current, int total) {
    return 'الخطوة $current من $total';
  }

  @override
  String selectionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count عنصر محدد',
      many: '$count عنصرًا محددًا',
      few: '$count عناصر محددة',
      two: 'عنصران محددان',
      one: 'عنصر واحد محدد',
      zero: 'لا شيء محدد',
    );
    return '$_temp0';
  }

  @override
  String get deleteSelectedTitle => 'حذف الحلقات المحددة؟';

  @override
  String deleteSelectedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'سيُحذف $count حلقة من هذا الجهاز.',
      many: 'سيُحذف $count حلقة من هذا الجهاز.',
      few: 'ستُحذف $count حلقات من هذا الجهاز.',
      two: 'ستُحذف حلقتان من هذا الجهاز.',
      one: 'ستُحذف حلقة واحدة من هذا الجهاز.',
      zero: 'لن يُحذف شيء.',
    );
    return '$_temp0';
  }

  @override
  String libraryMoved(String section) {
    return 'نُقل إلى $section';
  }

  @override
  String get moveToSection => 'نقل إلى قسم آخر';

  @override
  String get deleteDownloadAction => 'حذف التنزيل';

  @override
  String get continueAction => 'متابعة المشاهدة';

  @override
  String get settingsSectionAbout => 'حول';

  @override
  String get settingsLanguage => 'اللغة';

  @override
  String get languageArabic => 'العربية';

  @override
  String get languageEnglish => 'English';

  @override
  String get settingsTheme => 'السمة';

  @override
  String get themeSystem => 'تلقائي (حسب النظام)';

  @override
  String get themeLight => 'فاتح';

  @override
  String get themeDark => 'داكن';

  @override
  String get settingsAmoled => 'الوضع الأسود';

  @override
  String get settingsAmoledHint => 'موصى به لشاشات AMOLED';

  @override
  String get settingsFontSize => 'حجم الخط';

  @override
  String get fontSizeSmall => 'صغير';

  @override
  String get fontSizeDefault => 'افتراضي';

  @override
  String get fontSizeLarge => 'كبير';

  @override
  String get settingsCardLayout => 'شكل البطاقات';

  @override
  String get cardLayoutList => 'قائمة';

  @override
  String get cardLayoutGrid => 'شبكة';

  @override
  String get settingsDigits => 'الأرقام';

  @override
  String get digitsWestern => 'إنجليزية (0123)';

  @override
  String get digitsArabic => 'عربية (٠١٢٣)';

  @override
  String get settingsDensity => 'كثافة العرض';

  @override
  String get densityComfortable => 'مريح';

  @override
  String get densityCompact => 'مضغوط';

  @override
  String durationMinutesShort(int count) {
    return '$count د';
  }

  @override
  String durationHoursShort(int count) {
    return '$count س';
  }

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '$hours س $minutes د';
  }

  @override
  String get settingsDefaultQuality => 'الجودة الافتراضية';

  @override
  String get qualityHighest => 'الأعلى المتاحة';

  @override
  String get settingsDefaultSpeed => 'السرعة الافتراضية';

  @override
  String get settingsSeekDuration => 'مدة التقديم بالنقر المزدوج';

  @override
  String secondsShort(int seconds) {
    return '‏$seconds ث';
  }

  @override
  String get settingsGestures => 'الإيماءات';

  @override
  String get settingsAutoPlayNext => 'التشغيل التلقائي للحلقة التالية';

  @override
  String get settingsSkipIntro => 'زر تخطّي المقدمة';

  @override
  String get settingsResume => 'الاستئناف من آخر موضع';

  @override
  String get settingsAutoPip => 'صورة داخل صورة تلقائياً';

  @override
  String get settingsSubtitles => 'الترجمة';

  @override
  String get subtitleBackgroundNone => 'بلا خلفية';

  @override
  String get subtitleBackgroundSoft => 'شبه شفافة';

  @override
  String get subtitleBackgroundSolid => 'صلبة';

  @override
  String get subtitlePreview => 'هكذا تظهر الترجمة أثناء المشاهدة';

  @override
  String get subtitleBackgroundLabel => 'الخلفية';

  @override
  String get settingsDownloadQuality => 'جودة التنزيل الافتراضية';

  @override
  String get settingsFallbackQuality => 'الجودة البديلة';

  @override
  String get settingsWifiOnly => 'التنزيل عبر Wi-Fi فقط';

  @override
  String get settingsMaxSpeed => 'السرعة القصوى للتنزيل';

  @override
  String get speedUnlimited => 'غير محدودة';

  @override
  String speedLimit(String speed) {
    return '$speed م.ب/ث';
  }

  @override
  String get settingsConcurrent => 'عدد التنزيلات المتزامنة';

  @override
  String get settingsDeleteAfterWatch => 'حذف الحلقة بعد مشاهدتها';

  @override
  String get settingsShowInGallery => 'إظهار الحلقات في معرض الجهاز';

  @override
  String get downloadRemoved => 'تم حذف الملف من الجهاز';

  @override
  String get settingsStorageUsed => 'المساحة المستخدمة';

  @override
  String get settingsClearCache => 'مسح ذاكرة التخزين المؤقت';

  @override
  String get cacheClearTitle => 'مسح ذاكرة التخزين المؤقت';

  @override
  String get cacheClearBody =>
      'سيتم حذف الصور المؤقتة وبيانات المصادر. لن تتأثر مكتبتك أو تقدّم المشاهدة.';

  @override
  String cacheCleared(String size) {
    return 'تم تحرير $size';
  }

  @override
  String get actionClear => 'مسح';

  @override
  String sizeKb(String value) {
    return '$value ك.ب';
  }

  @override
  String sizeMb(String value) {
    return '$value م.ب';
  }

  @override
  String get settingsNewEpisodes => 'إشعارات الحلقات الجديدة';

  @override
  String get settingsLibraryAlerts => 'إشعارات أعمال مكتبتي';

  @override
  String get settingsQuietHours => 'وقت الهدوء';

  @override
  String get settingsQuietFrom => 'من';

  @override
  String get settingsQuietTo => 'إلى';

  @override
  String get notificationsDenied => 'الإشعارات محظورة من إعدادات النظام';

  @override
  String get openSettingsAction => 'الإعدادات';

  @override
  String get notificationNewEpisodesChannel => 'حلقات جديدة';

  @override
  String get notificationLibraryChannel => 'أعمال مكتبتي';

  @override
  String get settingsCheckUpdates => 'التحقق من التحديثات';

  @override
  String get settingsChangelog => 'سجل التغييرات';

  @override
  String versionLabel(String version) {
    return 'الإصدار $version';
  }

  @override
  String updateAvailableTitle(String version) {
    return 'إصدار جديد متاح';
  }

  @override
  String get updateDownload => 'تحميل';

  @override
  String get upToDate => 'أنت تستخدم أحدث إصدار';

  @override
  String get updateCheckFailed => 'تعذّر التحقق من التحديثات';

  @override
  String get changelogEmpty => 'لا توجد ملاحظات لهذا الإصدار';

  @override
  String get profileSaved => 'تم تحديث الملف الشخصي';

  @override
  String get avatarPickFailed => 'تعذّر اختيار الصورة';

  @override
  String get profilePhoto => 'الصورة الشخصية';

  @override
  String get signOutAction => 'تسجيل الخروج';

  @override
  String get signOutTitle => 'تسجيل الخروج';

  @override
  String get signOutBody => 'هل تريد تسجيل الخروج من حسابك؟';

  @override
  String get signOutUnsyncedBody =>
      'هناك تغييرات لم تتم مزامنتها وستُفقد عند تسجيل الخروج.';

  @override
  String get downloadsTitle => 'التنزيلات';

  @override
  String get downloadsTabActive => 'قيد التنزيل';

  @override
  String get downloadsTabCompleted => 'المكتملة';

  @override
  String get downloadAction => 'تنزيل';

  @override
  String get downloadAll => 'تنزيل الكل';

  @override
  String get downloadAllTitle => 'تنزيل كل الحلقات؟';

  @override
  String downloadAllBody(int count) {
    return 'ستُنزّل $count حلقة من النطاق المحدد بجودة التنزيل الافتراضية.';
  }

  @override
  String get downloadNext => 'الحلقة التالية';

  @override
  String get downloadNextThree => 'الحلقات الثلاث التالية';

  @override
  String get downloadNextFive => 'الحلقات الخمس التالية';

  @override
  String get downloadRemaining => 'كل الحلقات المتبقية';

  @override
  String get downloadPause => 'إيقاف مؤقت';

  @override
  String get downloadResume => 'استئناف';

  @override
  String get downloadCancel => 'إلغاء التنزيل';

  @override
  String get downloadDelete => 'حذف التنزيل';

  @override
  String get downloadPlay => 'تشغيل';

  @override
  String get downloadPausedAll => 'أُوقف كل التنزيلات';

  @override
  String get downloadsPauseAll => 'إيقاف الكل';

  @override
  String get downloadsResumeAll => 'استئناف الكل';

  @override
  String get downloadQueued => 'في الانتظار';

  @override
  String get downloadPaused => 'متوقف';

  @override
  String get downloadFailed => 'تعذّر إكمال التنزيل';

  @override
  String get downloadCorrupt => 'الملف تالف';

  @override
  String get downloadRedownload => 'إعادة التنزيل';

  @override
  String get downloadUnavailable => 'هذا العمل غير متاح للتنزيل حالياً';

  @override
  String get downloadStorageFull => 'لا توجد مساحة كافية لبدء التنزيل';

  @override
  String get downloadPausedOffWifi =>
      'أُوقف التنزيل مؤقتاً حتى تعود إلى شبكة Wi-Fi';

  @override
  String get downloadStartFailed => 'تعذّر بدء التنزيل';

  @override
  String get downloadStarted => 'بدأ التنزيل';

  @override
  String get downloadsEmptyActive => 'لا يوجد تنزيل في هذه اللحظة';

  @override
  String get downloadsEmptyCompleted => 'لم تنزّل أي حلقة بعد';

  @override
  String downloadsStorageSummary(String used, String free) {
    return '$used مستخدمة من التنزيلات • $free متاحة';
  }

  @override
  String downloadsGroupCount(int count, String size) {
    return '$count حلقة • $size';
  }

  @override
  String downloadEpisodeLine(int number, String quality) {
    return 'الحلقة $number • $quality';
  }

  @override
  String downloadOfTotal(String done, String total) {
    return '$done من $total';
  }

  @override
  String downloadSpeedLabel(String speed) {
    return '$speed/ث';
  }

  @override
  String get downloadDeleteGroupTitle => 'حذف حلقات هذا العمل؟';

  @override
  String downloadDeleteGroupBody(int count, String title) {
    return 'ستُحذف $count حلقة من «$title» من التنزيلات.';
  }

  @override
  String get downloadsDeleteAllTitle => 'حذف كل التنزيلات؟';

  @override
  String get downloadsDeleteAllBody =>
      'ستُحذف كل الحلقات المنزّلة. تبقى مكتبتك وسجل المشاهدة كما هما.';

  @override
  String get downloadDeleted => 'حُذف التنزيل';

  @override
  String get downloadUndo => 'تراجع';

  @override
  String get downloadRetry => 'إعادة المحاولة';

  @override
  String get downloadOfflineReady => 'متاح دون اتصال';

  @override
  String get downloadNotificationChannel => 'التنزيلات';

  @override
  String get settingsDeleteAllDownloads => 'حذف كل التنزيلات';

  @override
  String get profileTitle => 'الملف الشخصي';

  @override
  String get accountInfoSection => 'معلومات الحساب';

  @override
  String get accountSettingsSection => 'إعدادات الحساب';

  @override
  String get displayNameLabel => 'الاسم الظاهر';

  @override
  String get usernameLabel => 'اسم المستخدم';

  @override
  String get emailLabel => 'البريد الإلكتروني';

  @override
  String get ageLabel => 'السن';

  @override
  String get monthJanuary => 'يناير';

  @override
  String get monthFebruary => 'فبراير';

  @override
  String get monthMarch => 'مارس';

  @override
  String get monthApril => 'أبريل';

  @override
  String get monthMay => 'مايو';

  @override
  String get monthJune => 'يونيو';

  @override
  String get monthJuly => 'يوليو';

  @override
  String get monthAugust => 'أغسطس';

  @override
  String get monthSeptember => 'سبتمبر';

  @override
  String get monthOctober => 'أكتوبر';

  @override
  String get monthNovember => 'نوفمبر';

  @override
  String get monthDecember => 'ديسمبر';

  @override
  String get confirmAction => 'تأكيد';

  @override
  String get birthDateTooYoung => 'العمر الأدنى 13 سنة — اختر تاريخاً أقدم';

  @override
  String get birthDateLockedToast => 'لا يمكن تغيير تاريخ الميلاد';

  @override
  String get countryLockedToast => 'لا يمكن تغيير الدولة';

  @override
  String get birthDateCountryImmutableTitle =>
      'لا يمكن تغيير تاريخ الميلاد والدولة بعد الحفظ';

  @override
  String get birthDateCountryImmutableBody =>
      'راجع التاريخ والدولة قبل التأكيد، فهما لا يُعدّلان لاحقاً.';

  @override
  String get countryLabel => 'الدولة';

  @override
  String get appLanguageLabel => 'اللغة المفضلة';

  @override
  String get joinedLabel => 'تاريخ الانضمام';

  @override
  String get notSet => 'غير محدد';

  @override
  String ageYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count سنة',
      many: '$count سنة',
      few: '$count سنوات',
      two: 'سنتان',
      one: 'سنة واحدة',
      zero: 'أقل من سنة',
    );
    return '$_temp0';
  }

  @override
  String get agePickerTitle => 'اختر السن';

  @override
  String get countryPickerTitle => 'اختر الدولة';

  @override
  String get searchCountry => 'ابحث عن دولة';

  @override
  String get saveChanges => 'حفظ';

  @override
  String get changePasswordTitle => 'تغيير كلمة المرور';

  @override
  String get currentPasswordLabel => 'كلمة المرور الحالية';

  @override
  String get newPasswordLabel => 'كلمة المرور الجديدة';

  @override
  String get confirmPasswordLabel => 'تأكيد كلمة المرور';

  @override
  String get passwordUpdated => 'تم تغيير كلمة المرور';

  @override
  String get linkingTitle => 'الربط';

  @override
  String get linkedStatus => 'مرتبط';

  @override
  String get googleProviderLabel => 'جوجل';

  @override
  String get emailProviderLabel => 'البريد الإلكتروني';

  @override
  String get linkAction => 'ربط';

  @override
  String get providerLinked => 'تم ربط الحساب';

  @override
  String get syncLabel => 'المزامنة';

  @override
  String get deleteAccountAction => 'حذف الحساب';

  @override
  String get deleteAccountTitle => 'حذف حسابك؟';

  @override
  String get deleteAccountBody =>
      'سيُحذف حسابك وبياناته من هذا الجهاز نهائياً.';

  @override
  String get deleteAccountFieldLabel => 'اكتب الكلمة للتأكيد';

  @override
  String get deleteAccountMismatch => 'الكلمة غير مطابقة.';

  @override
  String get accountDeleted => 'تم حذف الحساب';

  @override
  String get chooseFromGallery => 'اختيار من المعرض';

  @override
  String get removePhoto => 'إزالة الصورة';

  @override
  String get photoRemoved => 'أُزيلت الصورة';

  @override
  String get guestProfileBody =>
      'سجّل الدخول لحفظ مكتبتك ووأنميcatك على كل أجهزتك.';

  @override
  String get guestSyncPromptTitle => 'المزامنة تتطلب حساباً';

  @override
  String get guestSyncPromptBody =>
      'أنشئ حساباً لمزامنة مكتبتك وتقدم المشاهدة والإحصائيات عبر أجهزتك.';

  @override
  String get continueWatchingSection => 'تابع المشاهدة';

  @override
  String continueNextEpisode(int number) {
    return 'الحلقة التالية $number';
  }

  @override
  String continueEpisodeRemaining(int number, int minutes) {
    return 'الحلقة $number • متبقٍ $minutes د';
  }

  @override
  String get continueRemove => 'إزالة من تابع المشاهدة';

  @override
  String get continueRemoved => 'أُزيلت من تابع المشاهدة';

  @override
  String get actionFailed => 'تعذّر إتمام الإجراء';

  @override
  String get markWatchedAction => 'تعليم كمُشاهدة';

  @override
  String get librarySearchHint => 'ابحث في مكتبتك';

  @override
  String get librarySearchEmpty => 'لا شيء يطابق بحثك';

  @override
  String get sortByTitle => 'ترتيب';

  @override
  String get sortLastUpdated => 'آخر تحديث';

  @override
  String get sortDateAdded => 'تاريخ الإضافة';

  @override
  String get sortAlphabeticalLabel => 'أبجدياً';

  @override
  String get sortTopRatedLabel => 'الأعلى تقييماً';

  @override
  String get sortAscending => 'تصاعدي';

  @override
  String get sortDescending => 'تنازلي';

  @override
  String get recentSearchesTitle => 'عمليات البحث الأخيرة';

  @override
  String get clearAllSearches => 'مسح الكل';

  @override
  String get removeSearchAction => 'إزالة';

  @override
  String updateAvailableBody(String version) {
    return 'أنيلورد $version جاهز بإصلاحات وتحسينات.';
  }

  @override
  String get updateRequiredTitle => 'التحديث مطلوب';

  @override
  String updateRequiredBody(String version) {
    return 'هذا الإصدار لم يعد قادراً على تحميل المحتوى. حدّث إلى أنيلورد $version للمتابعة.';
  }

  @override
  String get updateNowAction => 'تحديث';

  @override
  String get updateLaterAction => 'لاحقاً';

  @override
  String get newVersionTitle => 'إصدار جديد متاح';

  @override
  String get updateSheetTitle => 'تحديث جديد متاح';

  @override
  String get updateSheetSubtitle => 'نسخة أحدث من أنيلورد جاهزة للتنزيل.';

  @override
  String get updateCurrentVersion => 'النسخة الحالية';

  @override
  String get updateNewVersion => 'النسخة الجديدة';

  @override
  String get updateSizeLabel => 'حجم التحديث';

  @override
  String get updateHighlightsTitle => 'الجديد في هذا الإصدار';

  @override
  String get updateHighlightsFallback =>
      'إصلاحات وتحسينات في السرعة والاستقرار.';

  @override
  String get updateDownloadingLabel => 'جارٍ التنزيل';

  @override
  String updateDownloadPercent(int percent) {
    return '$percent%';
  }

  @override
  String get updateDownloadFailed =>
      'تعذّر تنزيل التحديث. تحقق من اتصالك ثم أعد المحاولة.';

  @override
  String get updateInstallNow => 'تثبيت التحديث';

  @override
  String get updateReadyToInstall =>
      'اكتمل التنزيل. أكمل التثبيت من نافذة النظام.';

  @override
  String get updateOpenPage => 'فتح صفحة الإصدار';

  @override
  String get updateNotificationTitle => 'تحديث جديد متاح';

  @override
  String updateNotificationBody(String version) {
    return 'أنيلورد $version متاح الآن. اضغط لتنزيله وتثبيته.';
  }

  @override
  String get updateNotificationChannel => 'تحديثات التطبيق';

  @override
  String get playerFailedTitle => 'تعذّر تشغيل هذه الحلقة';

  @override
  String get playerFailedBody =>
      'أعد المحاولة، أو اختر خادماً آخر من صفحة التفاصيل.';

  @override
  String get routeFailedTitle => 'هذه الصفحة غير متاحة';

  @override
  String get routeFailedBody => 'الرابط غير صالح. ارجع ثم أعد المحاولة.';

  @override
  String get backToHome => 'العودة للرئيسية';

  @override
  String get librarySaveFailed => 'تعذّر الحفظ في المكتبة';

  @override
  String get notificationsTitle => 'الإشعارات';

  @override
  String get notificationsMarkAllRead => 'تعليم الكل كمقروء';

  @override
  String get notificationsClearAllTitle => 'مسح كل الإشعارات؟';

  @override
  String get notificationsClearAllBody =>
      'ستُفرَّغ القائمة بالكامل. لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get notificationsToday => 'اليوم';

  @override
  String get notificationsYesterday => 'أمس';

  @override
  String get notificationsOlder => 'أقدم';

  @override
  String get notificationsEmpty => 'لا إشعارات بعد';

  @override
  String get downloadPreparing => 'جارٍ التحضير';

  @override
  String get downloadWaitingWifi => 'بانتظار Wi-Fi';

  @override
  String downloadEtaMinutes(int minutes) {
    return 'متبقٍ $minutes د';
  }

  @override
  String get settingsDownloadNotifications => 'إشعارات التنزيل';

  @override
  String get settingsAutoResume => 'استئناف التنزيلات تلقائياً';

  @override
  String get downloadSelectEpisodes => 'اختيار الحلقات';

  @override
  String get downloadSelectAll => 'الكل';

  @override
  String get downloadSelectUnwatched => 'غير المُشاهدة';

  @override
  String get downloadSelectCurrentRange => 'النطاق الحالي';

  @override
  String get downloadSelectFromTo => 'من – إلى';

  @override
  String downloadSelectedCount(int count) {
    return 'تنزيل ($count)';
  }

  @override
  String get downloadSelectTitle => 'اختيار الحلقات';

  @override
  String get downloadSelectQuality => 'الجودة';

  @override
  String episodeAvailableBanner(int number) {
    return 'الحلقة $number متوفرة الآن 🎉🎉';
  }

  @override
  String get movieAvailableBanner => 'فيلم متوفر الآن 🎉🎉';

  @override
  String get notificationFromLibrary => 'من مكتبتك';

  @override
  String notificationsEpisodeGroup(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count حلقات جديدة',
      many: '$count حلقة جديدة',
      few: '$count حلقات جديدة',
      two: 'حلقتان جديدتان',
      one: 'حلقة جديدة',
      zero: 'لا حلقات جديدة',
    );
    return '$_temp0';
  }

  @override
  String get timeNow => 'الآن';

  @override
  String timeMinutesAgo(int minutes) {
    return 'قبل $minutes د';
  }

  @override
  String timeHoursAgo(int hours) {
    return 'قبل $hours س';
  }

  @override
  String timeDaysAgo(int days) {
    return 'قبل $days ي';
  }

  @override
  String get notificationDeleted => 'تم حذف الإشعار';

  @override
  String get setupLanguageTitle => 'اختر لغتك';

  @override
  String get setupAppearanceTitle => 'كيف تفضّل المظهر؟';

  @override
  String get setupContentTitle => 'ماذا تحب أن تشاهد؟';

  @override
  String get setupNotificationsTitle => 'تنبيهات الحلقات الجديدة';

  @override
  String get setupNotificationsCard => 'أبلغني عند نزول حلقة جديدة';

  @override
  String get setupLater => 'يمكنك تغيير ذلك لاحقاً من الإعدادات.';

  @override
  String get setupPermissionsAction => 'مراجعة الصلاحيات';

  @override
  String get setupNext => 'التالي';

  @override
  String get setupBack => 'رجوع';

  @override
  String get setupStart => 'ابدأ';

  @override
  String get setupBlack => 'أسود';

  @override
  String get contentTitle => 'المحتوى';

  @override
  String get contentAll => 'الكل';

  @override
  String get contentAnime => 'أنمي';

  @override
  String get contentDubbed => 'أنمي مدبلج';

  @override
  String get contentUnavailable => 'غير متاح';

  @override
  String get detailsUnavailableTitle => 'هذا العمل لم يعد متاحاً';

  @override
  String get detailsUnavailableBody =>
      'بقي في مكتبتك وسجلك، لكنه لم يعد متوفراً للمشاهدة.';

  @override
  String get sourceHealthTitle => 'فحص المصادر';

  @override
  String get sourceHealthRun => 'تشغيل الفحص';

  @override
  String get sourceHealthCopy => 'نسخ التقرير';

  @override
  String get sourceHealthCopied => 'تم نسخ التقرير';

  @override
  String get sourceHealthEmpty => 'شغّل الفحص أولاً';

  @override
  String get sourceHealthHint =>
      'فحص سريع لكل مصدر مع الزمن والنتيجة. لا يحتوي التقرير على بيانات شخصية.';

  @override
  String get privacyTitle => 'الخصوصية والأمان';

  @override
  String get termsTitle => 'الشروط والأحكام';

  @override
  String get settingsApply => 'تطبيق';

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
    return '$value ج.ب';
  }

  @override
  String get saveAction => 'حفظ';

  @override
  String get downloadNameLabel => 'اسم الملف';

  @override
  String get downloadNameForAll => 'اسم كل الحلقات';

  @override
  String get downloadRenameAction => 'إعادة تسمية';

  @override
  String get downloadApproximate => '≈';

  @override
  String downloadTotalLine(String size) {
    return 'الإجمالي $size';
  }

  @override
  String downloadFreeSpace(String free) {
    return 'متاح $free';
  }

  @override
  String downloadEpisodesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count حلقة',
      many: '$count حلقة',
      few: '$count حلقات',
      two: 'حلقتان',
      one: 'حلقة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get diagnosticsTitle => 'التشخيص';

  @override
  String get diagnosticsHint =>
      'سجل داخلي للحالات والأخطاء والزمن، لا يحتوي على أسماء المصادر أو عناوينها.';

  @override
  String get diagnosticsExport => 'تصدير السجل';

  @override
  String get diagnosticsClear => 'مسح السجل';

  @override
  String get diagnosticsCleared => 'تم مسح السجل';

  @override
  String get diagnosticsEmpty => 'لا يوجد سجل بعد';

  @override
  String get diagnosticsExportFailed => 'تعذّر تصدير السجل';

  @override
  String get titleCopied => 'نُسخ الاسم';

  @override
  String get permissionsTitle => 'قبل أن نبدأ';

  @override
  String permissionsStep(int step, int total) {
    return 'الصلاحية $step من $total';
  }

  @override
  String get permissionsAllow => 'السماح';

  @override
  String get permissionsOpenSettings => 'فتح الإعدادات';

  @override
  String get permissionsLater => 'لاحقاً';

  @override
  String get permissionsDenied =>
      'لم يُمنح الإذن، يمكنك تفعيله من إعدادات الجهاز';

  @override
  String get permissionNotificationsTitle => 'الإشعارات';

  @override
  String get permissionNotificationsBody =>
      'حتى يظهر تنزيل الحلقات وتقدّمه في لوحة إشعارات جهازك، وتصلك الحلقات الجديدة.';

  @override
  String get permissionStorageTitle => 'التخزين';

  @override
  String get permissionStorageBody =>
      'لحفظ الحلقات المنزّلة في ذاكرة الجهاز وقراءتها دون إنترنت.';

  @override
  String get permissionBackgroundTitle => 'العمل في الخلفية';

  @override
  String get permissionBackgroundBody =>
      'ليكمل التنزيل وفحص الحلقات الجديدة بينما التطبيق في الخلفية.';

  @override
  String get permissionBatteryTitle => 'تحسين البطارية';

  @override
  String get permissionBatteryBody =>
      'استثناء التطبيق من تحسين البطارية يمنع النظام من قطع التنزيل الطويل.';

  @override
  String get permissionMicrophoneTitle => 'الميكروفون';

  @override
  String get permissionMicrophoneBody =>
      'لبحث الصوت. اختياري — يُخفى البحث الصوتي إن لم يُمنح.';

  @override
  String get watchStatsTitle => 'إحصائياتي';

  @override
  String get watchStatsQuickLabel => 'وقت المشاهدة';

  @override
  String get watchStatsEpisodesLabel => 'حلقة';

  @override
  String get watchStatsStreakLabel => 'أيام متتالية';

  @override
  String get watchStatsThisWeek => 'هذا الأسبوع';

  @override
  String get watchStatsThisMonth => 'هذا الشهر';

  @override
  String get watchStatsAllTime => 'كل الوقت';

  @override
  String get watchStatsWatchTime => 'وقت المشاهدة';

  @override
  String get watchStatsEpisodesWatched => 'الحلقات المشاهدة';

  @override
  String get watchStatsCompleted => 'الأعمال المكتملة';

  @override
  String get watchStatsInProgress => 'الأعمال الجارية';

  @override
  String watchStatsLongestStreak(Object days) {
    return 'أطول سلسلة: $days يوم';
  }

  @override
  String get watchStatsEmpty => 'لا توجد مشاهدات في هذه الفترة';

  @override
  String get watchStatsAveragePerDay => 'متوسط يومي';

  @override
  String get watchStatsMostWatchedTime => 'أكثر وقت تشاهد فيه';

  @override
  String get watchStatsMostActiveDay => 'أكثر يوم نشاطاً';

  @override
  String get watchStatsMorning => 'صباحاً (5–12)';

  @override
  String get watchStatsAfternoon => 'ظهراً (12–17)';

  @override
  String get watchStatsEvening => 'مساءً (17–21)';

  @override
  String get watchStatsNight => 'ليلاً (21–5)';

  @override
  String get watchStatsOther => 'أخرى';

  @override
  String get watchStatsTopGenre => 'النوع المفضل';

  @override
  String get watchStatsMostWatched => 'الأكثر مشاهدة';

  @override
  String get emailVerificationTitle => 'تحقق من بريدك';

  @override
  String emailVerificationBody(String email) {
    return 'أرسلنا رابطاً إلى $email. افتحه للتحقق من حسابك، ثم عد إلى هنا.';
  }

  @override
  String get emailVerificationSent => 'أُرسل بريد التحقق';

  @override
  String get emailVerificationResend => 'إعادة إرسال بريد التحقق';

  @override
  String get reportProblemTitle => 'الإبلاغ عن مشكلة';

  @override
  String get reportProblemHint => 'صف ما حدث…';

  @override
  String get reportProblemSubmit => 'إرسال';

  @override
  String get reportProblemAction => 'الإبلاغ عن مشكلة';

  @override
  String get reportProblemSuccess => 'شكراً، وصلنا بلاغك';

  @override
  String get reportProblemLimitReached => 'وصلت للحد اليومي للبلاغات';

  @override
  String get reportProblemSignInRequired => 'سجّل الدخول للإبلاغ';

  @override
  String get usernameTooShort => 'قصير (3 أحرف على الأقل)';

  @override
  String get usernameTooLong => 'طويل (20 حرفًا كحد أقصى)';

  @override
  String get usernameMustStartWithLetter => 'يجب أن يبدأ بحرف';

  @override
  String get usernameInvalidChars => 'أحرف غير مسموح بها';

  @override
  String get usernameReserved => 'اسم محجوز';

  @override
  String get usernameRepeatedSeparators => 'لا تكرر النقطة أو الشرطة السفلية';

  @override
  String get usernameTrailingSeparator => 'لا ينتهي بنقطة أو شرطة سفلية';

  @override
  String get usernameBlocked => 'هذا الاسم غير مناسب';

  @override
  String get usernameCheckFailed => 'تعذّر التحقق';

  @override
  String get authDisplayNameTooShort => 'الاسم قصير (حرفان على الأقل)';

  @override
  String get authDisplayNameTooLong => 'الاسم طويل (30 حرفاً كحد أقصى)';

  @override
  String get authErrorGoogleSignIn => 'تعذر تسجيل الدخول بجوجل. حاول مجددًا.';

  @override
  String get authErrorGoogleConfig =>
      'إعداد تسجيل الدخول بجوجل غير صحيح في هذا الإصدار. تأكد من تحديث التطبيق من المصدر الرسمي.';

  @override
  String get authErrorGoogleNetwork =>
      'تعذّر الوصول إلى جوجل. تحقق من اتصالك ثم حاول مجددًا.';

  @override
  String get authErrorGoogleToken =>
      'لم يصدر جوجل بيانات الدخول. حدّث خدمات جوجل بلاي ثم حاول مجددًا.';

  @override
  String authErrorUsernameCooldown(String date) {
    return 'يمكنك تغيير اسم المستخدم بدءًا من $date.';
  }

  @override
  String get authErrorAgeRestricted => 'يجب أن يكون عمرك ١٣ سنة على الأقل.';

  @override
  String get authErrorDifferentCredential =>
      'هذا البريد مسجّل بطريقة دخول أخرى. سجّل بكلمة المرور ثم اربط جوجل.';

  @override
  String get authErrorEmailNotVerified => 'تحقّق من بريدك الإلكتروني أولاً.';

  @override
  String get authErrorPlayServices =>
      'خدمات جوجل بلاي غير متوفرة أو تحتاج تحديثًا.';

  @override
  String get authErrorTooManyRequests =>
      'محاولات كثيرة. انتظر قليلاً ثم حاول مجددًا.';

  @override
  String get authErrorOperationNotAllowed => 'هذه الطريقة غير مفعّلة حاليًا.';

  @override
  String get authErrorUserDisabled => 'تم إيقاف هذا الحساب. تواصل مع الدعم.';

  @override
  String get authErrorRequiresRecentLogin =>
      'سجّل الدخول مرة أخرى لإتمام هذه الخطوة.';

  @override
  String get authOfflineNotice =>
      'لا يوجد اتصال بالإنترنت. تحقق من اتصالك للمتابعة.';

  @override
  String get authSessionEnded => 'انتهت جلستك. سجّل الدخول مرة أخرى.';

  @override
  String get authNext => 'التالي';

  @override
  String get photoLabel => 'الصورة';

  @override
  String get photoChooseOptional => 'اختيار صورة (اختياري)';

  @override
  String get skipAction => 'تخطّي';

  @override
  String get birthDateChoose => 'اختيار تاريخ الميلاد';

  @override
  String get labelCountry => 'الدولة';

  @override
  String get cropImageTitle => 'قص الصورة';

  @override
  String get photoTooLarge => 'تعذّر ضغط الصورة';

  @override
  String get registerDiscardTitle => 'إنهاء التسجيل؟';

  @override
  String get registerDiscardBody =>
      'ستفقد ما أدخلته هنا. يمكنك المتابعة لاحقاً بتسجيل الدخول بالبريد نفسه.';

  @override
  String get discardAction => 'إنهاء';

  @override
  String get emailChangeTitle => 'تغيير البريد الإلكتروني';

  @override
  String get emailVerificationNewEmail => 'البريد الجديد';

  @override
  String get emailVerificationOpenMail => 'فتح البريد';

  @override
  String emailVerificationResendIn(int seconds) {
    return 'إعادة الإرسال خلال $seconds ثانية';
  }

  @override
  String get emailVerificationChangeEmail => 'تغيير البريد';

  @override
  String get emailVerificationChangeSent =>
      'أُرسل رابط التحقق إلى البريد الجديد';

  @override
  String get emailVerificationCheckNow => 'تحققت الآن';

  @override
  String get emailVerificationWaiting => 'بانتظار تأكيد التحقق…';

  @override
  String get emailVerificationDone => 'تم التحقق من بريدك';

  @override
  String get emailVerificationPending =>
      'لم يتم التحقق بعد — افتح الرابط في رسالة البريد';

  @override
  String get emailVerificationOffline =>
      'تعذّر الاتصال — تحقق من الشبكة وأعد المحاولة';

  @override
  String emailVerificationRetryIn(int seconds) {
    return 'إعادة المحاولة خلال $seconds';
  }

  @override
  String get sendAction => 'إرسال';

  @override
  String get syncStatusSynced => 'تمت المزامنة';

  @override
  String get syncStatusSyncing => 'جارٍ المزامنة…';

  @override
  String get syncStatusOffline => 'غير متصل';

  @override
  String get syncStatusOff => 'المزامنة موقوفة';

  @override
  String get linkEmailBody =>
      'أضف كلمة مرور لهذا البريد حتى تعمل أيضاً بتسجيل الدخول بالبريد.';

  @override
  String get emailChangeBody =>
      'سنرسل رابط تحقق إلى البريد الجديد. يبقى بريدك الحالي فعّالاً حتى تتحقق منه.';

  @override
  String get deleteAccountProgressing => 'جارٍ حذف الحساب…';

  @override
  String get authLinkGoogleTitle => 'ربط جوجل بالحساب';

  @override
  String authLinkGoogleBody(String email) {
    return 'هذا البريد مسجّل بكلمة مرور. أدخل كلمة المرور لربط جوجل.';
  }

  @override
  String get editDisplayNameTitle => 'تعديل الاسم الظاهر';

  @override
  String get editUsernameTitle => 'تعديل اسم المستخدم';

  @override
  String get displayNameUpdated => 'تم تحديث الاسم الظاهر';

  @override
  String get usernameUpdated => 'تم تحديث اسم المستخدم';

  @override
  String get okAction => 'حسناً';

  @override
  String get countdownDays => 'يوم';

  @override
  String get countdownHours => 'ساعة';

  @override
  String get countdownMinutes => 'دقيقة';

  @override
  String get countdownSeconds => 'ثانية';

  @override
  String nextChangeDate(String date) {
    return 'يمكنك التغيير في $date';
  }

  @override
  String authErrorDisplayNameCooldown(String date) {
    return 'يمكنك تغيير الاسم الظاهر بدءًا من $date.';
  }

  @override
  String get syncStatusIdle => 'بانتظار المزامنة';

  @override
  String get syncStatusError => 'تعذّرت المزامنة';

  @override
  String get syncStatusThrottled => 'مزامنة مخففة';

  @override
  String get syncDiagnosticsTitle => 'تقرير المزامنة';

  @override
  String get syncDiagnosticsSummary => 'الملخص';

  @override
  String get syncDiagnosticsDay => 'اليوم';

  @override
  String get syncDiagnosticsState => 'الحالة';

  @override
  String get syncDiagnosticsReads => 'قراءات اليوم';

  @override
  String get syncDiagnosticsWrites => 'كتابات اليوم';

  @override
  String get syncDiagnosticsCollections => 'المجموعات (منذ البدء / اليوم)';

  @override
  String get syncDiagnosticsCursors => 'المؤشرات';

  @override
  String get syncDiagnosticsOutbox => 'حجم قائمة الانتظار';

  @override
  String get syncDiagnosticsListeners => 'المستمعون المتصلون';

  @override
  String get syncDiagnosticsLastFullRead => 'آخر قراءة كاملة';

  @override
  String get syncDiagnosticsSafetyValve => 'مرات تفعيل صمام الأمان';

  @override
  String get syncDiagnosticsNone => 'لا شيء';

  @override
  String get syncModeTitle => 'وضع المزامنة';

  @override
  String get syncModeSubtitle => 'اختر كيف تُزامن بيانات هذا الجهاز مع حسابك';

  @override
  String get syncModeOff => 'إيقاف المزامنة';

  @override
  String get syncModeOffHint =>
      'إيقاف الرفع والتنزيل والمستمعات مع بقاء بياناتك المحلية كما هي';

  @override
  String get syncModeInstant => 'فورية (الافتراضي)';

  @override
  String get syncModeInstantHint =>
      'تغييراتك تصل فوراً وتصل تغييرات الأجهزة الأخرى مباشرة';

  @override
  String get syncModeHourly => 'كل ساعة';

  @override
  String get syncModeSixHours => 'كل ٦ ساعات';

  @override
  String get syncModeDaily => 'كل يوم';

  @override
  String get syncModeChanged => 'تم تغيير وضع المزامنة';

  @override
  String get syncLastTimeTitle => 'آخر مزامنة ناجحة';

  @override
  String get syncNever => 'لم تتم بعد';

  @override
  String get syncPendingTitle => 'تغييرات معلّقة';

  @override
  String syncPendingCount(int count) {
    return '$count';
  }

  @override
  String get syncNowAction => 'مزامنة الآن';

  @override
  String get syncNowSuccess => 'تمت المزامنة';

  @override
  String get syncNowFailed => 'تعذّرت المزامنة';

  @override
  String get syncModeScheduledHint =>
      'التغييرات تُحفظ محلياً وتُرفع وتُنزّل في الوقت المحدد';

  @override
  String get authErrorPermissionDenied =>
      'تعذّر حفظ البيانات بسبب صلاحيات الحساب. حدّث التطبيق أو تحقق من إعدادات Firestore.';

  @override
  String get authErrorWrongPassword =>
      'كلمة المرور غير صحيحة. تحقق منها وحاول مجددًا.';

  @override
  String get authErrorExpiredLink =>
      'انتهت صلاحية الرابط أو تم استخدامه. اطلب رابطًا جديدًا.';

  @override
  String get completionContinue => 'متابعة';

  @override
  String get completionFinish => 'إنهاء';

  @override
  String get completionUsernameTitle => 'اختر اسم المستخدم';

  @override
  String get completionDisplayTitle => 'الاسم الظاهر';

  @override
  String get completionBirthTitle => 'تاريخ الميلاد';

  @override
  String get completionCountryTitle => 'الدولة';

  @override
  String get completionPhotoChange => 'تغيير الصورة';

  @override
  String get completionPhotoRemove => 'إزالة الصورة';

  @override
  String get completionSignOutConfirmTitle => 'تسجيل الخروج؟';

  @override
  String get completionSignOutConfirmBody =>
      'إذا خرجت الآن سيبقى حسابك ناقصًا، وسنطلب منك إكمال الملف عند الدخول مرة أخرى.';

  @override
  String get unlinkAction => 'إلغاء الربط';

  @override
  String unlinkProviderTitle(String provider) {
    return 'إلغاء ربط $provider؟';
  }

  @override
  String unlinkProviderBody(String provider) {
    return 'لن تتمكن بعد الآن من استخدام $provider للدخول إلى هذا الحساب.';
  }

  @override
  String get providerUnlinked => 'أُلغي ربط المزوّد';

  @override
  String get backToTopTooltip => 'العودة إلى الأعلى';

  @override
  String get settingsGroupWatch => 'المشاهدة';

  @override
  String get settingsGroupApp => 'التطبيق';

  @override
  String get settingsGroupOther => 'أخرى';

  @override
  String get settingsSectionPrivacy => 'الخصوصية والأمان';

  @override
  String get settingsSectionHelp => 'المساعدة';

  @override
  String get settingsHelpGuide => 'دليل الاستخدام';

  @override
  String get settingsHelpFaq => 'الأسئلة الشائعة';

  @override
  String get settingsHelpGuideHint => 'كيف تشاهد وتنزّل وتحفظ أعمالك';

  @override
  String get settingsReset => 'إعادة ضبط الإعدادات';

  @override
  String get settingsResetTitle => 'إعادة ضبط الإعدادات؟';

  @override
  String get settingsResetBody =>
      'ستعود خيارات المظهر واللغة والمشغّل والتنزيل والإشعارات إلى الافتراضي. تبقى مكتبتك وتنزيلاتك وحسابك كما هي.';

  @override
  String get settingsResetDone => 'أُعيد ضبط الإعدادات';

  @override
  String get helpContactTitle => 'تواصل معنا';

  @override
  String helpContactBody(Object email) {
    return 'لم تجد إجابة؟ راسلنا على $email.';
  }

  @override
  String get offlineStrip => 'لا يوجد اتصال بالإنترنت — نعرض المحتوى المحفوظ.';

  @override
  String get newBadge => 'جديد';

  @override
  String get playerLoading => 'جارٍ تحضير الحلقة…';

  @override
  String get playbackErrorOffline => 'لا يوجد اتصال بالإنترنت';

  @override
  String get playbackErrorNoLinks => 'لا توجد روابط متاحة لهذه الحلقة';

  @override
  String get playbackErrorGeo => 'هذه الحلقة غير متاحة في منطقتك';

  @override
  String get playbackErrorExpired => 'انتهت صلاحية الرابط، حاول مجددًا';

  @override
  String get playbackErrorDecode => 'تعذّر فك ترميز الفيديو';

  @override
  String get playbackErrorServer => 'تعذّر الاتصال بالسيرفر';

  @override
  String get moreTooltip => 'المزيد';

  @override
  String get episodesTooltip => 'الحلقات';

  @override
  String get rotationLockOn => 'قفل التدوير مفعّل';

  @override
  String get rotationLockOff => 'قفل التدوير متوقف';

  @override
  String get screenshotTooltip => 'لقطة شاشة';

  @override
  String get screenshotSaved => 'حُفظت الصورة';

  @override
  String get screenshotFailed => 'تعذّر حفظ اللقطة';

  @override
  String get settingsSectionServer => 'السيرفر';

  @override
  String get settingsSectionAudio => 'الصوت';

  @override
  String get settingsSectionPicture => 'الصورة';

  @override
  String get settingsSectionOptions => 'خيارات';

  @override
  String get autoQualitySmart => 'جودة تلقائية ذكية';

  @override
  String get fallbackQuality => 'الجودة الاحتياطية';

  @override
  String get audioTracks => 'المسارات الصوتية';

  @override
  String get audioTrackDefault => 'المسار الافتراضي';

  @override
  String get loudnessNormalize => 'تطبيع الصوت';

  @override
  String get dialogueBoost => 'تقوية الحوار';

  @override
  String get aspectFit => 'ملاءمة';

  @override
  String get aspect169 => '16:9';

  @override
  String get aspect43 => '4:3';

  @override
  String get nightFilter => 'الفلتر الدافئ';

  @override
  String get skipOutro => 'تخطّي النهاية';

  @override
  String get lastEpisode => 'الحلقة الأخيرة';

  @override
  String nextCardStartsIn(int seconds) {
    return 'بعد $seconds ث';
  }

  @override
  String get episodesPanelTitle => 'الحلقات';

  @override
  String get jumpToEpisodeHint => 'رقم الحلقة';

  @override
  String seasonLabel(int number) {
    return 'الموسم $number';
  }

  @override
  String get allSeasons => 'كل المواسم';

  @override
  String get watchedStatus => 'تمت المشاهدة';

  @override
  String get watchingStatus => 'جارٍ المشاهدة';

  @override
  String get downloadedStatus => 'مُحمّلة';

  @override
  String get currentStatus => 'الحالية';

  @override
  String get playerNoSubtitles => 'لا توجد ترجمات متاحة';

  @override
  String get gestureDoubleTap => 'الضغط المزدوج للتقديم';

  @override
  String get gestureVertical => 'سحب الصوت والسطوع';

  @override
  String get gestureBoost => 'الضغط المطوّل للسرعة';

  @override
  String get gesturePinch => 'القرص للتكبير';

  @override
  String get backgroundAudio => 'متابعة الصوت في الخلفية';

  @override
  String playerEndsAt(String time) {
    return 'ينتهي $time';
  }

  @override
  String get pause => 'إيقاف مؤقت';

  @override
  String get voiceSearch => 'بحث صوتي';

  @override
  String get voicePermissionDenied =>
      'لم يتم منح إذن الميكروفون. افتح الإعدادات لتمكينه.';

  @override
  String get voiceOpenSettings => 'فتح الإعدادات';

  @override
  String get voiceNoSpeechService =>
      'التعرّف على الصوت غير متاح على هذا الجهاز.';

  @override
  String get voiceNoInternet => 'يلزم اتصال بالإنترنت لخدمة التعرّف على الصوت.';

  @override
  String get voiceRecognitionError => 'تعذّر التعرّف على الصوت. حاول مرة أخرى.';

  @override
  String get voiceBusy => 'محرك التعرّف مشغول. حاول لاحقاً.';

  @override
  String get voiceNoSpeechDetected => 'لم أسمع شيئاً، حاول مرة أخرى.';

  @override
  String get voiceInitializing => 'جارٍ التهيئة…';

  @override
  String get voiceListeningNow => 'تحدّث الآن';

  @override
  String get voiceProcessing => 'جارٍ المعالجة…';

  @override
  String get voiceListeningIndicator => 'جارٍ الاستماع…';

  @override
  String get voiceRetry => 'إعادة المحاولة';

  @override
  String get voiceContinue => 'متابعة';

  @override
  String get voiceClose => 'إغلاق';

  @override
  String get voiceStop => 'إنهاء';

  @override
  String get voiceCancel => 'إلغاء البحث الصوتي';

  @override
  String get voicePermissionRationale =>
      'يحتاج البحث الصوتي إلى الميكروفون لتحويل كلامك إلى نص. لا يُسجَّل شيء بعد انتهاء البحث.';

  @override
  String get voicePermanentlyDenied =>
      'إذن الميكروفون مرفوض. فعّله من إعدادات التطبيق ثم حاول مرة أخرى.';

  @override
  String get voiceNoLocales => 'لا توجد لغة تعرّف صوتي مثبتة على هذا الجهاز.';

  @override
  String get voiceLanguageTitle => 'لغة البحث الصوتي';

  @override
  String get voiceLanguageApp => 'لغة التطبيق';

  @override
  String get voiceLanguageMore => 'المزيد من اللغات';

  @override
  String get voiceLanguageSearch => 'ابحث عن لغة';

  @override
  String get voiceLanguageEmpty => 'لا توجد لغة مطابقة.';

  @override
  String get serverQualityGood => 'جيد';

  @override
  String get serverQualityMedium => 'متوسط';

  @override
  String get serverQualityWeak => 'ضعيف';

  @override
  String get serverQualityUnavailable => 'غير متاح';

  @override
  String get serverQualityUnmeasured => 'غير مُقاس';

  @override
  String get serverManualSelection => 'اختيار يدوي';

  @override
  String get serversAutoSorted => 'مرتّب تلقائياً';

  @override
  String get reportProblemTypePlayback => 'الحلقة لا تعمل';

  @override
  String get reportProblemTypeQuality => 'جودة سيئة';

  @override
  String get reportProblemTypeSubtitles => 'ترجمة خاطئة';

  @override
  String get reportProblemTypeAudioSync => 'الصوت غير متزامن';

  @override
  String get reportProblemTypeWrongInfo => 'معلومات خاطئة';

  @override
  String get reportProblemTypeOther => 'أخرى';

  @override
  String get reportProblemFailed => 'تعذّر إرسال البلاغ';

  @override
  String get authErrorTransient => 'الخادم مشغول. حاول مجددًا.';

  @override
  String get profileUnknownTitle => 'جارٍ التحقق من حسابك…';

  @override
  String get profileUnknownBody =>
      'تعذّر قراءة ملفك الآن. سنعيد المحاولة تلقائيًا.';

  @override
  String get deletionResumeTitle => 'إكمال حذف الحساب';

  @override
  String get deletionResumeBody =>
      'بدأ حذف حسابك ولم يكتمل. أعد تسجيل الدخول لإكماله.';

  @override
  String get toastOffline => 'لا يوجد اتصال';

  @override
  String get toastTimeout => 'انتهت المهلة';

  @override
  String get toastSourceDown => 'المصدر غير متاح الآن';

  @override
  String get toastPermission => 'لا يوجد إذن لهذا الإجراء';

  @override
  String get toastQuota => 'تجاوزت الحد المسموح';

  @override
  String get toastNotFound => 'العنصر غير موجود';

  @override
  String get toastUnknown => 'تعذّر تنفيذ الإجراء';

  @override
  String get toastRetry => 'إعادة';

  @override
  String get downloadNoLinks => 'لا توجد روابط متاحة لهذه الحلقة';

  @override
  String get downloadOffline => 'لا يوجد اتصال بالإنترنت';

  @override
  String get downloadPermissionNeeded => 'لا يوجد إذن لحفظ الملفات';

  @override
  String get downloadSourceUnavailable => 'المصدر غير متاح الآن';

  @override
  String get downloadExists => 'هذه الحلقة قيد التنزيل بالفعل';

  @override
  String get downloadOptionsFailed => 'تعذّر قراءة خيارات التنزيل';

  @override
  String get downloadRetryOptions => 'إعادة المحاولة';

  @override
  String get downloadResolving => 'جارٍ قراءة الجودات…';

  @override
  String downloadFallbackCount(int count) {
    return 'ستُستخدم الجودة البديلة لـ $count حلقة';
  }

  @override
  String get downloadPartialAvailability => 'غير متاحة لبعض الحلقات';

  @override
  String get downloadUnknownPartNote => '+ بعض الحلقات بلا تقدير';

  @override
  String get downloadContinueMobile => 'المتابعة على بيانات الهاتف';

  @override
  String get downloadStorageLocation => 'مكان التنزيل';

  @override
  String get downloadStorageExternal => 'ذاكرة الجهاز';

  @override
  String get downloadStorageApp => 'ذاكرة التطبيق';

  @override
  String downloadResolvedLabel(String quality) {
    return 'الجودة المحمّلة: $quality';
  }

  @override
  String downloadApproxSize(String size) {
    return '≈ $size';
  }

  @override
  String get diagnosticsDownloads => 'التنزيل';

  @override
  String get diagnosticsDownloadsHint =>
      'قيم إعدادات التنزيل وآخر عشرة أخطاء بدء، بدون بيانات شخصية أو أسماء مصادر.';

  @override
  String get diagnosticsTestOptions => 'اختبار الخيارات';

  @override
  String get diagnosticsTestRunning => 'جارٍ اختبار الخيارات…';

  @override
  String get diagnosticsTestCopy => 'نسخ تقرير التنزيل';

  @override
  String get diagnosticsTestEmpty => 'لا يوجد تقرير بعد';

  @override
  String get diagnosticsTestCopied => 'نُسخ التقرير';

  @override
  String get diagnosticsTestNoEpisode => 'لا توجد حلقة متاحة للاختبار';
}
