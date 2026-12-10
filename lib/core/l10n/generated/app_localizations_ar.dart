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
  String get errorNetwork =>
      'تعذر الاتصال بالشبكة. تحقق من اتصالك وحاول مجددًا.';

  @override
  String get errorNotFound => 'هذا المحتوى غير متوفر حاليًا.';

  @override
  String get errorNoServers => 'لا تتوفر سيرفرات لهذه الحلقة حاليًا.';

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
  String get registerResumeTitle => 'أكمل تسجيلك';

  @override
  String get registerEmailInUseResumeTitle => 'لديك تسجيل غير مكتمل؟';

  @override
  String get registerEmailInUseResumeBody =>
      'سجّل دخولك بنفس البريد وكلمة المرور لتكمل الخطوات المتبقية من حسابك.';

  @override
  String get registerResumeAction => 'سجّل دخولك لإكماله';

  @override
  String get registerEmailTaken =>
      'هذا البريد مسجل بالفعل. سجّل الدخول إلى حسابك بدلاً من إنشاء حساب جديد.';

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
  String get typeOva => 'OVA';

  @override
  String get typeOna => 'ONA';

  @override
  String get typeSpecial => 'خاص';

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
  String get shareAsText => 'مشاركة كنص';

  @override
  String get shareAsImage => 'مشاركة كصورة';

  @override
  String get sharePreparing => 'جارٍ تجهيز الصورة…';

  @override
  String get shareFailed => 'تعذر إنشاء الصورة. حاول مجددًا.';

  @override
  String seasonChip(Object number) {
    return 'الموسم $number';
  }

  @override
  String get finalEpisodeTag => 'الأخيرة';

  @override
  String get jumpToEpisode => 'اذهب إلى حلقة';

  @override
  String get episodeNumberField => 'رقم الحلقة';

  @override
  String get jumpEpisodeMissing => 'لا توجد حلقة بهذا الرقم.';

  @override
  String get goAction => 'انتقال';

  @override
  String shareText(String title) {
    return 'شاهد $title على Anilord';
  }

  @override
  String get watchNow => 'شاهد الآن';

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
  String get playerMemoryReset => 'إعادة للإعدادات الافتراضية';

  @override
  String get playerMemoryResetDone => 'عاد هذا العمل إلى الإعدادات الافتراضية.';

  @override
  String get ccTooltip => 'الترجمة';

  @override
  String get rotationLockTooltip => 'قفل الاتجاه';

  @override
  String get rotationUnlockTooltip => 'إلغاء قفل الاتجاه';

  @override
  String endsAt(Object time) {
    return 'تنتهي $time';
  }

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
  String get settingsSectionContent => 'المحتوى المعروض';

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
  String get settingsSectionPlayer => 'المشغّل';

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
  String get settingsSectionAbout => 'حول التطبيق';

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
  String get newBadge => 'جديد';

  @override
  String get backToTop => 'رجوع إلى الأعلى';

  @override
  String get tryTheseChips => 'جرّب';

  @override
  String get todayHeader => 'اليوم';

  @override
  String get yesterdayHeader => 'أمس';

  @override
  String get thisWeekHeader => 'هذا الأسبوع';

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
  String get settingsTitleCard => 'بطاقة عنوان الحلقة';

  @override
  String get nextPlayNow => 'تشغيل الآن';

  @override
  String get nightFilterTitle => 'فلتر ليلي';

  @override
  String get nightFilterStrength => 'الشدة';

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
  String get downloadGalleryDenied =>
      'تم رفض الوصول إلى التخزين، لذا تبقى الحلقة داخل التطبيق';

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
  String get notificationsDenied => 'الإشعارات محظورة من إعدادات النظام.';

  @override
  String get openSettingsAction => 'الإعدادات';

  @override
  String get notificationNewEpisodesChannel => 'حلقات جديدة';

  @override
  String get notificationLibraryChannel => 'أعمال مكتبتي';

  @override
  String get notificationUpdatesChannel => 'التحديثات';

  @override
  String get notificationPermissionRow => 'إذن الإشعارات';

  @override
  String get notificationPermissionOn => 'مسموح';

  @override
  String get notificationPermissionOff => 'محظور';

  @override
  String get notificationBatteryRow => 'تحسين البطارية';

  @override
  String get notificationBatteryOn => 'غير مقيّد';

  @override
  String get notificationBatteryOff => 'مقيّد';

  @override
  String get notificationLastCheckRow => 'آخر فحص';

  @override
  String get notificationNever => 'لم يحدث بعد';

  @override
  String get notificationSendTest => 'إرسال إشعار تجريبي';

  @override
  String get notificationCheckNow => 'فحص الآن';

  @override
  String get notificationChecking => 'جارٍ الفحص…';

  @override
  String get notificationTestTitle => 'Anilord';

  @override
  String get notificationTestBody => 'هذا إشعار تجريبي من Anilord.';

  @override
  String notificationCheckDone(int count) {
    return '$count حلقة جديدة';
  }

  @override
  String get notificationBatteryAskTitle => 'السماح بالفحص في الخلفية؟';

  @override
  String get notificationBatteryAskBody =>
      'قد يؤجل النظام فحص الحلقات لتوفير البطارية. اسمح لـ Anilord بالعمل دون قيود لتصلك التنبيهات في وقتها.';

  @override
  String get notificationBatteryAllow => 'السماح';

  @override
  String get notificationBatteryLater => 'لاحقاً';

  @override
  String get notificationDiagnosticsTitle => 'سجل الإشعارات';

  @override
  String get notificationDiagnosticsHint =>
      'يُحفظ على الجهاز فقط، بلا أسماء مصادر أو رموز. اضغط للتصدير.';

  @override
  String notificationEpisodeAvailable(int number) {
    return 'الحلقة $number متاحة الآن';
  }

  @override
  String notificationEpisodesCount(int count) {
    return '$count حلقات جديدة';
  }

  @override
  String get settingsCheckUpdates => 'التحقق من التحديثات';

  @override
  String get settingsChangelog => 'سجل التغييرات';

  @override
  String get settingsLicenses => 'التراخيص';

  @override
  String versionLabel(String version) {
    return 'الإصدار $version';
  }

  @override
  String get updateAvailableTitle => 'إصدار جديد متاح';

  @override
  String get updateDownload => 'تحميل';

  @override
  String get upToDate => 'أنت تستخدم أحدث إصدار';

  @override
  String get updateCheckFailed => 'تعذر التحقق من التحديثات الآن.';

  @override
  String get changelogEmpty => 'لا توجد ملاحظات لهذا الإصدار.';

  @override
  String get editProfile => 'تعديل الملف الشخصي';

  @override
  String get editProfileAction => 'حفظ';

  @override
  String get profileSaved => 'تم تحديث الملف الشخصي';

  @override
  String get avatarChange => 'تغيير الصورة';

  @override
  String get avatarPickFailed => 'تعذر اختيار الصورة.';

  @override
  String get avatarSaveFailed => 'تعذر حفظ الصورة.';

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
  String downloadCompleteBody(int number) {
    return 'الحلقة $number جاهزة للمشاهدة دون إنترنت';
  }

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
  String get birthDateLockedToast => 'تاريخ الميلاد محفوظ ولا يمكن تغييره';

  @override
  String get countryLockedToast => 'الدولة محفوظة ولا يمكن تغييرها';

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
  String get syncSubtitle => 'احتفظ بمكتبتك وتقدّمك على كل أجهزتك';

  @override
  String get deleteAccountAction => 'حذف الحساب';

  @override
  String get deleteAccountTitle => 'حذف حسابك؟';

  @override
  String get deleteAccountBody =>
      'سيُحذف حسابك وبياناتك من جميع الأجهزة نهائياً.';

  @override
  String get deleteAccountFieldLabel => 'أدخل اسم المستخدم الخاص بك';

  @override
  String get deleteAccountConfirmWord => 'حذف';

  @override
  String get deleteAccountMismatch => 'الكلمة غير مطابقة.';

  @override
  String get accountDeleted => 'تم حذف الحساب';

  @override
  String get chooseFromGallery => 'اختيار من المعرض';

  @override
  String get removePhoto => 'إزالة الصورة';

  @override
  String get photoRemoved => 'تمت إزالة الصورة';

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
  String get actionFailed => 'تعذّر إتمام الإجراء.';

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
  String get librarySaveFailed => 'تعذّر الحفظ في المكتبة. أعد المحاولة.';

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
  String notificationsDownloadDone(int number) {
    return 'تم تنزيل الحلقة $number';
  }

  @override
  String notificationsDownloadFailed(int number) {
    return 'تعذّر تنزيل الحلقة $number';
  }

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
  String downloadEstimatedSize(String size) {
    return '~ $size';
  }

  @override
  String episodeAvailableBanner(int number) {
    return 'الحلقة $number متوفرة الآن 🎉🎉';
  }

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
  String get contentCartoons => 'كرتون وكرتون الطفولة';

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
  String get titleCopied => 'تم نسخ اسم العمل';

  @override
  String get permissionsTitle => 'قبل أن نبدأ';

  @override
  String get permissionsIntro =>
      'كل صلاحية تُطلب في وقتها، بشرح واضح، ولا تُستخدم إلا لما هو مذكور.';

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
  String get permissionsGranted => 'تم';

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
  String get permissionAllDone => 'كل شيء جاهز';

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
  String watchStatsEpisodesCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count حلقات',
      many: '$count حلقة',
      few: '$count حلقات',
      two: 'حلقتان',
      one: 'حلقة واحدة',
      zero: '0 حلقة',
    );
    return '$_temp0';
  }

  @override
  String watchStatsDaysCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count يوم',
      many: '$count يوماً',
      few: '$count أيام',
      two: 'يومان',
      one: 'يوم واحد',
      zero: '0 يوم',
    );
    return '$_temp0';
  }

  @override
  String get emailVerificationTitle => 'تحقق من بريدك';

  @override
  String emailVerificationBody(String email) {
    return 'أرسلنا رابطاً إلى $email. افتحه للتحقق من حسابك، ثم عد إلى هنا.';
  }

  @override
  String get emailVerificationSent => 'تم إرسال بريد التحقق.';

  @override
  String get emailVerificationResend => 'إعادة إرسال بريد التحقق';

  @override
  String get emailVerificationCheck => 'لقد تحققت';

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
  String get reportProblemLimitReached => 'لقد وصلت للحد اليومي (5 بلاغات).';

  @override
  String get reportProblemSignInRequired => 'سجّل الدخول للإبلاغ عن مشكلة.';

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
  String get offlineCachedNotice => 'لا يوجد اتصال — تُعرض بيانات محفوظة';

  @override
  String get authSessionEnded => 'انتهت جلستك. سجّل الدخول مرة أخرى.';

  @override
  String get authNext => 'التالي';

  @override
  String get photoLabel => 'الصورة';

  @override
  String get photoChooseOptional => 'اختيار صورة (اختياري)';

  @override
  String get skipAction => 'تخطي';

  @override
  String get birthDateChoose => 'اختيار تاريخ الميلاد';

  @override
  String get labelCountry => 'الدولة';

  @override
  String get cropImageTitle => 'قص الصورة';

  @override
  String get photoTooLarge => 'تعذّر ضغط الصورة بما يكفي. اختر صورة أخرى.';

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
      'أرسلنا رابط التحقق إلى البريد الجديد.';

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
  String get undatedReleases => 'بدون تاريخ نشر';

  @override
  String get thisWeek => 'هذا الأسبوع';

  @override
  String get trySearch => 'جرّب';

  @override
  String get accountDeletedTitle => 'تم حذف هذا الحساب';

  @override
  String get diagnosticsSyncTitle => 'حالة المزامنة';

  @override
  String get syncNow => 'مزامنة الآن';

  @override
  String get syncRetry => 'إعادة المحاولة';

  @override
  String get syncFailureHint =>
      'تبقى تغييراتك على هذا الجهاز وتُرفع عند عودة الاتصال.';

  @override
  String syncStatusSyncedAt(String time) {
    return 'تمت المزامنة · $time';
  }

  @override
  String get syncStatusError => 'تعذّرت المزامنة';

  @override
  String syncPendingChanges(String count) {
    return 'تغييرات معلّقة · $count';
  }

  @override
  String syncLastError(String code) {
    return 'آخر خطأ: $code';
  }

  @override
  String get syncNeverSynced => 'لم تتم المزامنة بعد';

  @override
  String get cooldownCanChangeNow => 'يمكنك التغيير الآن';

  @override
  String get completionNameTitle => 'اسمك';

  @override
  String get completionPhotoTitle => 'صورتك';

  @override
  String get completionAboutTitle => 'عنك';

  @override
  String get nextAction => 'التالي';

  @override
  String get useGooglePhoto => 'استخدام صورة جوجل';

  @override
  String get useSuggestion => 'استخدم الاقتراح';

  @override
  String get permanentFieldsConfirm =>
      'أؤكد أن تاريخ الميلاد والدولة صحيحان ولا يمكن تغييرهما لاحقاً';

  @override
  String get completionSaving => 'جارٍ الحفظ…';

  @override
  String get completionReady => 'كل شيء جاهز';

  @override
  String get devicesTitle => 'أجهزتي';

  @override
  String get thisDevice => 'هذا الجهاز';

  @override
  String lastActiveAt(String time) {
    return 'آخر نشاط: $time';
  }

  @override
  String get devicesEmpty => 'لا توجد أجهزة أخرى على هذا الحساب';

  @override
  String get deviceSignedOut => 'تم تسجيل الخروج';

  @override
  String get copyrightLabel => '© 2026 أنيلورد';

  @override
  String get devicesError => 'تعذّر تحميل الأجهزة';

  @override
  String get signOutOthers => 'تسجيل الخروج من كل الأجهزة الأخرى';

  @override
  String get signOutDeviceTitle => 'تسجيل الخروج من هذا الجهاز؟';

  @override
  String get signOutDeviceBody => 'ستنتهي الجلسة على هذا الجهاز فوراً.';

  @override
  String get signOutOthersTitle => 'تسجيل الخروج من بقية الأجهزة؟';

  @override
  String get signOutOthersBody =>
      'ستنتهي جلسات كل الأجهزة الأخرى على هذا الحساب.';

  @override
  String cooldownNextDate(String date) {
    return 'يمكنك التغيير في $date';
  }

  @override
  String get unitDay => 'يوم';

  @override
  String get unitHour => 'ساعة';

  @override
  String get unitMinute => 'دقيقة';

  @override
  String get unitSecond => 'ثانية';

  @override
  String authErrorDisplayNameCooldown(String date) {
    return 'لا يمكن تغيير الاسم قبل $date.';
  }

  @override
  String get deviceRevokedTitle => 'تم تسجيل خروجك من هذا الجهاز';

  @override
  String get okay => 'حسناً';

  @override
  String get downloadWaitingConnection => 'بانتظار الاتصال';

  @override
  String get downloadWaitingCharging => 'بانتظار الشحن';

  @override
  String get downloadWaitingBattery => 'البطارية منخفضة';

  @override
  String get downloadWaitingStorage => 'المساحة ممتلئة';

  @override
  String get downloadStartNow => 'ابدأ الآن';

  @override
  String get downloadRetryAll => 'إعادة محاولة الكل';

  @override
  String downloadQueuePosition(int position) {
    return 'في الانتظار · $position';
  }

  @override
  String get settingsDownloadAutoResume => 'استئناف تلقائي عند عودة الاتصال';

  @override
  String get settingsDownloadChargingOnly => 'التنزيل أثناء الشحن فقط';

  @override
  String get settingsDownloadLowBattery => 'إيقاف التنزيل عند انخفاض البطارية';

  @override
  String get settingsSmartServer => 'السيرفر الذكي';

  @override
  String get settingsAutoQuality => 'الجودة التلقائية';

  @override
  String get movieBadge => 'فيلم';

  @override
  String get watchMovie => 'شاهد الفيلم';

  @override
  String get continueMovie => 'تابع الفيلم';

  @override
  String movieRuntimeHours(int hours, int minutes) {
    return '$hours س $minutes د';
  }

  @override
  String movieRuntimeMinutes(int minutes) {
    return '$minutes د';
  }

  @override
  String movieRemaining(int minutes) {
    return 'متبقٍ $minutes د';
  }

  @override
  String get incognitoMode => 'وضع التخفي';

  @override
  String get incognitoBody => 'لا يُسجَّل شيء أثناء تفعيله';

  @override
  String get incognitoOn => 'وضع التخفي مفعّل';

  @override
  String get incognitoOff => 'إيقاف وضع التخفي';

  @override
  String get clearRecentSearches => 'مسح عمليات البحث الأخيرة';

  @override
  String get clearContinueWatching => 'مسح تابع المشاهدة';

  @override
  String get privacyClearTitle => 'مسح السجل؟';

  @override
  String get privacyClearBody =>
      'يُخفى هذا من هذا الجهاز، ويمكن استعادته بعد المسح.';

  @override
  String get privacyCleared => 'تم المسح';

  @override
  String get clearAction => 'مسح';

  @override
  String get settingsGroupWatching => 'المشاهدة';

  @override
  String get settingsGroupApp => 'التطبيق';

  @override
  String get settingsGroupOther => 'أخرى';

  @override
  String get settingsAppearanceLanguage => 'المظهر واللغة';

  @override
  String get privacySecurityTitle => 'الخصوصية';

  @override
  String get helpTitle => 'المساعدة';

  @override
  String get resetSettingsAction => 'إعادة تعيين الإعدادات';

  @override
  String get resetSettingsTitle => 'إعادة تعيين كل الإعدادات؟';

  @override
  String get resetSettingsBody =>
      'تعود خيارات المظهر والمشغل والتنزيل والإشعارات إلى وضعها الافتراضي. يبقى حسابك ومكتبتك وتنزيلاتك كما هي.';

  @override
  String get resetSettingsDone => 'تمت إعادة تعيين الإعدادات';

  @override
  String get setPasswordTitle => 'تعيين كلمة مرور';

  @override
  String updateSheetTitle(String version) {
    return 'الإصدار $version';
  }

  @override
  String updateSizeLabel(String size) {
    return 'الحجم $size';
  }

  @override
  String get updateAdditionsTitle => 'الإضافات';

  @override
  String get updateFixesTitle => 'الإصلاحات';

  @override
  String get updateDownloadingLabel => 'جارٍ تنزيل التحديث';

  @override
  String get updateVerifyingLabel => 'جارٍ التحقق من الملف';

  @override
  String get updateInstallingLabel => 'جارٍ فتح المثبّت';

  @override
  String get updatePausedLabel => 'توقّف التنزيل. يمكنك المتابعة من حيث توقف.';

  @override
  String get updateResumeAction => 'استئناف';

  @override
  String get updateCancelAction => 'إلغاء';

  @override
  String get updateRetryAction => 'إعادة المحاولة';

  @override
  String get updateNoConnection =>
      'لا يوجد اتصال بالإنترنت. تحقق من الشبكة ثم أعد المحاولة.';

  @override
  String get updateLowStorage =>
      'المساحة غير كافية لإتمام التنزيل. أفرغ بعض المساحة ثم أعد المحاولة.';

  @override
  String get updateDownloadFailed => 'تعذّر تنزيل التحديث. أعد المحاولة.';

  @override
  String get updateCorrupted => 'الملف المنزّل تالف وتم حذفه. أعد التنزيل.';

  @override
  String get updateInstallBlocked =>
      'فعّل «تثبيت التطبيقات» لأنيلورد من إعدادات الجهاز، ثم أعد المحاولة.';

  @override
  String get updateInstallerFailed => 'تعذّر فتح المثبّت. أعد المحاولة.';

  @override
  String get permissionInstallTitle => 'تثبيت التطبيقات';

  @override
  String get permissionInstallBody =>
      'لتثبيت تحديثات التطبيق التي تُنزَّل من داخل أنيلورد.';

  @override
  String get searchGroupSeasons => 'المواسم';

  @override
  String get searchGroupMovies => 'الأفلام';

  @override
  String get searchGroupSpecials => 'الحلقات الخاصة';

  @override
  String get searchGroupDubbed => 'المدبلج';

  @override
  String get searchCancel => 'إلغاء';

  @override
  String get clearFilters => 'مسح الفلاتر';

  @override
  String get offlineShowingSaved => 'لا يوجد اتصال. تُعرض النتائج المحفوظة.';

  @override
  String get offlineTitle => 'لا يوجد اتصال';

  @override
  String get topResultLabel => 'أفضل نتيجة';

  @override
  String get remindMe => 'ذكّرني عند التوفر';

  @override
  String get remindMeOn => 'سيتم تنبيهك عند التوفر';

  @override
  String get remindMeCancel => 'إلغاء التذكير';

  @override
  String get notificationMovieAvailable => 'الفيلم متوفر الآن 🎉🎉';

  @override
  String get notificationUpcomingAvailable => 'متوفر الآن 🎉🎉';

  @override
  String get unofficialCopyMessage =>
      'هذه نسخة غير رسمية من التطبيق ولا يمكن المتابعة';

  @override
  String get unofficialCopyDownload => 'تنزيل النسخة الرسمية';

  @override
  String get unofficialCopyExit => 'خروج';
}
