import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @timeJustNow.
  ///
  /// In ar, this message translates to:
  /// **'الآن'**
  String get timeJustNow;

  /// No description provided for @timeMinuteAgo.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, =0{الآن} one{قبل دقيقة} two{قبل دقيقتين} few{قبل {count} دقائق} many{قبل {count} دقيقة} other{قبل {count} دقيقة}}'**
  String timeMinuteAgo(int count);

  /// No description provided for @timeHourAgo.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, =0{الآن} one{قبل ساعة} two{قبل ساعتين} few{قبل {count} ساعات} many{قبل {count} ساعة} other{قبل {count} ساعة}}'**
  String timeHourAgo(int count);

  /// No description provided for @timeYesterday.
  ///
  /// In ar, this message translates to:
  /// **'أمس'**
  String get timeYesterday;

  /// No description provided for @timeDayAgo.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, =0{اليوم} one{قبل يوم} two{قبل يومين} few{قبل {count} أيام} many{قبل {count} يومًا} other{قبل {count} يوم}}'**
  String timeDayAgo(int count);

  /// No description provided for @appName.
  ///
  /// In ar, this message translates to:
  /// **'Anilord'**
  String get appName;

  /// No description provided for @latestTab.
  ///
  /// In ar, this message translates to:
  /// **'الأحدث'**
  String get latestTab;

  /// No description provided for @exploreTab.
  ///
  /// In ar, this message translates to:
  /// **'استكشف'**
  String get exploreTab;

  /// No description provided for @libraryTab.
  ///
  /// In ar, this message translates to:
  /// **'مكتبتي'**
  String get libraryTab;

  /// No description provided for @settingsTab.
  ///
  /// In ar, this message translates to:
  /// **'الإعدادات'**
  String get settingsTab;

  /// No description provided for @errorNotFound.
  ///
  /// In ar, this message translates to:
  /// **'هذا المحتوى غير متوفر حاليًا.'**
  String get errorNotFound;

  /// No description provided for @errorUnexpected.
  ///
  /// In ar, this message translates to:
  /// **'حدث خطأ غير متوقع. حاول مجددًا.'**
  String get errorUnexpected;

  /// No description provided for @signInTitle.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الدخول'**
  String get signInTitle;

  /// No description provided for @registerTitle.
  ///
  /// In ar, this message translates to:
  /// **'إنشاء حساب'**
  String get registerTitle;

  /// No description provided for @completeProfileTitle.
  ///
  /// In ar, this message translates to:
  /// **'أكمل ملفك'**
  String get completeProfileTitle;

  /// No description provided for @forgotTitle.
  ///
  /// In ar, this message translates to:
  /// **'استعادة كلمة المرور'**
  String get forgotTitle;

  /// No description provided for @labelEmail.
  ///
  /// In ar, this message translates to:
  /// **'البريد الإلكتروني'**
  String get labelEmail;

  /// No description provided for @labelPassword.
  ///
  /// In ar, this message translates to:
  /// **'كلمة المرور'**
  String get labelPassword;

  /// No description provided for @labelDisplayName.
  ///
  /// In ar, this message translates to:
  /// **'الاسم الظاهر'**
  String get labelDisplayName;

  /// No description provided for @labelUsername.
  ///
  /// In ar, this message translates to:
  /// **'اسم المستخدم'**
  String get labelUsername;

  /// No description provided for @labelConfirmPassword.
  ///
  /// In ar, this message translates to:
  /// **'تأكيد كلمة المرور'**
  String get labelConfirmPassword;

  /// No description provided for @forgotPassword.
  ///
  /// In ar, this message translates to:
  /// **'نسيت كلمة المرور؟'**
  String get forgotPassword;

  /// No description provided for @forgotPasswordHint.
  ///
  /// In ar, this message translates to:
  /// **'كلمة المرور غير مطابقة — يمكنك إعادة تعيينها الآن برابط يصلك على بريدك.'**
  String get forgotPasswordHint;

  /// No description provided for @signInAction.
  ///
  /// In ar, this message translates to:
  /// **'دخول'**
  String get signInAction;

  /// No description provided for @registerAction.
  ///
  /// In ar, this message translates to:
  /// **'إنشاء الحساب'**
  String get registerAction;

  /// No description provided for @orDivider.
  ///
  /// In ar, this message translates to:
  /// **'أو'**
  String get orDivider;

  /// No description provided for @continueWithGoogle.
  ///
  /// In ar, this message translates to:
  /// **'المتابعة باستخدام Google'**
  String get continueWithGoogle;

  /// No description provided for @continueAsGuest.
  ///
  /// In ar, this message translates to:
  /// **'المتابعة كضيف'**
  String get continueAsGuest;

  /// No description provided for @noAccountPrompt.
  ///
  /// In ar, this message translates to:
  /// **'ليس لديك حساب؟ '**
  String get noAccountPrompt;

  /// No description provided for @noAccountAction.
  ///
  /// In ar, this message translates to:
  /// **'إنشاء حساب'**
  String get noAccountAction;

  /// No description provided for @haveAccountPrompt.
  ///
  /// In ar, this message translates to:
  /// **'لديك حساب؟ '**
  String get haveAccountPrompt;

  /// No description provided for @haveAccountAction.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الدخول'**
  String get haveAccountAction;

  /// No description provided for @sendResetAction.
  ///
  /// In ar, this message translates to:
  /// **'إرسال رابط الاستعادة'**
  String get sendResetAction;

  /// No description provided for @resetSent.
  ///
  /// In ar, this message translates to:
  /// **'أرسلنا رابط الاستعادة إلى بريدك.'**
  String get resetSent;

  /// No description provided for @backToSignIn.
  ///
  /// In ar, this message translates to:
  /// **'العودة لتسجيل الدخول'**
  String get backToSignIn;

  /// No description provided for @guestName.
  ///
  /// In ar, this message translates to:
  /// **'ضيف'**
  String get guestName;

  /// No description provided for @passwordVisibility.
  ///
  /// In ar, this message translates to:
  /// **'إظهار كلمة المرور أو إخفاؤها'**
  String get passwordVisibility;

  /// No description provided for @authBack.
  ///
  /// In ar, this message translates to:
  /// **'رجوع'**
  String get authBack;

  /// No description provided for @authEmailRequired.
  ///
  /// In ar, this message translates to:
  /// **'أدخل بريدك الإلكتروني.'**
  String get authEmailRequired;

  /// No description provided for @authEmailInvalid.
  ///
  /// In ar, this message translates to:
  /// **'صيغة البريد الإلكتروني غير صحيحة.'**
  String get authEmailInvalid;

  /// No description provided for @authPasswordRequired.
  ///
  /// In ar, this message translates to:
  /// **'أدخل كلمة المرور.'**
  String get authPasswordRequired;

  /// No description provided for @authPasswordTooShort.
  ///
  /// In ar, this message translates to:
  /// **'كلمة المرور قصيرة جدًا: ٦ أحرف على الأقل.'**
  String get authPasswordTooShort;

  /// No description provided for @authDisplayNameRequired.
  ///
  /// In ar, this message translates to:
  /// **'أدخل اسمًا ظاهرًا.'**
  String get authDisplayNameRequired;

  /// No description provided for @authUsernameRequired.
  ///
  /// In ar, this message translates to:
  /// **'أدخل اسم المستخدم.'**
  String get authUsernameRequired;

  /// No description provided for @authUsernameInvalid.
  ///
  /// In ar, this message translates to:
  /// **'٣–٢٠ حرفًا: أحرف صغيرة وأرقام ونقطة وشرطة سفلية.'**
  String get authUsernameInvalid;

  /// No description provided for @authPasswordMismatch.
  ///
  /// In ar, this message translates to:
  /// **'كلمتا المرور غير متطابقتين.'**
  String get authPasswordMismatch;

  /// No description provided for @passwordRuleLength.
  ///
  /// In ar, this message translates to:
  /// **'٨ أحرف أو أكثر'**
  String get passwordRuleLength;

  /// No description provided for @passwordRuleLetter.
  ///
  /// In ar, this message translates to:
  /// **'حرف'**
  String get passwordRuleLetter;

  /// No description provided for @passwordRuleNumber.
  ///
  /// In ar, this message translates to:
  /// **'رقم'**
  String get passwordRuleNumber;

  /// No description provided for @passwordRuleSymbol.
  ///
  /// In ar, this message translates to:
  /// **'رمز'**
  String get passwordRuleSymbol;

  /// No description provided for @authErrorInvalidCredentials.
  ///
  /// In ar, this message translates to:
  /// **'البريد الإلكتروني أو كلمة المرور غير صحيحة.'**
  String get authErrorInvalidCredentials;

  /// No description provided for @authErrorEmailInUse.
  ///
  /// In ar, this message translates to:
  /// **'هذا البريد الإلكتروني مسجل بالفعل.'**
  String get authErrorEmailInUse;

  /// No description provided for @authEmailInUseSignIn.
  ///
  /// In ar, this message translates to:
  /// **'هذا الإيميل مسجل بالفعل، برجاء تسجيل الدخول.'**
  String get authEmailInUseSignIn;

  /// No description provided for @emailChangeTaken.
  ///
  /// In ar, this message translates to:
  /// **'هذا الإيميل مرتبط بحساب آخر، اختر إيميلاً غيره.'**
  String get emailChangeTaken;

  /// No description provided for @registerEmailInUseResumeTitle.
  ///
  /// In ar, this message translates to:
  /// **'لديك تسجيل غير مكتمل؟'**
  String get registerEmailInUseResumeTitle;

  /// No description provided for @registerEmailInUseResumeBody.
  ///
  /// In ar, this message translates to:
  /// **'سجّل دخولك بنفس البريد وكلمة المرور لتكمل الخطوات المتبقية من حسابك.'**
  String get registerEmailInUseResumeBody;

  /// No description provided for @registerResumeAction.
  ///
  /// In ar, this message translates to:
  /// **'سجّل دخولك لإكماله'**
  String get registerResumeAction;

  /// No description provided for @authErrorUsernameTaken.
  ///
  /// In ar, this message translates to:
  /// **'اسم المستخدم هذا محجوز.'**
  String get authErrorUsernameTaken;

  /// No description provided for @usernameChecking.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ التحقق…'**
  String get usernameChecking;

  /// No description provided for @usernameAvailable.
  ///
  /// In ar, this message translates to:
  /// **'متوفر'**
  String get usernameAvailable;

  /// No description provided for @usernameTaken.
  ///
  /// In ar, this message translates to:
  /// **'مأخوذ'**
  String get usernameTaken;

  /// No description provided for @authErrorWeakPassword.
  ///
  /// In ar, this message translates to:
  /// **'اختر كلمة مرور أقوى: ٦ أحرف على الأقل.'**
  String get authErrorWeakPassword;

  /// No description provided for @authErrorNetwork.
  ///
  /// In ar, this message translates to:
  /// **'تعذر الاتصال. تحقق من اتصالك وحاول مجددًا.'**
  String get authErrorNetwork;

  /// No description provided for @authErrorUserNotFound.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد حساب بهذا البريد الإلكتروني.'**
  String get authErrorUserNotFound;

  /// No description provided for @authErrorUnknown.
  ///
  /// In ar, this message translates to:
  /// **'حدث خطأ غير متوقع. حاول مجددًا.'**
  String get authErrorUnknown;

  /// No description provided for @latestEpisodesSection.
  ///
  /// In ar, this message translates to:
  /// **'أحدث الحلقات'**
  String get latestEpisodesSection;

  /// No description provided for @heroWatchNow.
  ///
  /// In ar, this message translates to:
  /// **'شاهد الآن'**
  String get heroWatchNow;

  /// No description provided for @episodeBadge.
  ///
  /// In ar, this message translates to:
  /// **'الحلقة {number}'**
  String episodeBadge(int number);

  /// No description provided for @statusOngoing.
  ///
  /// In ar, this message translates to:
  /// **'مستمر'**
  String get statusOngoing;

  /// No description provided for @statusCompleted.
  ///
  /// In ar, this message translates to:
  /// **'مكتمل'**
  String get statusCompleted;

  /// No description provided for @statusUpcoming.
  ///
  /// In ar, this message translates to:
  /// **'قريباً'**
  String get statusUpcoming;

  /// No description provided for @statusPaused.
  ///
  /// In ar, this message translates to:
  /// **'متوقف'**
  String get statusPaused;

  /// No description provided for @emptyLatest.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد حلقات جديدة الآن.'**
  String get emptyLatest;

  /// No description provided for @errorLoad.
  ///
  /// In ar, this message translates to:
  /// **'تعذر تحميل المحتوى.'**
  String get errorLoad;

  /// No description provided for @retry.
  ///
  /// In ar, this message translates to:
  /// **'إعادة المحاولة'**
  String get retry;

  /// No description provided for @searchHint.
  ///
  /// In ar, this message translates to:
  /// **'ابحث عن أنمي'**
  String get searchHint;

  /// No description provided for @clearSearch.
  ///
  /// In ar, this message translates to:
  /// **'مسح البحث'**
  String get clearSearch;

  /// No description provided for @openFilters.
  ///
  /// In ar, this message translates to:
  /// **'الفلاتر'**
  String get openFilters;

  /// No description provided for @filtersActive.
  ///
  /// In ar, this message translates to:
  /// **'{count} فلاتر نشطة'**
  String filtersActive(int count);

  /// No description provided for @suggestionsTitle.
  ///
  /// In ar, this message translates to:
  /// **'مقترحات'**
  String get suggestionsTitle;

  /// No description provided for @emptySuggestions.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد اقتراحات الآن.'**
  String get emptySuggestions;

  /// No description provided for @emptySearch.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد نتائج مطابقة.'**
  String get emptySearch;

  /// No description provided for @clearAll.
  ///
  /// In ar, this message translates to:
  /// **'مسح الكل'**
  String get clearAll;

  /// No description provided for @filterGenres.
  ///
  /// In ar, this message translates to:
  /// **'التصنيفات'**
  String get filterGenres;

  /// No description provided for @filterStatus.
  ///
  /// In ar, this message translates to:
  /// **'الحالة'**
  String get filterStatus;

  /// No description provided for @filterType.
  ///
  /// In ar, this message translates to:
  /// **'النوع'**
  String get filterType;

  /// No description provided for @filterYear.
  ///
  /// In ar, this message translates to:
  /// **'سنة الإصدار'**
  String get filterYear;

  /// No description provided for @filterSort.
  ///
  /// In ar, this message translates to:
  /// **'الترتيب'**
  String get filterSort;

  /// No description provided for @filterAll.
  ///
  /// In ar, this message translates to:
  /// **'الكل'**
  String get filterAll;

  /// No description provided for @typeTv.
  ///
  /// In ar, this message translates to:
  /// **'مسلسل'**
  String get typeTv;

  /// No description provided for @typeMovie.
  ///
  /// In ar, this message translates to:
  /// **'فيلم'**
  String get typeMovie;

  /// No description provided for @typeOva.
  ///
  /// In ar, this message translates to:
  /// **'أوفا'**
  String get typeOva;

  /// No description provided for @typeOna.
  ///
  /// In ar, this message translates to:
  /// **'ONA'**
  String get typeOna;

  /// No description provided for @typeSpecial.
  ///
  /// In ar, this message translates to:
  /// **'حلقة خاصة'**
  String get typeSpecial;

  /// No description provided for @sortNewest.
  ///
  /// In ar, this message translates to:
  /// **'الأحدث'**
  String get sortNewest;

  /// No description provided for @sortTopRated.
  ///
  /// In ar, this message translates to:
  /// **'الأعلى تقييماً'**
  String get sortTopRated;

  /// No description provided for @sortAlphabetical.
  ///
  /// In ar, this message translates to:
  /// **'أبجدياً'**
  String get sortAlphabetical;

  /// No description provided for @filtersReset.
  ///
  /// In ar, this message translates to:
  /// **'إعادة تعيين'**
  String get filtersReset;

  /// No description provided for @filtersApply.
  ///
  /// In ar, this message translates to:
  /// **'تطبيق'**
  String get filtersApply;

  /// No description provided for @backLabel.
  ///
  /// In ar, this message translates to:
  /// **'رجوع'**
  String get backLabel;

  /// No description provided for @shareAction.
  ///
  /// In ar, this message translates to:
  /// **'مشاركة'**
  String get shareAction;

  /// No description provided for @shareText.
  ///
  /// In ar, this message translates to:
  /// **'شاهد {title} على Anilord'**
  String shareText(String title);

  /// No description provided for @watchNow.
  ///
  /// In ar, this message translates to:
  /// **'شاهد الآن'**
  String get watchNow;

  /// No description provided for @shareCardWatch.
  ///
  /// In ar, this message translates to:
  /// **'شاهد الآن على Anilord'**
  String get shareCardWatch;

  /// No description provided for @shareCardRating.
  ///
  /// In ar, this message translates to:
  /// **'التقييم {value}'**
  String shareCardRating(String value);

  /// No description provided for @continueWatching.
  ///
  /// In ar, this message translates to:
  /// **'تابع الحلقة {number}'**
  String continueWatching(int number);

  /// No description provided for @episodeCountLabel.
  ///
  /// In ar, this message translates to:
  /// **'{count} حلقة'**
  String episodeCountLabel(int count);

  /// No description provided for @episodesTitle.
  ///
  /// In ar, this message translates to:
  /// **'الحلقات ({count})'**
  String episodesTitle(int count);

  /// No description provided for @episodeSort.
  ///
  /// In ar, this message translates to:
  /// **'ترتيب الحلقات'**
  String get episodeSort;

  /// No description provided for @infoStudio.
  ///
  /// In ar, this message translates to:
  /// **'الاستوديو'**
  String get infoStudio;

  /// No description provided for @infoSeason.
  ///
  /// In ar, this message translates to:
  /// **'الموسم'**
  String get infoSeason;

  /// No description provided for @infoEpisodeDuration.
  ///
  /// In ar, this message translates to:
  /// **'مدة الحلقة'**
  String get infoEpisodeDuration;

  /// No description provided for @durationMinutes.
  ///
  /// In ar, this message translates to:
  /// **'{minutes} د'**
  String durationMinutes(int minutes);

  /// No description provided for @showMore.
  ///
  /// In ar, this message translates to:
  /// **'عرض المزيد'**
  String get showMore;

  /// No description provided for @showLess.
  ///
  /// In ar, this message translates to:
  /// **'عرض أقل'**
  String get showLess;

  /// No description provided for @markWatched.
  ///
  /// In ar, this message translates to:
  /// **'تعليم كمُشاهدة'**
  String get markWatched;

  /// No description provided for @markUnwatched.
  ///
  /// In ar, this message translates to:
  /// **'تعليم كغير مُشاهدة'**
  String get markUnwatched;

  /// No description provided for @relatedTitle.
  ///
  /// In ar, this message translates to:
  /// **'قد يعجبك أيضاً'**
  String get relatedTitle;

  /// No description provided for @sectionWatching.
  ///
  /// In ar, this message translates to:
  /// **'أُشاهده'**
  String get sectionWatching;

  /// No description provided for @sectionLater.
  ///
  /// In ar, this message translates to:
  /// **'لاحقاً'**
  String get sectionLater;

  /// No description provided for @sectionCompleted.
  ///
  /// In ar, this message translates to:
  /// **'مكتمل'**
  String get sectionCompleted;

  /// No description provided for @sectionSoon.
  ///
  /// In ar, this message translates to:
  /// **'سأشاهده قريباً'**
  String get sectionSoon;

  /// No description provided for @emptySection.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد أعمال في {section}'**
  String emptySection(String section);

  /// No description provided for @lastWatchedEpisode.
  ///
  /// In ar, this message translates to:
  /// **'آخر مشاهدة: الحلقة {number}'**
  String lastWatchedEpisode(int number);

  /// No description provided for @librarySheetTitle.
  ///
  /// In ar, this message translates to:
  /// **'إضافة إلى المكتبة'**
  String get librarySheetTitle;

  /// No description provided for @removeFromLibrary.
  ///
  /// In ar, this message translates to:
  /// **'إزالة من المكتبة'**
  String get removeFromLibrary;

  /// No description provided for @libraryAddedTo.
  ///
  /// In ar, this message translates to:
  /// **'أُضيف إلى {section}'**
  String libraryAddedTo(String section);

  /// No description provided for @libraryRemoved.
  ///
  /// In ar, this message translates to:
  /// **'أُزيل من المكتبة'**
  String get libraryRemoved;

  /// No description provided for @undo.
  ///
  /// In ar, this message translates to:
  /// **'تراجع'**
  String get undo;

  /// No description provided for @playbackFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تشغيل هذه الحلقة'**
  String get playbackFailed;

  /// No description provided for @play.
  ///
  /// In ar, this message translates to:
  /// **'تشغيل'**
  String get play;

  /// No description provided for @cancel.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء'**
  String get cancel;

  /// No description provided for @nextEpisodeTitle.
  ///
  /// In ar, this message translates to:
  /// **'الحلقة التالية'**
  String get nextEpisodeTitle;

  /// No description provided for @previousEpisode.
  ///
  /// In ar, this message translates to:
  /// **'الحلقة السابقة'**
  String get previousEpisode;

  /// No description provided for @nextEpisode.
  ///
  /// In ar, this message translates to:
  /// **'الحلقة التالية'**
  String get nextEpisode;

  /// No description provided for @skipIntro.
  ///
  /// In ar, this message translates to:
  /// **'تخطّي المقدمة'**
  String get skipIntro;

  /// No description provided for @resumeFrom.
  ///
  /// In ar, this message translates to:
  /// **'استئناف من {time}'**
  String resumeFrom(Object time);

  /// No description provided for @playFromStart.
  ///
  /// In ar, this message translates to:
  /// **'من البداية'**
  String get playFromStart;

  /// No description provided for @switchingServer.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ التبديل إلى سيرفر آخر'**
  String get switchingServer;

  /// No description provided for @serverLabel.
  ///
  /// In ar, this message translates to:
  /// **'سيرفر {number}'**
  String serverLabel(Object number);

  /// No description provided for @qualityTitle.
  ///
  /// In ar, this message translates to:
  /// **'الجودة'**
  String get qualityTitle;

  /// No description provided for @qualityAuto.
  ///
  /// In ar, this message translates to:
  /// **'تلقائي'**
  String get qualityAuto;

  /// No description provided for @speedTitle.
  ///
  /// In ar, this message translates to:
  /// **'السرعة'**
  String get speedTitle;

  /// No description provided for @subtitlesTitle.
  ///
  /// In ar, this message translates to:
  /// **'الترجمة'**
  String get subtitlesTitle;

  /// No description provided for @subtitlesOff.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف'**
  String get subtitlesOff;

  /// No description provided for @subtitleSize.
  ///
  /// In ar, this message translates to:
  /// **'حجم الترجمة'**
  String get subtitleSize;

  /// No description provided for @subtitleSizeSmall.
  ///
  /// In ar, this message translates to:
  /// **'صغير'**
  String get subtitleSizeSmall;

  /// No description provided for @subtitleSizeMedium.
  ///
  /// In ar, this message translates to:
  /// **'متوسط'**
  String get subtitleSizeMedium;

  /// No description provided for @subtitleSizeLarge.
  ///
  /// In ar, this message translates to:
  /// **'كبير'**
  String get subtitleSizeLarge;

  /// No description provided for @subtitleColor.
  ///
  /// In ar, this message translates to:
  /// **'لون الترجمة'**
  String get subtitleColor;

  /// No description provided for @subtitleBackground.
  ///
  /// In ar, this message translates to:
  /// **'خلفية الترجمة'**
  String get subtitleBackground;

  /// No description provided for @sleepTimerTitle.
  ///
  /// In ar, this message translates to:
  /// **'مؤقت النوم'**
  String get sleepTimerTitle;

  /// No description provided for @sleepOff.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف'**
  String get sleepOff;

  /// No description provided for @sleepMinutes.
  ///
  /// In ar, this message translates to:
  /// **'بعد {minutes} دقيقة'**
  String sleepMinutes(Object minutes);

  /// No description provided for @sleepEndOfEpisode.
  ///
  /// In ar, this message translates to:
  /// **'نهاية الحلقة'**
  String get sleepEndOfEpisode;

  /// No description provided for @sleepActiveTooltip.
  ///
  /// In ar, this message translates to:
  /// **'مؤقت النوم مفعّل'**
  String get sleepActiveTooltip;

  /// No description provided for @lockTooltip.
  ///
  /// In ar, this message translates to:
  /// **'قفل الشاشة'**
  String get lockTooltip;

  /// No description provided for @unlockTooltip.
  ///
  /// In ar, this message translates to:
  /// **'فتح الشاشة'**
  String get unlockTooltip;

  /// No description provided for @settingsTooltip.
  ///
  /// In ar, this message translates to:
  /// **'الإعدادات'**
  String get settingsTooltip;

  /// No description provided for @serversTooltip.
  ///
  /// In ar, this message translates to:
  /// **'السيرفرات'**
  String get serversTooltip;

  /// No description provided for @pipTooltip.
  ///
  /// In ar, this message translates to:
  /// **'صورة داخل صورة'**
  String get pipTooltip;

  /// No description provided for @aspectTooltip.
  ///
  /// In ar, this message translates to:
  /// **'نسبة العرض'**
  String get aspectTooltip;

  /// No description provided for @fitContain.
  ///
  /// In ar, this message translates to:
  /// **'ملء الشاشة'**
  String get fitContain;

  /// No description provided for @fitCover.
  ///
  /// In ar, this message translates to:
  /// **'تغطية'**
  String get fitCover;

  /// No description provided for @fitStretch.
  ///
  /// In ar, this message translates to:
  /// **'تمديد'**
  String get fitStretch;

  /// No description provided for @seekBackSeconds.
  ///
  /// In ar, this message translates to:
  /// **'رجوع {seconds} ثانية'**
  String seekBackSeconds(Object seconds);

  /// No description provided for @seekForwardSeconds.
  ///
  /// In ar, this message translates to:
  /// **'تقديم {seconds} ثانية'**
  String seekForwardSeconds(Object seconds);

  /// No description provided for @settingsSectionAppearance.
  ///
  /// In ar, this message translates to:
  /// **'الظهور والعرض'**
  String get settingsSectionAppearance;

  /// No description provided for @settingsSectionContent.
  ///
  /// In ar, this message translates to:
  /// **'المحتوى'**
  String get settingsSectionContent;

  /// No description provided for @contentSheetHint.
  ///
  /// In ar, this message translates to:
  /// **'المصادر غير المختارة تصبح غير مفعّلة تماماً.'**
  String get contentSheetHint;

  /// No description provided for @googleCancelledToast.
  ///
  /// In ar, this message translates to:
  /// **'تم إلغاء تسجيل الدخول بجوجل'**
  String get googleCancelledToast;

  /// No description provided for @googleSignedIn.
  ///
  /// In ar, this message translates to:
  /// **'تم تسجيل الدخول'**
  String get googleSignedIn;

  /// No description provided for @contentBlockedTitle.
  ///
  /// In ar, this message translates to:
  /// **'هذا المحتوى محجوب'**
  String get contentBlockedTitle;

  /// No description provided for @contentBlockedBody.
  ///
  /// In ar, this message translates to:
  /// **'هو محجوب بسبب إعداد المحتوى +18.'**
  String get contentBlockedBody;

  /// No description provided for @adultContentTitle.
  ///
  /// In ar, this message translates to:
  /// **'المحتوى +18'**
  String get adultContentTitle;

  /// No description provided for @adultContentHint.
  ///
  /// In ar, this message translates to:
  /// **'غير متاح لأقل من 18 سنة'**
  String get adultContentHint;

  /// No description provided for @adultLockedToast.
  ///
  /// In ar, this message translates to:
  /// **'غير متاح لأقل من 18 سنة'**
  String get adultLockedToast;

  /// No description provided for @adultConfirmTitle.
  ///
  /// In ar, this message translates to:
  /// **'إظهار المحتوى +18؟'**
  String get adultConfirmTitle;

  /// No description provided for @adultConfirmBody.
  ///
  /// In ar, this message translates to:
  /// **'سيظهر هذا المحتوى في كل شاشات التطبيق. يمكنك إخفاؤه في أي وقت.'**
  String get adultConfirmBody;

  /// No description provided for @settingsSectionPlayer.
  ///
  /// In ar, this message translates to:
  /// **'المشغل'**
  String get settingsSectionPlayer;

  /// No description provided for @settingsSectionDownloads.
  ///
  /// In ar, this message translates to:
  /// **'التنزيل والتخزين'**
  String get settingsSectionDownloads;

  /// No description provided for @settingsSectionNotifications.
  ///
  /// In ar, this message translates to:
  /// **'الإشعارات'**
  String get settingsSectionNotifications;

  /// No description provided for @randomAnimeAction.
  ///
  /// In ar, this message translates to:
  /// **'عرض أنمي عشوائي'**
  String get randomAnimeAction;

  /// No description provided for @dataSaverTitle.
  ///
  /// In ar, this message translates to:
  /// **'توفير البيانات'**
  String get dataSaverTitle;

  /// No description provided for @dataSaverOff.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف'**
  String get dataSaverOff;

  /// No description provided for @dataSaverMobile.
  ///
  /// In ar, this message translates to:
  /// **'عند استخدام بيانات الهاتف فقط'**
  String get dataSaverMobile;

  /// No description provided for @dataSaverAlways.
  ///
  /// In ar, this message translates to:
  /// **'دائمًا'**
  String get dataSaverAlways;

  /// No description provided for @detailsAction.
  ///
  /// In ar, this message translates to:
  /// **'التفاصيل'**
  String get detailsAction;

  /// No description provided for @addToLibrary.
  ///
  /// In ar, this message translates to:
  /// **'إضافة للمكتبة'**
  String get addToLibrary;

  /// No description provided for @copyTitleAction.
  ///
  /// In ar, this message translates to:
  /// **'نسخ الاسم'**
  String get copyTitleAction;

  /// No description provided for @selectAction.
  ///
  /// In ar, this message translates to:
  /// **'تحديد'**
  String get selectAction;

  /// No description provided for @selectAll.
  ///
  /// In ar, this message translates to:
  /// **'تحديد الكل'**
  String get selectAll;

  /// No description provided for @stepOf.
  ///
  /// In ar, this message translates to:
  /// **'الخطوة {current} من {total}'**
  String stepOf(int current, int total);

  /// No description provided for @selectionCount.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, zero{لا شيء محدد} one{عنصر واحد محدد} two{عنصران محددان} few{{count} عناصر محددة} many{{count} عنصرًا محددًا} other{{count} عنصر محدد}}'**
  String selectionCount(int count);

  /// No description provided for @deleteSelectedTitle.
  ///
  /// In ar, this message translates to:
  /// **'حذف الحلقات المحددة؟'**
  String get deleteSelectedTitle;

  /// No description provided for @deleteSelectedBody.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, zero{لن يُحذف شيء.} one{ستُحذف حلقة واحدة من هذا الجهاز.} two{ستُحذف حلقتان من هذا الجهاز.} few{ستُحذف {count} حلقات من هذا الجهاز.} many{سيُحذف {count} حلقة من هذا الجهاز.} other{سيُحذف {count} حلقة من هذا الجهاز.}}'**
  String deleteSelectedBody(int count);

  /// No description provided for @libraryMoved.
  ///
  /// In ar, this message translates to:
  /// **'نُقل إلى {section}'**
  String libraryMoved(String section);

  /// No description provided for @moveToSection.
  ///
  /// In ar, this message translates to:
  /// **'نقل إلى قسم آخر'**
  String get moveToSection;

  /// No description provided for @deleteDownloadAction.
  ///
  /// In ar, this message translates to:
  /// **'حذف التنزيل'**
  String get deleteDownloadAction;

  /// No description provided for @continueAction.
  ///
  /// In ar, this message translates to:
  /// **'متابعة المشاهدة'**
  String get continueAction;

  /// No description provided for @settingsSectionAbout.
  ///
  /// In ar, this message translates to:
  /// **'حول'**
  String get settingsSectionAbout;

  /// No description provided for @settingsLanguage.
  ///
  /// In ar, this message translates to:
  /// **'اللغة'**
  String get settingsLanguage;

  /// No description provided for @languageArabic.
  ///
  /// In ar, this message translates to:
  /// **'العربية'**
  String get languageArabic;

  /// No description provided for @languageEnglish.
  ///
  /// In ar, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @settingsTheme.
  ///
  /// In ar, this message translates to:
  /// **'السمة'**
  String get settingsTheme;

  /// No description provided for @themeSystem.
  ///
  /// In ar, this message translates to:
  /// **'تلقائي (حسب النظام)'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In ar, this message translates to:
  /// **'فاتح'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In ar, this message translates to:
  /// **'داكن'**
  String get themeDark;

  /// No description provided for @settingsAmoled.
  ///
  /// In ar, this message translates to:
  /// **'الوضع الأسود'**
  String get settingsAmoled;

  /// No description provided for @settingsAmoledHint.
  ///
  /// In ar, this message translates to:
  /// **'موصى به لشاشات AMOLED'**
  String get settingsAmoledHint;

  /// No description provided for @settingsFontSize.
  ///
  /// In ar, this message translates to:
  /// **'حجم الخط'**
  String get settingsFontSize;

  /// No description provided for @fontSizeSmall.
  ///
  /// In ar, this message translates to:
  /// **'صغير'**
  String get fontSizeSmall;

  /// No description provided for @fontSizeDefault.
  ///
  /// In ar, this message translates to:
  /// **'افتراضي'**
  String get fontSizeDefault;

  /// No description provided for @fontSizeLarge.
  ///
  /// In ar, this message translates to:
  /// **'كبير'**
  String get fontSizeLarge;

  /// No description provided for @settingsCardLayout.
  ///
  /// In ar, this message translates to:
  /// **'شكل البطاقات'**
  String get settingsCardLayout;

  /// No description provided for @cardLayoutList.
  ///
  /// In ar, this message translates to:
  /// **'قائمة'**
  String get cardLayoutList;

  /// No description provided for @cardLayoutGrid.
  ///
  /// In ar, this message translates to:
  /// **'شبكة'**
  String get cardLayoutGrid;

  /// No description provided for @settingsDigits.
  ///
  /// In ar, this message translates to:
  /// **'الأرقام'**
  String get settingsDigits;

  /// No description provided for @digitsWestern.
  ///
  /// In ar, this message translates to:
  /// **'إنجليزية (0123)'**
  String get digitsWestern;

  /// No description provided for @digitsArabic.
  ///
  /// In ar, this message translates to:
  /// **'عربية (٠١٢٣)'**
  String get digitsArabic;

  /// No description provided for @settingsDensity.
  ///
  /// In ar, this message translates to:
  /// **'كثافة العرض'**
  String get settingsDensity;

  /// No description provided for @densityComfortable.
  ///
  /// In ar, this message translates to:
  /// **'مريح'**
  String get densityComfortable;

  /// No description provided for @densityCompact.
  ///
  /// In ar, this message translates to:
  /// **'مضغوط'**
  String get densityCompact;

  /// No description provided for @durationMinutesShort.
  ///
  /// In ar, this message translates to:
  /// **'{count} د'**
  String durationMinutesShort(int count);

  /// No description provided for @durationHoursShort.
  ///
  /// In ar, this message translates to:
  /// **'{count} س'**
  String durationHoursShort(int count);

  /// No description provided for @durationHoursMinutes.
  ///
  /// In ar, this message translates to:
  /// **'{hours} س {minutes} د'**
  String durationHoursMinutes(int hours, int minutes);

  /// No description provided for @settingsDefaultQuality.
  ///
  /// In ar, this message translates to:
  /// **'الجودة الافتراضية'**
  String get settingsDefaultQuality;

  /// No description provided for @qualityHighest.
  ///
  /// In ar, this message translates to:
  /// **'الأعلى المتاحة'**
  String get qualityHighest;

  /// No description provided for @settingsDefaultSpeed.
  ///
  /// In ar, this message translates to:
  /// **'السرعة الافتراضية'**
  String get settingsDefaultSpeed;

  /// No description provided for @settingsSeekDuration.
  ///
  /// In ar, this message translates to:
  /// **'مدة التقديم بالنقر المزدوج'**
  String get settingsSeekDuration;

  /// No description provided for @secondsShort.
  ///
  /// In ar, this message translates to:
  /// **'‏{seconds} ث'**
  String secondsShort(int seconds);

  /// No description provided for @settingsGestures.
  ///
  /// In ar, this message translates to:
  /// **'الإيماءات'**
  String get settingsGestures;

  /// No description provided for @settingsAutoPlayNext.
  ///
  /// In ar, this message translates to:
  /// **'التشغيل التلقائي للحلقة التالية'**
  String get settingsAutoPlayNext;

  /// No description provided for @settingsSkipIntro.
  ///
  /// In ar, this message translates to:
  /// **'زر تخطّي المقدمة'**
  String get settingsSkipIntro;

  /// No description provided for @settingsResume.
  ///
  /// In ar, this message translates to:
  /// **'الاستئناف من آخر موضع'**
  String get settingsResume;

  /// No description provided for @settingsAutoPip.
  ///
  /// In ar, this message translates to:
  /// **'صورة داخل صورة تلقائياً'**
  String get settingsAutoPip;

  /// No description provided for @settingsSubtitles.
  ///
  /// In ar, this message translates to:
  /// **'الترجمة'**
  String get settingsSubtitles;

  /// No description provided for @subtitleBackgroundNone.
  ///
  /// In ar, this message translates to:
  /// **'بلا خلفية'**
  String get subtitleBackgroundNone;

  /// No description provided for @subtitleBackgroundSoft.
  ///
  /// In ar, this message translates to:
  /// **'شبه شفافة'**
  String get subtitleBackgroundSoft;

  /// No description provided for @subtitleBackgroundSolid.
  ///
  /// In ar, this message translates to:
  /// **'صلبة'**
  String get subtitleBackgroundSolid;

  /// No description provided for @subtitlePreview.
  ///
  /// In ar, this message translates to:
  /// **'هكذا تظهر الترجمة أثناء المشاهدة'**
  String get subtitlePreview;

  /// No description provided for @subtitleBackgroundLabel.
  ///
  /// In ar, this message translates to:
  /// **'الخلفية'**
  String get subtitleBackgroundLabel;

  /// No description provided for @settingsDownloadQuality.
  ///
  /// In ar, this message translates to:
  /// **'جودة التنزيل الافتراضية'**
  String get settingsDownloadQuality;

  /// No description provided for @settingsFallbackQuality.
  ///
  /// In ar, this message translates to:
  /// **'الجودة البديلة'**
  String get settingsFallbackQuality;

  /// No description provided for @settingsWifiOnly.
  ///
  /// In ar, this message translates to:
  /// **'التنزيل عبر Wi-Fi فقط'**
  String get settingsWifiOnly;

  /// No description provided for @settingsMaxSpeed.
  ///
  /// In ar, this message translates to:
  /// **'السرعة القصوى للتنزيل'**
  String get settingsMaxSpeed;

  /// No description provided for @speedUnlimited.
  ///
  /// In ar, this message translates to:
  /// **'غير محدودة'**
  String get speedUnlimited;

  /// No description provided for @speedLimit.
  ///
  /// In ar, this message translates to:
  /// **'{speed} م.ب/ث'**
  String speedLimit(String speed);

  /// No description provided for @settingsConcurrent.
  ///
  /// In ar, this message translates to:
  /// **'عدد التنزيلات المتزامنة'**
  String get settingsConcurrent;

  /// No description provided for @settingsDeleteAfterWatch.
  ///
  /// In ar, this message translates to:
  /// **'حذف الحلقة بعد مشاهدتها'**
  String get settingsDeleteAfterWatch;

  /// No description provided for @settingsShowInGallery.
  ///
  /// In ar, this message translates to:
  /// **'إظهار الحلقات في معرض الجهاز'**
  String get settingsShowInGallery;

  /// No description provided for @downloadRemoved.
  ///
  /// In ar, this message translates to:
  /// **'تم حذف الملف من الجهاز'**
  String get downloadRemoved;

  /// No description provided for @settingsStorageUsed.
  ///
  /// In ar, this message translates to:
  /// **'المساحة المستخدمة'**
  String get settingsStorageUsed;

  /// No description provided for @settingsClearCache.
  ///
  /// In ar, this message translates to:
  /// **'مسح ذاكرة التخزين المؤقت'**
  String get settingsClearCache;

  /// No description provided for @cacheClearTitle.
  ///
  /// In ar, this message translates to:
  /// **'مسح ذاكرة التخزين المؤقت'**
  String get cacheClearTitle;

  /// No description provided for @cacheClearBody.
  ///
  /// In ar, this message translates to:
  /// **'سيتم حذف الصور المؤقتة وبيانات المصادر. لن تتأثر مكتبتك أو تقدّم المشاهدة.'**
  String get cacheClearBody;

  /// No description provided for @cacheCleared.
  ///
  /// In ar, this message translates to:
  /// **'تم تحرير {size}'**
  String cacheCleared(String size);

  /// No description provided for @actionClear.
  ///
  /// In ar, this message translates to:
  /// **'مسح'**
  String get actionClear;

  /// No description provided for @sizeKb.
  ///
  /// In ar, this message translates to:
  /// **'{value} ك.ب'**
  String sizeKb(String value);

  /// No description provided for @sizeMb.
  ///
  /// In ar, this message translates to:
  /// **'{value} م.ب'**
  String sizeMb(String value);

  /// No description provided for @settingsNewEpisodes.
  ///
  /// In ar, this message translates to:
  /// **'إشعارات الحلقات الجديدة'**
  String get settingsNewEpisodes;

  /// No description provided for @settingsLibraryAlerts.
  ///
  /// In ar, this message translates to:
  /// **'إشعارات أعمال مكتبتي'**
  String get settingsLibraryAlerts;

  /// No description provided for @settingsQuietHours.
  ///
  /// In ar, this message translates to:
  /// **'وقت الهدوء'**
  String get settingsQuietHours;

  /// No description provided for @settingsQuietFrom.
  ///
  /// In ar, this message translates to:
  /// **'من'**
  String get settingsQuietFrom;

  /// No description provided for @settingsQuietTo.
  ///
  /// In ar, this message translates to:
  /// **'إلى'**
  String get settingsQuietTo;

  /// No description provided for @notificationsDenied.
  ///
  /// In ar, this message translates to:
  /// **'الإشعارات محظورة من إعدادات النظام'**
  String get notificationsDenied;

  /// No description provided for @openSettingsAction.
  ///
  /// In ar, this message translates to:
  /// **'الإعدادات'**
  String get openSettingsAction;

  /// No description provided for @notificationNewEpisodesChannel.
  ///
  /// In ar, this message translates to:
  /// **'حلقات جديدة'**
  String get notificationNewEpisodesChannel;

  /// No description provided for @notificationLibraryChannel.
  ///
  /// In ar, this message translates to:
  /// **'أعمال مكتبتي'**
  String get notificationLibraryChannel;

  /// No description provided for @settingsCheckUpdates.
  ///
  /// In ar, this message translates to:
  /// **'التحقق من التحديثات'**
  String get settingsCheckUpdates;

  /// No description provided for @settingsChangelog.
  ///
  /// In ar, this message translates to:
  /// **'سجل التغييرات'**
  String get settingsChangelog;

  /// No description provided for @versionLabel.
  ///
  /// In ar, this message translates to:
  /// **'الإصدار {version}'**
  String versionLabel(String version);

  /// No description provided for @updateAvailableTitle.
  ///
  /// In ar, this message translates to:
  /// **'إصدار جديد متاح'**
  String updateAvailableTitle(String version);

  /// No description provided for @updateDownload.
  ///
  /// In ar, this message translates to:
  /// **'تحميل'**
  String get updateDownload;

  /// No description provided for @upToDate.
  ///
  /// In ar, this message translates to:
  /// **'أنت تستخدم أحدث إصدار'**
  String get upToDate;

  /// No description provided for @updateCheckFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر التحقق من التحديثات'**
  String get updateCheckFailed;

  /// No description provided for @changelogEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد ملاحظات لهذا الإصدار'**
  String get changelogEmpty;

  /// No description provided for @profileSaved.
  ///
  /// In ar, this message translates to:
  /// **'تم تحديث الملف الشخصي'**
  String get profileSaved;

  /// No description provided for @avatarPickFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر اختيار الصورة'**
  String get avatarPickFailed;

  /// No description provided for @profilePhoto.
  ///
  /// In ar, this message translates to:
  /// **'الصورة الشخصية'**
  String get profilePhoto;

  /// No description provided for @signOutAction.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الخروج'**
  String get signOutAction;

  /// No description provided for @signOutTitle.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الخروج'**
  String get signOutTitle;

  /// No description provided for @signOutBody.
  ///
  /// In ar, this message translates to:
  /// **'هل تريد تسجيل الخروج من حسابك؟'**
  String get signOutBody;

  /// No description provided for @signOutUnsyncedBody.
  ///
  /// In ar, this message translates to:
  /// **'هناك تغييرات لم تتم مزامنتها وستُفقد عند تسجيل الخروج.'**
  String get signOutUnsyncedBody;

  /// No description provided for @downloadsTitle.
  ///
  /// In ar, this message translates to:
  /// **'التنزيلات'**
  String get downloadsTitle;

  /// No description provided for @downloadsTabActive.
  ///
  /// In ar, this message translates to:
  /// **'قيد التنزيل'**
  String get downloadsTabActive;

  /// No description provided for @downloadsTabCompleted.
  ///
  /// In ar, this message translates to:
  /// **'المكتملة'**
  String get downloadsTabCompleted;

  /// No description provided for @downloadAction.
  ///
  /// In ar, this message translates to:
  /// **'تنزيل'**
  String get downloadAction;

  /// No description provided for @downloadAll.
  ///
  /// In ar, this message translates to:
  /// **'تنزيل الكل'**
  String get downloadAll;

  /// No description provided for @downloadAllTitle.
  ///
  /// In ar, this message translates to:
  /// **'تنزيل كل الحلقات؟'**
  String get downloadAllTitle;

  /// No description provided for @downloadAllBody.
  ///
  /// In ar, this message translates to:
  /// **'ستُنزّل {count} حلقة من النطاق المحدد بجودة التنزيل الافتراضية.'**
  String downloadAllBody(int count);

  /// No description provided for @downloadNext.
  ///
  /// In ar, this message translates to:
  /// **'الحلقة التالية'**
  String get downloadNext;

  /// No description provided for @downloadNextThree.
  ///
  /// In ar, this message translates to:
  /// **'الحلقات الثلاث التالية'**
  String get downloadNextThree;

  /// No description provided for @downloadNextFive.
  ///
  /// In ar, this message translates to:
  /// **'الحلقات الخمس التالية'**
  String get downloadNextFive;

  /// No description provided for @downloadRemaining.
  ///
  /// In ar, this message translates to:
  /// **'كل الحلقات المتبقية'**
  String get downloadRemaining;

  /// No description provided for @downloadPause.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف مؤقت'**
  String get downloadPause;

  /// No description provided for @downloadResume.
  ///
  /// In ar, this message translates to:
  /// **'استئناف'**
  String get downloadResume;

  /// No description provided for @downloadCancel.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء التنزيل'**
  String get downloadCancel;

  /// No description provided for @downloadDelete.
  ///
  /// In ar, this message translates to:
  /// **'حذف التنزيل'**
  String get downloadDelete;

  /// No description provided for @downloadPlay.
  ///
  /// In ar, this message translates to:
  /// **'تشغيل'**
  String get downloadPlay;

  /// No description provided for @downloadPausedAll.
  ///
  /// In ar, this message translates to:
  /// **'أُوقف كل التنزيلات'**
  String get downloadPausedAll;

  /// No description provided for @downloadsPauseAll.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف الكل'**
  String get downloadsPauseAll;

  /// No description provided for @downloadsResumeAll.
  ///
  /// In ar, this message translates to:
  /// **'استئناف الكل'**
  String get downloadsResumeAll;

  /// No description provided for @downloadQueued.
  ///
  /// In ar, this message translates to:
  /// **'في الانتظار'**
  String get downloadQueued;

  /// No description provided for @downloadPaused.
  ///
  /// In ar, this message translates to:
  /// **'متوقف'**
  String get downloadPaused;

  /// No description provided for @downloadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر إكمال التنزيل'**
  String get downloadFailed;

  /// No description provided for @downloadCorrupt.
  ///
  /// In ar, this message translates to:
  /// **'الملف تالف'**
  String get downloadCorrupt;

  /// No description provided for @downloadRedownload.
  ///
  /// In ar, this message translates to:
  /// **'إعادة التنزيل'**
  String get downloadRedownload;

  /// No description provided for @downloadUnavailable.
  ///
  /// In ar, this message translates to:
  /// **'هذا العمل غير متاح للتنزيل حالياً'**
  String get downloadUnavailable;

  /// No description provided for @downloadStorageFull.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد مساحة كافية لبدء التنزيل'**
  String get downloadStorageFull;

  /// No description provided for @downloadPausedOffWifi.
  ///
  /// In ar, this message translates to:
  /// **'أُوقف التنزيل مؤقتاً حتى تعود إلى شبكة Wi-Fi'**
  String get downloadPausedOffWifi;

  /// No description provided for @downloadStartFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر بدء التنزيل'**
  String get downloadStartFailed;

  /// No description provided for @downloadStarted.
  ///
  /// In ar, this message translates to:
  /// **'بدأ التنزيل'**
  String get downloadStarted;

  /// No description provided for @downloadsEmptyActive.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد تنزيل في هذه اللحظة'**
  String get downloadsEmptyActive;

  /// No description provided for @downloadsEmptyCompleted.
  ///
  /// In ar, this message translates to:
  /// **'لم تنزّل أي حلقة بعد'**
  String get downloadsEmptyCompleted;

  /// No description provided for @downloadsStorageSummary.
  ///
  /// In ar, this message translates to:
  /// **'{used} مستخدمة من التنزيلات • {free} متاحة'**
  String downloadsStorageSummary(String used, String free);

  /// No description provided for @downloadsGroupCount.
  ///
  /// In ar, this message translates to:
  /// **'{count} حلقة • {size}'**
  String downloadsGroupCount(int count, String size);

  /// No description provided for @downloadEpisodeLine.
  ///
  /// In ar, this message translates to:
  /// **'الحلقة {number} • {quality}'**
  String downloadEpisodeLine(int number, String quality);

  /// No description provided for @downloadOfTotal.
  ///
  /// In ar, this message translates to:
  /// **'{done} من {total}'**
  String downloadOfTotal(String done, String total);

  /// No description provided for @downloadSpeedLabel.
  ///
  /// In ar, this message translates to:
  /// **'{speed}/ث'**
  String downloadSpeedLabel(String speed);

  /// No description provided for @downloadDeleteGroupTitle.
  ///
  /// In ar, this message translates to:
  /// **'حذف حلقات هذا العمل؟'**
  String get downloadDeleteGroupTitle;

  /// No description provided for @downloadDeleteGroupBody.
  ///
  /// In ar, this message translates to:
  /// **'ستُحذف {count} حلقة من «{title}» من التنزيلات.'**
  String downloadDeleteGroupBody(int count, String title);

  /// No description provided for @downloadsDeleteAllTitle.
  ///
  /// In ar, this message translates to:
  /// **'حذف كل التنزيلات؟'**
  String get downloadsDeleteAllTitle;

  /// No description provided for @downloadsDeleteAllBody.
  ///
  /// In ar, this message translates to:
  /// **'ستُحذف كل الحلقات المنزّلة. تبقى مكتبتك وسجل المشاهدة كما هما.'**
  String get downloadsDeleteAllBody;

  /// No description provided for @downloadDeleted.
  ///
  /// In ar, this message translates to:
  /// **'حُذف التنزيل'**
  String get downloadDeleted;

  /// No description provided for @downloadUndo.
  ///
  /// In ar, this message translates to:
  /// **'تراجع'**
  String get downloadUndo;

  /// No description provided for @downloadRetry.
  ///
  /// In ar, this message translates to:
  /// **'إعادة المحاولة'**
  String get downloadRetry;

  /// No description provided for @downloadOfflineReady.
  ///
  /// In ar, this message translates to:
  /// **'متاح دون اتصال'**
  String get downloadOfflineReady;

  /// No description provided for @downloadNotificationChannel.
  ///
  /// In ar, this message translates to:
  /// **'التنزيلات'**
  String get downloadNotificationChannel;

  /// No description provided for @settingsDeleteAllDownloads.
  ///
  /// In ar, this message translates to:
  /// **'حذف كل التنزيلات'**
  String get settingsDeleteAllDownloads;

  /// No description provided for @profileTitle.
  ///
  /// In ar, this message translates to:
  /// **'الملف الشخصي'**
  String get profileTitle;

  /// No description provided for @accountInfoSection.
  ///
  /// In ar, this message translates to:
  /// **'معلومات الحساب'**
  String get accountInfoSection;

  /// No description provided for @accountSettingsSection.
  ///
  /// In ar, this message translates to:
  /// **'إعدادات الحساب'**
  String get accountSettingsSection;

  /// No description provided for @displayNameLabel.
  ///
  /// In ar, this message translates to:
  /// **'الاسم الظاهر'**
  String get displayNameLabel;

  /// No description provided for @usernameLabel.
  ///
  /// In ar, this message translates to:
  /// **'اسم المستخدم'**
  String get usernameLabel;

  /// No description provided for @emailLabel.
  ///
  /// In ar, this message translates to:
  /// **'البريد الإلكتروني'**
  String get emailLabel;

  /// No description provided for @ageLabel.
  ///
  /// In ar, this message translates to:
  /// **'السن'**
  String get ageLabel;

  /// No description provided for @monthJanuary.
  ///
  /// In ar, this message translates to:
  /// **'يناير'**
  String get monthJanuary;

  /// No description provided for @monthFebruary.
  ///
  /// In ar, this message translates to:
  /// **'فبراير'**
  String get monthFebruary;

  /// No description provided for @monthMarch.
  ///
  /// In ar, this message translates to:
  /// **'مارس'**
  String get monthMarch;

  /// No description provided for @monthApril.
  ///
  /// In ar, this message translates to:
  /// **'أبريل'**
  String get monthApril;

  /// No description provided for @monthMay.
  ///
  /// In ar, this message translates to:
  /// **'مايو'**
  String get monthMay;

  /// No description provided for @monthJune.
  ///
  /// In ar, this message translates to:
  /// **'يونيو'**
  String get monthJune;

  /// No description provided for @monthJuly.
  ///
  /// In ar, this message translates to:
  /// **'يوليو'**
  String get monthJuly;

  /// No description provided for @monthAugust.
  ///
  /// In ar, this message translates to:
  /// **'أغسطس'**
  String get monthAugust;

  /// No description provided for @monthSeptember.
  ///
  /// In ar, this message translates to:
  /// **'سبتمبر'**
  String get monthSeptember;

  /// No description provided for @monthOctober.
  ///
  /// In ar, this message translates to:
  /// **'أكتوبر'**
  String get monthOctober;

  /// No description provided for @monthNovember.
  ///
  /// In ar, this message translates to:
  /// **'نوفمبر'**
  String get monthNovember;

  /// No description provided for @monthDecember.
  ///
  /// In ar, this message translates to:
  /// **'ديسمبر'**
  String get monthDecember;

  /// No description provided for @confirmAction.
  ///
  /// In ar, this message translates to:
  /// **'تأكيد'**
  String get confirmAction;

  /// No description provided for @birthDateTooYoung.
  ///
  /// In ar, this message translates to:
  /// **'العمر الأدنى 13 سنة — اختر تاريخاً أقدم'**
  String get birthDateTooYoung;

  /// No description provided for @birthDateLockedToast.
  ///
  /// In ar, this message translates to:
  /// **'لا يمكن تغيير تاريخ الميلاد'**
  String get birthDateLockedToast;

  /// No description provided for @countryLockedToast.
  ///
  /// In ar, this message translates to:
  /// **'لا يمكن تغيير الدولة'**
  String get countryLockedToast;

  /// No description provided for @birthDateCountryImmutableTitle.
  ///
  /// In ar, this message translates to:
  /// **'لا يمكن تغيير تاريخ الميلاد والدولة بعد الحفظ'**
  String get birthDateCountryImmutableTitle;

  /// No description provided for @birthDateCountryImmutableBody.
  ///
  /// In ar, this message translates to:
  /// **'راجع التاريخ والدولة قبل التأكيد، فهما لا يُعدّلان لاحقاً.'**
  String get birthDateCountryImmutableBody;

  /// No description provided for @countryLabel.
  ///
  /// In ar, this message translates to:
  /// **'الدولة'**
  String get countryLabel;

  /// No description provided for @appLanguageLabel.
  ///
  /// In ar, this message translates to:
  /// **'اللغة المفضلة'**
  String get appLanguageLabel;

  /// No description provided for @joinedLabel.
  ///
  /// In ar, this message translates to:
  /// **'تاريخ الانضمام'**
  String get joinedLabel;

  /// No description provided for @notSet.
  ///
  /// In ar, this message translates to:
  /// **'غير محدد'**
  String get notSet;

  /// No description provided for @ageYears.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, =0{أقل من سنة} =1{سنة واحدة} =2{سنتان} few{{count} سنوات} many{{count} سنة} other{{count} سنة}}'**
  String ageYears(int count);

  /// No description provided for @agePickerTitle.
  ///
  /// In ar, this message translates to:
  /// **'اختر السن'**
  String get agePickerTitle;

  /// No description provided for @countryPickerTitle.
  ///
  /// In ar, this message translates to:
  /// **'اختر الدولة'**
  String get countryPickerTitle;

  /// No description provided for @searchCountry.
  ///
  /// In ar, this message translates to:
  /// **'ابحث عن دولة'**
  String get searchCountry;

  /// No description provided for @saveChanges.
  ///
  /// In ar, this message translates to:
  /// **'حفظ'**
  String get saveChanges;

  /// No description provided for @changePasswordTitle.
  ///
  /// In ar, this message translates to:
  /// **'تغيير كلمة المرور'**
  String get changePasswordTitle;

  /// No description provided for @currentPasswordLabel.
  ///
  /// In ar, this message translates to:
  /// **'كلمة المرور الحالية'**
  String get currentPasswordLabel;

  /// No description provided for @newPasswordLabel.
  ///
  /// In ar, this message translates to:
  /// **'كلمة المرور الجديدة'**
  String get newPasswordLabel;

  /// No description provided for @confirmPasswordLabel.
  ///
  /// In ar, this message translates to:
  /// **'تأكيد كلمة المرور'**
  String get confirmPasswordLabel;

  /// No description provided for @passwordUpdated.
  ///
  /// In ar, this message translates to:
  /// **'تم تغيير كلمة المرور'**
  String get passwordUpdated;

  /// No description provided for @linkingTitle.
  ///
  /// In ar, this message translates to:
  /// **'الربط'**
  String get linkingTitle;

  /// No description provided for @linkedStatus.
  ///
  /// In ar, this message translates to:
  /// **'مرتبط'**
  String get linkedStatus;

  /// No description provided for @googleProviderLabel.
  ///
  /// In ar, this message translates to:
  /// **'جوجل'**
  String get googleProviderLabel;

  /// No description provided for @emailProviderLabel.
  ///
  /// In ar, this message translates to:
  /// **'البريد الإلكتروني'**
  String get emailProviderLabel;

  /// No description provided for @linkAction.
  ///
  /// In ar, this message translates to:
  /// **'ربط'**
  String get linkAction;

  /// No description provided for @providerLinked.
  ///
  /// In ar, this message translates to:
  /// **'تم ربط الحساب'**
  String get providerLinked;

  /// No description provided for @syncLabel.
  ///
  /// In ar, this message translates to:
  /// **'المزامنة'**
  String get syncLabel;

  /// No description provided for @deleteAccountAction.
  ///
  /// In ar, this message translates to:
  /// **'حذف الحساب'**
  String get deleteAccountAction;

  /// No description provided for @deleteAccountTitle.
  ///
  /// In ar, this message translates to:
  /// **'حذف حسابك؟'**
  String get deleteAccountTitle;

  /// No description provided for @deleteAccountBody.
  ///
  /// In ar, this message translates to:
  /// **'سيُحذف حسابك وبياناته من هذا الجهاز نهائياً.'**
  String get deleteAccountBody;

  /// No description provided for @deleteAccountFieldLabel.
  ///
  /// In ar, this message translates to:
  /// **'اكتب الكلمة للتأكيد'**
  String get deleteAccountFieldLabel;

  /// No description provided for @deleteAccountMismatch.
  ///
  /// In ar, this message translates to:
  /// **'الكلمة غير مطابقة.'**
  String get deleteAccountMismatch;

  /// No description provided for @accountDeleted.
  ///
  /// In ar, this message translates to:
  /// **'تم حذف الحساب'**
  String get accountDeleted;

  /// No description provided for @chooseFromGallery.
  ///
  /// In ar, this message translates to:
  /// **'اختيار من المعرض'**
  String get chooseFromGallery;

  /// No description provided for @removePhoto.
  ///
  /// In ar, this message translates to:
  /// **'إزالة الصورة'**
  String get removePhoto;

  /// No description provided for @photoRemoved.
  ///
  /// In ar, this message translates to:
  /// **'أُزيلت الصورة'**
  String get photoRemoved;

  /// No description provided for @guestProfileBody.
  ///
  /// In ar, this message translates to:
  /// **'سجّل الدخول لحفظ مكتبتك ووأنميcatك على كل أجهزتك.'**
  String get guestProfileBody;

  /// No description provided for @guestSyncPromptTitle.
  ///
  /// In ar, this message translates to:
  /// **'المزامنة تتطلب حساباً'**
  String get guestSyncPromptTitle;

  /// No description provided for @guestSyncPromptBody.
  ///
  /// In ar, this message translates to:
  /// **'أنشئ حساباً لمزامنة مكتبتك وتقدم المشاهدة والإحصائيات عبر أجهزتك.'**
  String get guestSyncPromptBody;

  /// No description provided for @continueWatchingSection.
  ///
  /// In ar, this message translates to:
  /// **'تابع المشاهدة'**
  String get continueWatchingSection;

  /// No description provided for @continueNextEpisode.
  ///
  /// In ar, this message translates to:
  /// **'الحلقة التالية {number}'**
  String continueNextEpisode(int number);

  /// No description provided for @continueEpisodeRemaining.
  ///
  /// In ar, this message translates to:
  /// **'الحلقة {number} • متبقٍ {minutes} د'**
  String continueEpisodeRemaining(int number, int minutes);

  /// No description provided for @continueRemove.
  ///
  /// In ar, this message translates to:
  /// **'إزالة من تابع المشاهدة'**
  String get continueRemove;

  /// No description provided for @continueRemoved.
  ///
  /// In ar, this message translates to:
  /// **'أُزيلت من تابع المشاهدة'**
  String get continueRemoved;

  /// No description provided for @actionFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر إتمام الإجراء'**
  String get actionFailed;

  /// No description provided for @markWatchedAction.
  ///
  /// In ar, this message translates to:
  /// **'تعليم كمُشاهدة'**
  String get markWatchedAction;

  /// No description provided for @librarySearchHint.
  ///
  /// In ar, this message translates to:
  /// **'ابحث في مكتبتك'**
  String get librarySearchHint;

  /// No description provided for @librarySearchEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا شيء يطابق بحثك'**
  String get librarySearchEmpty;

  /// No description provided for @sortByTitle.
  ///
  /// In ar, this message translates to:
  /// **'ترتيب'**
  String get sortByTitle;

  /// No description provided for @sortLastUpdated.
  ///
  /// In ar, this message translates to:
  /// **'آخر تحديث'**
  String get sortLastUpdated;

  /// No description provided for @sortDateAdded.
  ///
  /// In ar, this message translates to:
  /// **'تاريخ الإضافة'**
  String get sortDateAdded;

  /// No description provided for @sortAlphabeticalLabel.
  ///
  /// In ar, this message translates to:
  /// **'أبجدياً'**
  String get sortAlphabeticalLabel;

  /// No description provided for @sortTopRatedLabel.
  ///
  /// In ar, this message translates to:
  /// **'الأعلى تقييماً'**
  String get sortTopRatedLabel;

  /// No description provided for @sortAscending.
  ///
  /// In ar, this message translates to:
  /// **'تصاعدي'**
  String get sortAscending;

  /// No description provided for @sortDescending.
  ///
  /// In ar, this message translates to:
  /// **'تنازلي'**
  String get sortDescending;

  /// No description provided for @recentSearchesTitle.
  ///
  /// In ar, this message translates to:
  /// **'عمليات البحث الأخيرة'**
  String get recentSearchesTitle;

  /// No description provided for @clearAllSearches.
  ///
  /// In ar, this message translates to:
  /// **'مسح الكل'**
  String get clearAllSearches;

  /// No description provided for @removeSearchAction.
  ///
  /// In ar, this message translates to:
  /// **'إزالة'**
  String get removeSearchAction;

  /// No description provided for @updateAvailableBody.
  ///
  /// In ar, this message translates to:
  /// **'أنيلورد {version} جاهز بإصلاحات وتحسينات.'**
  String updateAvailableBody(String version);

  /// No description provided for @updateRequiredTitle.
  ///
  /// In ar, this message translates to:
  /// **'التحديث مطلوب'**
  String get updateRequiredTitle;

  /// No description provided for @updateRequiredBody.
  ///
  /// In ar, this message translates to:
  /// **'هذا الإصدار لم يعد قادراً على تحميل المحتوى. حدّث إلى أنيلورد {version} للمتابعة.'**
  String updateRequiredBody(String version);

  /// No description provided for @updateNowAction.
  ///
  /// In ar, this message translates to:
  /// **'تحديث'**
  String get updateNowAction;

  /// No description provided for @updateLaterAction.
  ///
  /// In ar, this message translates to:
  /// **'لاحقاً'**
  String get updateLaterAction;

  /// No description provided for @newVersionTitle.
  ///
  /// In ar, this message translates to:
  /// **'إصدار جديد متاح'**
  String get newVersionTitle;

  /// No description provided for @updateSheetTitle.
  ///
  /// In ar, this message translates to:
  /// **'تحديث جديد متاح'**
  String get updateSheetTitle;

  /// No description provided for @updateSheetSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'نسخة أحدث من أنيلورد جاهزة للتنزيل.'**
  String get updateSheetSubtitle;

  /// No description provided for @updateCurrentVersion.
  ///
  /// In ar, this message translates to:
  /// **'النسخة الحالية'**
  String get updateCurrentVersion;

  /// No description provided for @updateNewVersion.
  ///
  /// In ar, this message translates to:
  /// **'النسخة الجديدة'**
  String get updateNewVersion;

  /// No description provided for @updateSizeLabel.
  ///
  /// In ar, this message translates to:
  /// **'حجم التحديث'**
  String get updateSizeLabel;

  /// No description provided for @updateHighlightsTitle.
  ///
  /// In ar, this message translates to:
  /// **'الجديد في هذا الإصدار'**
  String get updateHighlightsTitle;

  /// No description provided for @updateHighlightsFallback.
  ///
  /// In ar, this message translates to:
  /// **'إصلاحات وتحسينات في السرعة والاستقرار.'**
  String get updateHighlightsFallback;

  /// No description provided for @updateDownloadingLabel.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ التنزيل'**
  String get updateDownloadingLabel;

  /// No description provided for @updateDownloadPercent.
  ///
  /// In ar, this message translates to:
  /// **'{percent}%'**
  String updateDownloadPercent(int percent);

  /// No description provided for @updateDownloadFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تنزيل التحديث. تحقق من اتصالك ثم أعد المحاولة.'**
  String get updateDownloadFailed;

  /// No description provided for @updateInstallNow.
  ///
  /// In ar, this message translates to:
  /// **'تثبيت التحديث'**
  String get updateInstallNow;

  /// No description provided for @updateReadyToInstall.
  ///
  /// In ar, this message translates to:
  /// **'اكتمل التنزيل. أكمل التثبيت من نافذة النظام.'**
  String get updateReadyToInstall;

  /// No description provided for @updateOpenPage.
  ///
  /// In ar, this message translates to:
  /// **'فتح صفحة الإصدار'**
  String get updateOpenPage;

  /// No description provided for @updateNotificationTitle.
  ///
  /// In ar, this message translates to:
  /// **'تحديث جديد متاح'**
  String get updateNotificationTitle;

  /// No description provided for @updateNotificationBody.
  ///
  /// In ar, this message translates to:
  /// **'أنيلورد {version} متاح الآن. اضغط لتنزيله وتثبيته.'**
  String updateNotificationBody(String version);

  /// No description provided for @updateNotificationChannel.
  ///
  /// In ar, this message translates to:
  /// **'تحديثات التطبيق'**
  String get updateNotificationChannel;

  /// No description provided for @playerFailedTitle.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تشغيل هذه الحلقة'**
  String get playerFailedTitle;

  /// No description provided for @playerFailedBody.
  ///
  /// In ar, this message translates to:
  /// **'أعد المحاولة، أو اختر خادماً آخر من صفحة التفاصيل.'**
  String get playerFailedBody;

  /// No description provided for @routeFailedTitle.
  ///
  /// In ar, this message translates to:
  /// **'هذه الصفحة غير متاحة'**
  String get routeFailedTitle;

  /// No description provided for @routeFailedBody.
  ///
  /// In ar, this message translates to:
  /// **'الرابط غير صالح. ارجع ثم أعد المحاولة.'**
  String get routeFailedBody;

  /// No description provided for @backToHome.
  ///
  /// In ar, this message translates to:
  /// **'العودة للرئيسية'**
  String get backToHome;

  /// No description provided for @librarySaveFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر الحفظ في المكتبة'**
  String get librarySaveFailed;

  /// No description provided for @notificationsTitle.
  ///
  /// In ar, this message translates to:
  /// **'الإشعارات'**
  String get notificationsTitle;

  /// No description provided for @notificationsMarkAllRead.
  ///
  /// In ar, this message translates to:
  /// **'تعليم الكل كمقروء'**
  String get notificationsMarkAllRead;

  /// No description provided for @notificationsClearAllTitle.
  ///
  /// In ar, this message translates to:
  /// **'مسح كل الإشعارات؟'**
  String get notificationsClearAllTitle;

  /// No description provided for @notificationsClearAllBody.
  ///
  /// In ar, this message translates to:
  /// **'ستُفرَّغ القائمة بالكامل. لا يمكن التراجع عن هذا الإجراء.'**
  String get notificationsClearAllBody;

  /// No description provided for @notificationsToday.
  ///
  /// In ar, this message translates to:
  /// **'اليوم'**
  String get notificationsToday;

  /// No description provided for @notificationsYesterday.
  ///
  /// In ar, this message translates to:
  /// **'أمس'**
  String get notificationsYesterday;

  /// No description provided for @notificationsOlder.
  ///
  /// In ar, this message translates to:
  /// **'أقدم'**
  String get notificationsOlder;

  /// No description provided for @notificationsEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا إشعارات بعد'**
  String get notificationsEmpty;

  /// No description provided for @downloadPreparing.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ التحضير'**
  String get downloadPreparing;

  /// No description provided for @downloadWaitingWifi.
  ///
  /// In ar, this message translates to:
  /// **'بانتظار Wi-Fi'**
  String get downloadWaitingWifi;

  /// No description provided for @downloadEtaMinutes.
  ///
  /// In ar, this message translates to:
  /// **'متبقٍ {minutes} د'**
  String downloadEtaMinutes(int minutes);

  /// No description provided for @settingsDownloadNotifications.
  ///
  /// In ar, this message translates to:
  /// **'إشعارات التنزيل'**
  String get settingsDownloadNotifications;

  /// No description provided for @settingsAutoResume.
  ///
  /// In ar, this message translates to:
  /// **'استئناف التنزيلات تلقائياً'**
  String get settingsAutoResume;

  /// No description provided for @downloadSelectEpisodes.
  ///
  /// In ar, this message translates to:
  /// **'اختيار الحلقات'**
  String get downloadSelectEpisodes;

  /// No description provided for @downloadSelectAll.
  ///
  /// In ar, this message translates to:
  /// **'الكل'**
  String get downloadSelectAll;

  /// No description provided for @downloadSelectUnwatched.
  ///
  /// In ar, this message translates to:
  /// **'غير المُشاهدة'**
  String get downloadSelectUnwatched;

  /// No description provided for @downloadSelectCurrentRange.
  ///
  /// In ar, this message translates to:
  /// **'النطاق الحالي'**
  String get downloadSelectCurrentRange;

  /// No description provided for @downloadSelectFromTo.
  ///
  /// In ar, this message translates to:
  /// **'من – إلى'**
  String get downloadSelectFromTo;

  /// No description provided for @downloadSelectedCount.
  ///
  /// In ar, this message translates to:
  /// **'تنزيل ({count})'**
  String downloadSelectedCount(int count);

  /// No description provided for @downloadSelectTitle.
  ///
  /// In ar, this message translates to:
  /// **'اختيار الحلقات'**
  String get downloadSelectTitle;

  /// No description provided for @downloadSelectQuality.
  ///
  /// In ar, this message translates to:
  /// **'الجودة'**
  String get downloadSelectQuality;

  /// No description provided for @episodeAvailableBanner.
  ///
  /// In ar, this message translates to:
  /// **'الحلقة {number} متوفرة الآن 🎉🎉'**
  String episodeAvailableBanner(int number);

  /// No description provided for @movieAvailableBanner.
  ///
  /// In ar, this message translates to:
  /// **'فيلم متوفر الآن 🎉🎉'**
  String get movieAvailableBanner;

  /// No description provided for @notificationFromLibrary.
  ///
  /// In ar, this message translates to:
  /// **'من مكتبتك'**
  String get notificationFromLibrary;

  /// No description provided for @notificationsEpisodeGroup.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, =0{لا حلقات جديدة} =1{حلقة جديدة} =2{حلقتان جديدتان} few{{count} حلقات جديدة} many{{count} حلقة جديدة} other{{count} حلقات جديدة}}'**
  String notificationsEpisodeGroup(int count);

  /// No description provided for @timeNow.
  ///
  /// In ar, this message translates to:
  /// **'الآن'**
  String get timeNow;

  /// No description provided for @timeMinutesAgo.
  ///
  /// In ar, this message translates to:
  /// **'قبل {minutes} د'**
  String timeMinutesAgo(int minutes);

  /// No description provided for @timeHoursAgo.
  ///
  /// In ar, this message translates to:
  /// **'قبل {hours} س'**
  String timeHoursAgo(int hours);

  /// No description provided for @timeDaysAgo.
  ///
  /// In ar, this message translates to:
  /// **'قبل {days} ي'**
  String timeDaysAgo(int days);

  /// No description provided for @notificationDeleted.
  ///
  /// In ar, this message translates to:
  /// **'تم حذف الإشعار'**
  String get notificationDeleted;

  /// No description provided for @setupLanguageTitle.
  ///
  /// In ar, this message translates to:
  /// **'اختر لغتك'**
  String get setupLanguageTitle;

  /// No description provided for @setupAppearanceTitle.
  ///
  /// In ar, this message translates to:
  /// **'كيف تفضّل المظهر؟'**
  String get setupAppearanceTitle;

  /// No description provided for @setupContentTitle.
  ///
  /// In ar, this message translates to:
  /// **'ماذا تحب أن تشاهد؟'**
  String get setupContentTitle;

  /// No description provided for @setupNotificationsTitle.
  ///
  /// In ar, this message translates to:
  /// **'تنبيهات الحلقات الجديدة'**
  String get setupNotificationsTitle;

  /// No description provided for @setupNotificationsCard.
  ///
  /// In ar, this message translates to:
  /// **'أبلغني عند نزول حلقة جديدة'**
  String get setupNotificationsCard;

  /// No description provided for @setupLater.
  ///
  /// In ar, this message translates to:
  /// **'يمكنك تغيير ذلك لاحقاً من الإعدادات.'**
  String get setupLater;

  /// No description provided for @setupPermissionsAction.
  ///
  /// In ar, this message translates to:
  /// **'مراجعة الصلاحيات'**
  String get setupPermissionsAction;

  /// No description provided for @setupNext.
  ///
  /// In ar, this message translates to:
  /// **'التالي'**
  String get setupNext;

  /// No description provided for @setupBack.
  ///
  /// In ar, this message translates to:
  /// **'رجوع'**
  String get setupBack;

  /// No description provided for @setupStart.
  ///
  /// In ar, this message translates to:
  /// **'ابدأ'**
  String get setupStart;

  /// No description provided for @setupBlack.
  ///
  /// In ar, this message translates to:
  /// **'أسود'**
  String get setupBlack;

  /// No description provided for @contentTitle.
  ///
  /// In ar, this message translates to:
  /// **'المحتوى'**
  String get contentTitle;

  /// No description provided for @contentAll.
  ///
  /// In ar, this message translates to:
  /// **'الكل'**
  String get contentAll;

  /// No description provided for @contentAnime.
  ///
  /// In ar, this message translates to:
  /// **'أنمي'**
  String get contentAnime;

  /// No description provided for @contentDubbed.
  ///
  /// In ar, this message translates to:
  /// **'أنمي مدبلج'**
  String get contentDubbed;

  /// No description provided for @contentUnavailable.
  ///
  /// In ar, this message translates to:
  /// **'غير متاح'**
  String get contentUnavailable;

  /// No description provided for @detailsUnavailableTitle.
  ///
  /// In ar, this message translates to:
  /// **'هذا العمل لم يعد متاحاً'**
  String get detailsUnavailableTitle;

  /// No description provided for @detailsUnavailableBody.
  ///
  /// In ar, this message translates to:
  /// **'بقي في مكتبتك وسجلك، لكنه لم يعد متوفراً للمشاهدة.'**
  String get detailsUnavailableBody;

  /// No description provided for @sourceHealthTitle.
  ///
  /// In ar, this message translates to:
  /// **'فحص المصادر'**
  String get sourceHealthTitle;

  /// No description provided for @sourceHealthRun.
  ///
  /// In ar, this message translates to:
  /// **'تشغيل الفحص'**
  String get sourceHealthRun;

  /// No description provided for @sourceHealthCopy.
  ///
  /// In ar, this message translates to:
  /// **'نسخ التقرير'**
  String get sourceHealthCopy;

  /// No description provided for @sourceHealthCopied.
  ///
  /// In ar, this message translates to:
  /// **'تم نسخ التقرير'**
  String get sourceHealthCopied;

  /// No description provided for @sourceHealthEmpty.
  ///
  /// In ar, this message translates to:
  /// **'شغّل الفحص أولاً'**
  String get sourceHealthEmpty;

  /// No description provided for @sourceHealthHint.
  ///
  /// In ar, this message translates to:
  /// **'فحص سريع لكل مصدر مع الزمن والنتيجة. لا يحتوي التقرير على بيانات شخصية.'**
  String get sourceHealthHint;

  /// No description provided for @privacyTitle.
  ///
  /// In ar, this message translates to:
  /// **'الخصوصية والأمان'**
  String get privacyTitle;

  /// No description provided for @termsTitle.
  ///
  /// In ar, this message translates to:
  /// **'الشروط والأحكام'**
  String get termsTitle;

  /// No description provided for @settingsApply.
  ///
  /// In ar, this message translates to:
  /// **'تطبيق'**
  String get settingsApply;

  /// No description provided for @downloadPausedNotification.
  ///
  /// In ar, this message translates to:
  /// **'متوقف مؤقتاً'**
  String get downloadPausedNotification;

  /// No description provided for @downloadCompletedNotification.
  ///
  /// In ar, this message translates to:
  /// **'تم تنزيل الحلقة {number} ✅'**
  String downloadCompletedNotification(int number);

  /// No description provided for @downloadsRunningTitle.
  ///
  /// In ar, this message translates to:
  /// **'{count} تنزيلات قيد التشغيل'**
  String downloadsRunningTitle(int count);

  /// No description provided for @sizeGb.
  ///
  /// In ar, this message translates to:
  /// **'{value} ج.ب'**
  String sizeGb(String value);

  /// No description provided for @saveAction.
  ///
  /// In ar, this message translates to:
  /// **'حفظ'**
  String get saveAction;

  /// No description provided for @downloadNameLabel.
  ///
  /// In ar, this message translates to:
  /// **'اسم الملف'**
  String get downloadNameLabel;

  /// No description provided for @downloadNameForAll.
  ///
  /// In ar, this message translates to:
  /// **'اسم كل الحلقات'**
  String get downloadNameForAll;

  /// No description provided for @downloadRenameAction.
  ///
  /// In ar, this message translates to:
  /// **'إعادة تسمية'**
  String get downloadRenameAction;

  /// No description provided for @downloadApproximate.
  ///
  /// In ar, this message translates to:
  /// **'≈'**
  String get downloadApproximate;

  /// No description provided for @downloadTotalLine.
  ///
  /// In ar, this message translates to:
  /// **'الإجمالي {size}'**
  String downloadTotalLine(String size);

  /// No description provided for @downloadFreeSpace.
  ///
  /// In ar, this message translates to:
  /// **'متاح {free}'**
  String downloadFreeSpace(String free);

  /// No description provided for @downloadEpisodesCount.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, =1{حلقة واحدة} =2{حلقتان} few{{count} حلقات} many{{count} حلقة} other{{count} حلقة}}'**
  String downloadEpisodesCount(int count);

  /// No description provided for @diagnosticsTitle.
  ///
  /// In ar, this message translates to:
  /// **'التشخيص'**
  String get diagnosticsTitle;

  /// No description provided for @diagnosticsHint.
  ///
  /// In ar, this message translates to:
  /// **'سجل داخلي للحالات والأخطاء والزمن، لا يحتوي على أسماء المصادر أو عناوينها.'**
  String get diagnosticsHint;

  /// No description provided for @diagnosticsExport.
  ///
  /// In ar, this message translates to:
  /// **'تصدير السجل'**
  String get diagnosticsExport;

  /// No description provided for @diagnosticsClear.
  ///
  /// In ar, this message translates to:
  /// **'مسح السجل'**
  String get diagnosticsClear;

  /// No description provided for @diagnosticsCleared.
  ///
  /// In ar, this message translates to:
  /// **'تم مسح السجل'**
  String get diagnosticsCleared;

  /// No description provided for @diagnosticsEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد سجل بعد'**
  String get diagnosticsEmpty;

  /// No description provided for @diagnosticsExportFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تصدير السجل'**
  String get diagnosticsExportFailed;

  /// No description provided for @titleCopied.
  ///
  /// In ar, this message translates to:
  /// **'نُسخ الاسم'**
  String get titleCopied;

  /// No description provided for @permissionsTitle.
  ///
  /// In ar, this message translates to:
  /// **'قبل أن نبدأ'**
  String get permissionsTitle;

  /// No description provided for @permissionsStep.
  ///
  /// In ar, this message translates to:
  /// **'الصلاحية {step} من {total}'**
  String permissionsStep(int step, int total);

  /// No description provided for @permissionsAllow.
  ///
  /// In ar, this message translates to:
  /// **'السماح'**
  String get permissionsAllow;

  /// No description provided for @permissionsOpenSettings.
  ///
  /// In ar, this message translates to:
  /// **'فتح الإعدادات'**
  String get permissionsOpenSettings;

  /// No description provided for @permissionsLater.
  ///
  /// In ar, this message translates to:
  /// **'لاحقاً'**
  String get permissionsLater;

  /// No description provided for @permissionsDenied.
  ///
  /// In ar, this message translates to:
  /// **'لم يُمنح الإذن، يمكنك تفعيله من إعدادات الجهاز'**
  String get permissionsDenied;

  /// No description provided for @permissionNotificationsTitle.
  ///
  /// In ar, this message translates to:
  /// **'الإشعارات'**
  String get permissionNotificationsTitle;

  /// No description provided for @permissionNotificationsBody.
  ///
  /// In ar, this message translates to:
  /// **'حتى يظهر تنزيل الحلقات وتقدّمه في لوحة إشعارات جهازك، وتصلك الحلقات الجديدة.'**
  String get permissionNotificationsBody;

  /// No description provided for @permissionStorageTitle.
  ///
  /// In ar, this message translates to:
  /// **'التخزين'**
  String get permissionStorageTitle;

  /// No description provided for @permissionStorageBody.
  ///
  /// In ar, this message translates to:
  /// **'لحفظ الحلقات المنزّلة في ذاكرة الجهاز وقراءتها دون إنترنت.'**
  String get permissionStorageBody;

  /// No description provided for @permissionBackgroundTitle.
  ///
  /// In ar, this message translates to:
  /// **'العمل في الخلفية'**
  String get permissionBackgroundTitle;

  /// No description provided for @permissionBackgroundBody.
  ///
  /// In ar, this message translates to:
  /// **'ليكمل التنزيل وفحص الحلقات الجديدة بينما التطبيق في الخلفية.'**
  String get permissionBackgroundBody;

  /// No description provided for @permissionBatteryTitle.
  ///
  /// In ar, this message translates to:
  /// **'تحسين البطارية'**
  String get permissionBatteryTitle;

  /// No description provided for @permissionBatteryBody.
  ///
  /// In ar, this message translates to:
  /// **'استثناء التطبيق من تحسين البطارية يمنع النظام من قطع التنزيل الطويل.'**
  String get permissionBatteryBody;

  /// No description provided for @permissionMicrophoneTitle.
  ///
  /// In ar, this message translates to:
  /// **'الميكروفون'**
  String get permissionMicrophoneTitle;

  /// No description provided for @permissionMicrophoneBody.
  ///
  /// In ar, this message translates to:
  /// **'لبحث الصوت. اختياري — يُخفى البحث الصوتي إن لم يُمنح.'**
  String get permissionMicrophoneBody;

  /// No description provided for @watchStatsTitle.
  ///
  /// In ar, this message translates to:
  /// **'إحصائياتي'**
  String get watchStatsTitle;

  /// No description provided for @watchStatsQuickLabel.
  ///
  /// In ar, this message translates to:
  /// **'وقت المشاهدة'**
  String get watchStatsQuickLabel;

  /// No description provided for @watchStatsEpisodesLabel.
  ///
  /// In ar, this message translates to:
  /// **'حلقة'**
  String get watchStatsEpisodesLabel;

  /// No description provided for @watchStatsStreakLabel.
  ///
  /// In ar, this message translates to:
  /// **'أيام متتالية'**
  String get watchStatsStreakLabel;

  /// No description provided for @watchStatsThisWeek.
  ///
  /// In ar, this message translates to:
  /// **'هذا الأسبوع'**
  String get watchStatsThisWeek;

  /// No description provided for @watchStatsThisMonth.
  ///
  /// In ar, this message translates to:
  /// **'هذا الشهر'**
  String get watchStatsThisMonth;

  /// No description provided for @watchStatsAllTime.
  ///
  /// In ar, this message translates to:
  /// **'كل الوقت'**
  String get watchStatsAllTime;

  /// No description provided for @watchStatsWatchTime.
  ///
  /// In ar, this message translates to:
  /// **'وقت المشاهدة'**
  String get watchStatsWatchTime;

  /// No description provided for @watchStatsEpisodesWatched.
  ///
  /// In ar, this message translates to:
  /// **'الحلقات المشاهدة'**
  String get watchStatsEpisodesWatched;

  /// No description provided for @watchStatsCompleted.
  ///
  /// In ar, this message translates to:
  /// **'الأعمال المكتملة'**
  String get watchStatsCompleted;

  /// No description provided for @watchStatsInProgress.
  ///
  /// In ar, this message translates to:
  /// **'الأعمال الجارية'**
  String get watchStatsInProgress;

  /// No description provided for @watchStatsLongestStreak.
  ///
  /// In ar, this message translates to:
  /// **'أطول سلسلة: {days} يوم'**
  String watchStatsLongestStreak(Object days);

  /// No description provided for @watchStatsEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد مشاهدات في هذه الفترة'**
  String get watchStatsEmpty;

  /// No description provided for @watchStatsAveragePerDay.
  ///
  /// In ar, this message translates to:
  /// **'متوسط يومي'**
  String get watchStatsAveragePerDay;

  /// No description provided for @watchStatsMostWatchedTime.
  ///
  /// In ar, this message translates to:
  /// **'أكثر وقت تشاهد فيه'**
  String get watchStatsMostWatchedTime;

  /// No description provided for @watchStatsMostActiveDay.
  ///
  /// In ar, this message translates to:
  /// **'أكثر يوم نشاطاً'**
  String get watchStatsMostActiveDay;

  /// No description provided for @watchStatsMorning.
  ///
  /// In ar, this message translates to:
  /// **'صباحاً (5–12)'**
  String get watchStatsMorning;

  /// No description provided for @watchStatsAfternoon.
  ///
  /// In ar, this message translates to:
  /// **'ظهراً (12–17)'**
  String get watchStatsAfternoon;

  /// No description provided for @watchStatsEvening.
  ///
  /// In ar, this message translates to:
  /// **'مساءً (17–21)'**
  String get watchStatsEvening;

  /// No description provided for @watchStatsNight.
  ///
  /// In ar, this message translates to:
  /// **'ليلاً (21–5)'**
  String get watchStatsNight;

  /// No description provided for @watchStatsOther.
  ///
  /// In ar, this message translates to:
  /// **'أخرى'**
  String get watchStatsOther;

  /// No description provided for @watchStatsTopGenre.
  ///
  /// In ar, this message translates to:
  /// **'النوع المفضل'**
  String get watchStatsTopGenre;

  /// No description provided for @watchStatsMostWatched.
  ///
  /// In ar, this message translates to:
  /// **'الأكثر مشاهدة'**
  String get watchStatsMostWatched;

  /// No description provided for @emailVerificationTitle.
  ///
  /// In ar, this message translates to:
  /// **'تحقق من بريدك'**
  String get emailVerificationTitle;

  /// No description provided for @emailVerificationBody.
  ///
  /// In ar, this message translates to:
  /// **'أرسلنا رابطاً إلى {email}. افتحه للتحقق من حسابك، ثم عد إلى هنا.'**
  String emailVerificationBody(String email);

  /// No description provided for @emailVerificationSent.
  ///
  /// In ar, this message translates to:
  /// **'أُرسل بريد التحقق'**
  String get emailVerificationSent;

  /// No description provided for @emailVerificationResend.
  ///
  /// In ar, this message translates to:
  /// **'إعادة إرسال بريد التحقق'**
  String get emailVerificationResend;

  /// No description provided for @reportProblemTitle.
  ///
  /// In ar, this message translates to:
  /// **'الإبلاغ عن مشكلة'**
  String get reportProblemTitle;

  /// No description provided for @reportProblemHint.
  ///
  /// In ar, this message translates to:
  /// **'صف ما حدث…'**
  String get reportProblemHint;

  /// No description provided for @reportProblemSubmit.
  ///
  /// In ar, this message translates to:
  /// **'إرسال'**
  String get reportProblemSubmit;

  /// No description provided for @reportProblemAction.
  ///
  /// In ar, this message translates to:
  /// **'الإبلاغ عن مشكلة'**
  String get reportProblemAction;

  /// No description provided for @reportProblemSuccess.
  ///
  /// In ar, this message translates to:
  /// **'شكراً، وصلنا بلاغك'**
  String get reportProblemSuccess;

  /// No description provided for @reportProblemLimitReached.
  ///
  /// In ar, this message translates to:
  /// **'وصلت للحد اليومي للبلاغات'**
  String get reportProblemLimitReached;

  /// No description provided for @reportProblemSignInRequired.
  ///
  /// In ar, this message translates to:
  /// **'سجّل الدخول للإبلاغ'**
  String get reportProblemSignInRequired;

  /// No description provided for @usernameTooShort.
  ///
  /// In ar, this message translates to:
  /// **'قصير (3 أحرف على الأقل)'**
  String get usernameTooShort;

  /// No description provided for @usernameTooLong.
  ///
  /// In ar, this message translates to:
  /// **'طويل (20 حرفًا كحد أقصى)'**
  String get usernameTooLong;

  /// No description provided for @usernameMustStartWithLetter.
  ///
  /// In ar, this message translates to:
  /// **'يجب أن يبدأ بحرف'**
  String get usernameMustStartWithLetter;

  /// No description provided for @usernameInvalidChars.
  ///
  /// In ar, this message translates to:
  /// **'أحرف غير مسموح بها'**
  String get usernameInvalidChars;

  /// No description provided for @usernameReserved.
  ///
  /// In ar, this message translates to:
  /// **'اسم محجوز'**
  String get usernameReserved;

  /// No description provided for @usernameRepeatedSeparators.
  ///
  /// In ar, this message translates to:
  /// **'لا تكرر النقطة أو الشرطة السفلية'**
  String get usernameRepeatedSeparators;

  /// No description provided for @usernameTrailingSeparator.
  ///
  /// In ar, this message translates to:
  /// **'لا ينتهي بنقطة أو شرطة سفلية'**
  String get usernameTrailingSeparator;

  /// No description provided for @usernameBlocked.
  ///
  /// In ar, this message translates to:
  /// **'هذا الاسم غير مناسب'**
  String get usernameBlocked;

  /// No description provided for @usernameCheckFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر التحقق'**
  String get usernameCheckFailed;

  /// No description provided for @authDisplayNameTooShort.
  ///
  /// In ar, this message translates to:
  /// **'الاسم قصير (حرفان على الأقل)'**
  String get authDisplayNameTooShort;

  /// No description provided for @authDisplayNameTooLong.
  ///
  /// In ar, this message translates to:
  /// **'الاسم طويل (30 حرفاً كحد أقصى)'**
  String get authDisplayNameTooLong;

  /// No description provided for @authErrorGoogleSignIn.
  ///
  /// In ar, this message translates to:
  /// **'تعذر تسجيل الدخول بجوجل. حاول مجددًا.'**
  String get authErrorGoogleSignIn;

  /// No description provided for @authErrorGoogleConfig.
  ///
  /// In ar, this message translates to:
  /// **'إعداد تسجيل الدخول بجوجل غير صحيح في هذا الإصدار. تأكد من تحديث التطبيق من المصدر الرسمي.'**
  String get authErrorGoogleConfig;

  /// No description provided for @authErrorGoogleNetwork.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر الوصول إلى جوجل. تحقق من اتصالك ثم حاول مجددًا.'**
  String get authErrorGoogleNetwork;

  /// No description provided for @authErrorGoogleToken.
  ///
  /// In ar, this message translates to:
  /// **'لم يصدر جوجل بيانات الدخول. حدّث خدمات جوجل بلاي ثم حاول مجددًا.'**
  String get authErrorGoogleToken;

  /// No description provided for @authErrorUsernameCooldown.
  ///
  /// In ar, this message translates to:
  /// **'يمكنك تغيير اسم المستخدم بدءًا من {date}.'**
  String authErrorUsernameCooldown(String date);

  /// No description provided for @authErrorAgeRestricted.
  ///
  /// In ar, this message translates to:
  /// **'يجب أن يكون عمرك ١٣ سنة على الأقل.'**
  String get authErrorAgeRestricted;

  /// No description provided for @authErrorDifferentCredential.
  ///
  /// In ar, this message translates to:
  /// **'هذا البريد مسجّل بطريقة دخول أخرى. سجّل بكلمة المرور ثم اربط جوجل.'**
  String get authErrorDifferentCredential;

  /// No description provided for @authErrorEmailNotVerified.
  ///
  /// In ar, this message translates to:
  /// **'تحقّق من بريدك الإلكتروني أولاً.'**
  String get authErrorEmailNotVerified;

  /// No description provided for @authErrorPlayServices.
  ///
  /// In ar, this message translates to:
  /// **'خدمات جوجل بلاي غير متوفرة أو تحتاج تحديثًا.'**
  String get authErrorPlayServices;

  /// No description provided for @authErrorTooManyRequests.
  ///
  /// In ar, this message translates to:
  /// **'محاولات كثيرة. انتظر قليلاً ثم حاول مجددًا.'**
  String get authErrorTooManyRequests;

  /// No description provided for @authErrorOperationNotAllowed.
  ///
  /// In ar, this message translates to:
  /// **'هذه الطريقة غير مفعّلة حاليًا.'**
  String get authErrorOperationNotAllowed;

  /// No description provided for @authErrorUserDisabled.
  ///
  /// In ar, this message translates to:
  /// **'تم إيقاف هذا الحساب. تواصل مع الدعم.'**
  String get authErrorUserDisabled;

  /// No description provided for @authErrorRequiresRecentLogin.
  ///
  /// In ar, this message translates to:
  /// **'سجّل الدخول مرة أخرى لإتمام هذه الخطوة.'**
  String get authErrorRequiresRecentLogin;

  /// No description provided for @authOfflineNotice.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد اتصال بالإنترنت. تحقق من اتصالك للمتابعة.'**
  String get authOfflineNotice;

  /// No description provided for @authSessionEnded.
  ///
  /// In ar, this message translates to:
  /// **'انتهت جلستك. سجّل الدخول مرة أخرى.'**
  String get authSessionEnded;

  /// No description provided for @authNext.
  ///
  /// In ar, this message translates to:
  /// **'التالي'**
  String get authNext;

  /// No description provided for @photoLabel.
  ///
  /// In ar, this message translates to:
  /// **'الصورة'**
  String get photoLabel;

  /// No description provided for @photoChooseOptional.
  ///
  /// In ar, this message translates to:
  /// **'اختيار صورة (اختياري)'**
  String get photoChooseOptional;

  /// No description provided for @skipAction.
  ///
  /// In ar, this message translates to:
  /// **'تخطّي'**
  String get skipAction;

  /// No description provided for @birthDateChoose.
  ///
  /// In ar, this message translates to:
  /// **'اختيار تاريخ الميلاد'**
  String get birthDateChoose;

  /// No description provided for @labelCountry.
  ///
  /// In ar, this message translates to:
  /// **'الدولة'**
  String get labelCountry;

  /// No description provided for @cropImageTitle.
  ///
  /// In ar, this message translates to:
  /// **'قص الصورة'**
  String get cropImageTitle;

  /// No description provided for @photoTooLarge.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر ضغط الصورة'**
  String get photoTooLarge;

  /// No description provided for @registerDiscardTitle.
  ///
  /// In ar, this message translates to:
  /// **'إنهاء التسجيل؟'**
  String get registerDiscardTitle;

  /// No description provided for @registerDiscardBody.
  ///
  /// In ar, this message translates to:
  /// **'ستفقد ما أدخلته هنا. يمكنك المتابعة لاحقاً بتسجيل الدخول بالبريد نفسه.'**
  String get registerDiscardBody;

  /// No description provided for @discardAction.
  ///
  /// In ar, this message translates to:
  /// **'إنهاء'**
  String get discardAction;

  /// No description provided for @emailChangeTitle.
  ///
  /// In ar, this message translates to:
  /// **'تغيير البريد الإلكتروني'**
  String get emailChangeTitle;

  /// No description provided for @emailVerificationNewEmail.
  ///
  /// In ar, this message translates to:
  /// **'البريد الجديد'**
  String get emailVerificationNewEmail;

  /// No description provided for @emailVerificationOpenMail.
  ///
  /// In ar, this message translates to:
  /// **'فتح البريد'**
  String get emailVerificationOpenMail;

  /// No description provided for @emailVerificationResendIn.
  ///
  /// In ar, this message translates to:
  /// **'إعادة الإرسال خلال {seconds} ثانية'**
  String emailVerificationResendIn(int seconds);

  /// No description provided for @emailVerificationChangeEmail.
  ///
  /// In ar, this message translates to:
  /// **'تغيير البريد'**
  String get emailVerificationChangeEmail;

  /// No description provided for @emailVerificationChangeSent.
  ///
  /// In ar, this message translates to:
  /// **'أُرسل رابط التحقق إلى البريد الجديد'**
  String get emailVerificationChangeSent;

  /// No description provided for @emailVerificationCheckNow.
  ///
  /// In ar, this message translates to:
  /// **'تحققت الآن'**
  String get emailVerificationCheckNow;

  /// No description provided for @emailVerificationWaiting.
  ///
  /// In ar, this message translates to:
  /// **'بانتظار تأكيد التحقق…'**
  String get emailVerificationWaiting;

  /// No description provided for @emailVerificationDone.
  ///
  /// In ar, this message translates to:
  /// **'تم التحقق من بريدك'**
  String get emailVerificationDone;

  /// No description provided for @emailVerificationPending.
  ///
  /// In ar, this message translates to:
  /// **'لم يتم التحقق بعد — افتح الرابط في رسالة البريد'**
  String get emailVerificationPending;

  /// No description provided for @emailVerificationOffline.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر الاتصال — تحقق من الشبكة وأعد المحاولة'**
  String get emailVerificationOffline;

  /// No description provided for @emailVerificationRetryIn.
  ///
  /// In ar, this message translates to:
  /// **'إعادة المحاولة خلال {seconds}'**
  String emailVerificationRetryIn(int seconds);

  /// No description provided for @sendAction.
  ///
  /// In ar, this message translates to:
  /// **'إرسال'**
  String get sendAction;

  /// No description provided for @syncStatusSynced.
  ///
  /// In ar, this message translates to:
  /// **'تمت المزامنة'**
  String get syncStatusSynced;

  /// No description provided for @syncStatusSyncing.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ المزامنة…'**
  String get syncStatusSyncing;

  /// No description provided for @syncStatusOffline.
  ///
  /// In ar, this message translates to:
  /// **'غير متصل'**
  String get syncStatusOffline;

  /// No description provided for @syncStatusOff.
  ///
  /// In ar, this message translates to:
  /// **'المزامنة موقوفة'**
  String get syncStatusOff;

  /// No description provided for @linkEmailBody.
  ///
  /// In ar, this message translates to:
  /// **'أضف كلمة مرور لهذا البريد حتى تعمل أيضاً بتسجيل الدخول بالبريد.'**
  String get linkEmailBody;

  /// No description provided for @emailChangeBody.
  ///
  /// In ar, this message translates to:
  /// **'سنرسل رابط تحقق إلى البريد الجديد. يبقى بريدك الحالي فعّالاً حتى تتحقق منه.'**
  String get emailChangeBody;

  /// No description provided for @deleteAccountProgressing.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ حذف الحساب…'**
  String get deleteAccountProgressing;

  /// No description provided for @authLinkGoogleTitle.
  ///
  /// In ar, this message translates to:
  /// **'ربط جوجل بالحساب'**
  String get authLinkGoogleTitle;

  /// No description provided for @authLinkGoogleBody.
  ///
  /// In ar, this message translates to:
  /// **'هذا البريد مسجّل بكلمة مرور. أدخل كلمة المرور لربط جوجل.'**
  String authLinkGoogleBody(String email);

  /// No description provided for @editDisplayNameTitle.
  ///
  /// In ar, this message translates to:
  /// **'تعديل الاسم الظاهر'**
  String get editDisplayNameTitle;

  /// No description provided for @editUsernameTitle.
  ///
  /// In ar, this message translates to:
  /// **'تعديل اسم المستخدم'**
  String get editUsernameTitle;

  /// No description provided for @displayNameUpdated.
  ///
  /// In ar, this message translates to:
  /// **'تم تحديث الاسم الظاهر'**
  String get displayNameUpdated;

  /// No description provided for @usernameUpdated.
  ///
  /// In ar, this message translates to:
  /// **'تم تحديث اسم المستخدم'**
  String get usernameUpdated;

  /// No description provided for @okAction.
  ///
  /// In ar, this message translates to:
  /// **'حسناً'**
  String get okAction;

  /// No description provided for @countdownDays.
  ///
  /// In ar, this message translates to:
  /// **'يوم'**
  String get countdownDays;

  /// No description provided for @countdownHours.
  ///
  /// In ar, this message translates to:
  /// **'ساعة'**
  String get countdownHours;

  /// No description provided for @countdownMinutes.
  ///
  /// In ar, this message translates to:
  /// **'دقيقة'**
  String get countdownMinutes;

  /// No description provided for @countdownSeconds.
  ///
  /// In ar, this message translates to:
  /// **'ثانية'**
  String get countdownSeconds;

  /// No description provided for @nextChangeDate.
  ///
  /// In ar, this message translates to:
  /// **'يمكنك التغيير في {date}'**
  String nextChangeDate(String date);

  /// No description provided for @authErrorDisplayNameCooldown.
  ///
  /// In ar, this message translates to:
  /// **'يمكنك تغيير الاسم الظاهر بدءًا من {date}.'**
  String authErrorDisplayNameCooldown(String date);

  /// No description provided for @syncStatusIdle.
  ///
  /// In ar, this message translates to:
  /// **'بانتظار المزامنة'**
  String get syncStatusIdle;

  /// No description provided for @syncStatusError.
  ///
  /// In ar, this message translates to:
  /// **'تعذّرت المزامنة'**
  String get syncStatusError;

  /// No description provided for @syncStatusThrottled.
  ///
  /// In ar, this message translates to:
  /// **'مزامنة مخففة'**
  String get syncStatusThrottled;

  /// No description provided for @syncDiagnosticsTitle.
  ///
  /// In ar, this message translates to:
  /// **'تقرير المزامنة'**
  String get syncDiagnosticsTitle;

  /// No description provided for @syncDiagnosticsSummary.
  ///
  /// In ar, this message translates to:
  /// **'الملخص'**
  String get syncDiagnosticsSummary;

  /// No description provided for @syncDiagnosticsDay.
  ///
  /// In ar, this message translates to:
  /// **'اليوم'**
  String get syncDiagnosticsDay;

  /// No description provided for @syncDiagnosticsState.
  ///
  /// In ar, this message translates to:
  /// **'الحالة'**
  String get syncDiagnosticsState;

  /// No description provided for @syncDiagnosticsReads.
  ///
  /// In ar, this message translates to:
  /// **'قراءات اليوم'**
  String get syncDiagnosticsReads;

  /// No description provided for @syncDiagnosticsWrites.
  ///
  /// In ar, this message translates to:
  /// **'كتابات اليوم'**
  String get syncDiagnosticsWrites;

  /// No description provided for @syncDiagnosticsCollections.
  ///
  /// In ar, this message translates to:
  /// **'المجموعات (منذ البدء / اليوم)'**
  String get syncDiagnosticsCollections;

  /// No description provided for @syncDiagnosticsCursors.
  ///
  /// In ar, this message translates to:
  /// **'المؤشرات'**
  String get syncDiagnosticsCursors;

  /// No description provided for @syncDiagnosticsOutbox.
  ///
  /// In ar, this message translates to:
  /// **'حجم قائمة الانتظار'**
  String get syncDiagnosticsOutbox;

  /// No description provided for @syncDiagnosticsListeners.
  ///
  /// In ar, this message translates to:
  /// **'المستمعون المتصلون'**
  String get syncDiagnosticsListeners;

  /// No description provided for @syncDiagnosticsLastFullRead.
  ///
  /// In ar, this message translates to:
  /// **'آخر قراءة كاملة'**
  String get syncDiagnosticsLastFullRead;

  /// No description provided for @syncDiagnosticsSafetyValve.
  ///
  /// In ar, this message translates to:
  /// **'مرات تفعيل صمام الأمان'**
  String get syncDiagnosticsSafetyValve;

  /// No description provided for @syncDiagnosticsNone.
  ///
  /// In ar, this message translates to:
  /// **'لا شيء'**
  String get syncDiagnosticsNone;

  /// No description provided for @syncModeTitle.
  ///
  /// In ar, this message translates to:
  /// **'وضع المزامنة'**
  String get syncModeTitle;

  /// No description provided for @syncModeSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'اختر كيف تُزامن بيانات هذا الجهاز مع حسابك'**
  String get syncModeSubtitle;

  /// No description provided for @syncModeOff.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف المزامنة'**
  String get syncModeOff;

  /// No description provided for @syncModeOffHint.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف الرفع والتنزيل والمستمعات مع بقاء بياناتك المحلية كما هي'**
  String get syncModeOffHint;

  /// No description provided for @syncModeInstant.
  ///
  /// In ar, this message translates to:
  /// **'فورية (الافتراضي)'**
  String get syncModeInstant;

  /// No description provided for @syncModeInstantHint.
  ///
  /// In ar, this message translates to:
  /// **'تغييراتك تصل فوراً وتصل تغييرات الأجهزة الأخرى مباشرة'**
  String get syncModeInstantHint;

  /// No description provided for @syncModeHourly.
  ///
  /// In ar, this message translates to:
  /// **'كل ساعة'**
  String get syncModeHourly;

  /// No description provided for @syncModeSixHours.
  ///
  /// In ar, this message translates to:
  /// **'كل ٦ ساعات'**
  String get syncModeSixHours;

  /// No description provided for @syncModeDaily.
  ///
  /// In ar, this message translates to:
  /// **'كل يوم'**
  String get syncModeDaily;

  /// No description provided for @syncModeChanged.
  ///
  /// In ar, this message translates to:
  /// **'تم تغيير وضع المزامنة'**
  String get syncModeChanged;

  /// No description provided for @syncLastTimeTitle.
  ///
  /// In ar, this message translates to:
  /// **'آخر مزامنة ناجحة'**
  String get syncLastTimeTitle;

  /// No description provided for @syncNever.
  ///
  /// In ar, this message translates to:
  /// **'لم تتم بعد'**
  String get syncNever;

  /// No description provided for @syncPendingTitle.
  ///
  /// In ar, this message translates to:
  /// **'تغييرات معلّقة'**
  String get syncPendingTitle;

  /// No description provided for @syncPendingCount.
  ///
  /// In ar, this message translates to:
  /// **'{count}'**
  String syncPendingCount(int count);

  /// No description provided for @syncNowAction.
  ///
  /// In ar, this message translates to:
  /// **'مزامنة الآن'**
  String get syncNowAction;

  /// No description provided for @syncNowSuccess.
  ///
  /// In ar, this message translates to:
  /// **'تمت المزامنة'**
  String get syncNowSuccess;

  /// No description provided for @syncNowFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّرت المزامنة'**
  String get syncNowFailed;

  /// No description provided for @syncModeScheduledHint.
  ///
  /// In ar, this message translates to:
  /// **'التغييرات تُحفظ محلياً وتُرفع وتُنزّل في الوقت المحدد'**
  String get syncModeScheduledHint;

  /// No description provided for @authErrorPermissionDenied.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ البيانات بسبب صلاحيات الحساب. حدّث التطبيق أو تحقق من إعدادات Firestore.'**
  String get authErrorPermissionDenied;

  /// No description provided for @authErrorWrongPassword.
  ///
  /// In ar, this message translates to:
  /// **'كلمة المرور غير صحيحة. تحقق منها وحاول مجددًا.'**
  String get authErrorWrongPassword;

  /// No description provided for @authErrorExpiredLink.
  ///
  /// In ar, this message translates to:
  /// **'انتهت صلاحية الرابط أو تم استخدامه. اطلب رابطًا جديدًا.'**
  String get authErrorExpiredLink;

  /// No description provided for @completionContinue.
  ///
  /// In ar, this message translates to:
  /// **'متابعة'**
  String get completionContinue;

  /// No description provided for @completionFinish.
  ///
  /// In ar, this message translates to:
  /// **'إنهاء'**
  String get completionFinish;

  /// No description provided for @completionUsernameTitle.
  ///
  /// In ar, this message translates to:
  /// **'اختر اسم المستخدم'**
  String get completionUsernameTitle;

  /// No description provided for @completionDisplayTitle.
  ///
  /// In ar, this message translates to:
  /// **'الاسم الظاهر'**
  String get completionDisplayTitle;

  /// No description provided for @completionBirthTitle.
  ///
  /// In ar, this message translates to:
  /// **'تاريخ الميلاد'**
  String get completionBirthTitle;

  /// No description provided for @completionCountryTitle.
  ///
  /// In ar, this message translates to:
  /// **'الدولة'**
  String get completionCountryTitle;

  /// No description provided for @completionPhotoChange.
  ///
  /// In ar, this message translates to:
  /// **'تغيير الصورة'**
  String get completionPhotoChange;

  /// No description provided for @completionPhotoRemove.
  ///
  /// In ar, this message translates to:
  /// **'إزالة الصورة'**
  String get completionPhotoRemove;

  /// No description provided for @completionSignOutConfirmTitle.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الخروج؟'**
  String get completionSignOutConfirmTitle;

  /// No description provided for @completionSignOutConfirmBody.
  ///
  /// In ar, this message translates to:
  /// **'إذا خرجت الآن سيبقى حسابك ناقصًا، وسنطلب منك إكمال الملف عند الدخول مرة أخرى.'**
  String get completionSignOutConfirmBody;

  /// No description provided for @unlinkAction.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء الربط'**
  String get unlinkAction;

  /// No description provided for @unlinkProviderTitle.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء ربط {provider}؟'**
  String unlinkProviderTitle(String provider);

  /// No description provided for @unlinkProviderBody.
  ///
  /// In ar, this message translates to:
  /// **'لن تتمكن بعد الآن من استخدام {provider} للدخول إلى هذا الحساب.'**
  String unlinkProviderBody(String provider);

  /// No description provided for @providerUnlinked.
  ///
  /// In ar, this message translates to:
  /// **'أُلغي ربط المزوّد'**
  String get providerUnlinked;

  /// No description provided for @backToTopTooltip.
  ///
  /// In ar, this message translates to:
  /// **'العودة إلى الأعلى'**
  String get backToTopTooltip;

  /// No description provided for @settingsGroupWatch.
  ///
  /// In ar, this message translates to:
  /// **'المشاهدة'**
  String get settingsGroupWatch;

  /// No description provided for @settingsGroupApp.
  ///
  /// In ar, this message translates to:
  /// **'التطبيق'**
  String get settingsGroupApp;

  /// No description provided for @settingsGroupOther.
  ///
  /// In ar, this message translates to:
  /// **'أخرى'**
  String get settingsGroupOther;

  /// No description provided for @settingsSectionPrivacy.
  ///
  /// In ar, this message translates to:
  /// **'الخصوصية والأمان'**
  String get settingsSectionPrivacy;

  /// No description provided for @settingsSectionHelp.
  ///
  /// In ar, this message translates to:
  /// **'المساعدة'**
  String get settingsSectionHelp;

  /// No description provided for @settingsHelpGuide.
  ///
  /// In ar, this message translates to:
  /// **'دليل الاستخدام'**
  String get settingsHelpGuide;

  /// No description provided for @settingsHelpFaq.
  ///
  /// In ar, this message translates to:
  /// **'الأسئلة الشائعة'**
  String get settingsHelpFaq;

  /// No description provided for @settingsHelpGuideHint.
  ///
  /// In ar, this message translates to:
  /// **'كيف تشاهد وتنزّل وتحفظ أعمالك'**
  String get settingsHelpGuideHint;

  /// No description provided for @settingsReset.
  ///
  /// In ar, this message translates to:
  /// **'إعادة ضبط الإعدادات'**
  String get settingsReset;

  /// No description provided for @settingsResetTitle.
  ///
  /// In ar, this message translates to:
  /// **'إعادة ضبط الإعدادات؟'**
  String get settingsResetTitle;

  /// No description provided for @settingsResetBody.
  ///
  /// In ar, this message translates to:
  /// **'ستعود خيارات المظهر واللغة والمشغّل والتنزيل والإشعارات إلى الافتراضي. تبقى مكتبتك وتنزيلاتك وحسابك كما هي.'**
  String get settingsResetBody;

  /// No description provided for @settingsResetDone.
  ///
  /// In ar, this message translates to:
  /// **'أُعيد ضبط الإعدادات'**
  String get settingsResetDone;

  /// No description provided for @helpContactTitle.
  ///
  /// In ar, this message translates to:
  /// **'تواصل معنا'**
  String get helpContactTitle;

  /// No description provided for @helpContactBody.
  ///
  /// In ar, this message translates to:
  /// **'لم تجد إجابة؟ راسلنا على {email}.'**
  String helpContactBody(Object email);

  /// No description provided for @offlineStrip.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد اتصال بالإنترنت — نعرض المحتوى المحفوظ.'**
  String get offlineStrip;

  /// No description provided for @newBadge.
  ///
  /// In ar, this message translates to:
  /// **'جديد'**
  String get newBadge;

  /// No description provided for @playerLoading.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ تحضير الحلقة…'**
  String get playerLoading;

  /// No description provided for @playbackErrorOffline.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد اتصال بالإنترنت'**
  String get playbackErrorOffline;

  /// No description provided for @playbackErrorNoLinks.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد روابط متاحة لهذه الحلقة'**
  String get playbackErrorNoLinks;

  /// No description provided for @playbackErrorGeo.
  ///
  /// In ar, this message translates to:
  /// **'هذه الحلقة غير متاحة في منطقتك'**
  String get playbackErrorGeo;

  /// No description provided for @playbackErrorExpired.
  ///
  /// In ar, this message translates to:
  /// **'انتهت صلاحية الرابط، حاول مجددًا'**
  String get playbackErrorExpired;

  /// No description provided for @playbackErrorDecode.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر فك ترميز الفيديو'**
  String get playbackErrorDecode;

  /// No description provided for @playbackErrorServer.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر الاتصال بالسيرفر'**
  String get playbackErrorServer;

  /// No description provided for @moreTooltip.
  ///
  /// In ar, this message translates to:
  /// **'المزيد'**
  String get moreTooltip;

  /// No description provided for @episodesTooltip.
  ///
  /// In ar, this message translates to:
  /// **'الحلقات'**
  String get episodesTooltip;

  /// No description provided for @rotationLockOn.
  ///
  /// In ar, this message translates to:
  /// **'قفل التدوير مفعّل'**
  String get rotationLockOn;

  /// No description provided for @rotationLockOff.
  ///
  /// In ar, this message translates to:
  /// **'قفل التدوير متوقف'**
  String get rotationLockOff;

  /// No description provided for @screenshotTooltip.
  ///
  /// In ar, this message translates to:
  /// **'لقطة شاشة'**
  String get screenshotTooltip;

  /// No description provided for @screenshotSaved.
  ///
  /// In ar, this message translates to:
  /// **'حُفظت الصورة'**
  String get screenshotSaved;

  /// No description provided for @screenshotFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر حفظ اللقطة'**
  String get screenshotFailed;

  /// No description provided for @settingsSectionServer.
  ///
  /// In ar, this message translates to:
  /// **'السيرفر'**
  String get settingsSectionServer;

  /// No description provided for @settingsSectionAudio.
  ///
  /// In ar, this message translates to:
  /// **'الصوت'**
  String get settingsSectionAudio;

  /// No description provided for @settingsSectionPicture.
  ///
  /// In ar, this message translates to:
  /// **'الصورة'**
  String get settingsSectionPicture;

  /// No description provided for @settingsSectionOptions.
  ///
  /// In ar, this message translates to:
  /// **'خيارات'**
  String get settingsSectionOptions;

  /// No description provided for @autoQualitySmart.
  ///
  /// In ar, this message translates to:
  /// **'جودة تلقائية ذكية'**
  String get autoQualitySmart;

  /// No description provided for @fallbackQuality.
  ///
  /// In ar, this message translates to:
  /// **'الجودة الاحتياطية'**
  String get fallbackQuality;

  /// No description provided for @audioTracks.
  ///
  /// In ar, this message translates to:
  /// **'المسارات الصوتية'**
  String get audioTracks;

  /// No description provided for @audioTrackDefault.
  ///
  /// In ar, this message translates to:
  /// **'المسار الافتراضي'**
  String get audioTrackDefault;

  /// No description provided for @loudnessNormalize.
  ///
  /// In ar, this message translates to:
  /// **'تطبيع الصوت'**
  String get loudnessNormalize;

  /// No description provided for @dialogueBoost.
  ///
  /// In ar, this message translates to:
  /// **'تقوية الحوار'**
  String get dialogueBoost;

  /// No description provided for @aspectFit.
  ///
  /// In ar, this message translates to:
  /// **'ملاءمة'**
  String get aspectFit;

  /// No description provided for @aspect169.
  ///
  /// In ar, this message translates to:
  /// **'16:9'**
  String get aspect169;

  /// No description provided for @aspect43.
  ///
  /// In ar, this message translates to:
  /// **'4:3'**
  String get aspect43;

  /// No description provided for @nightFilter.
  ///
  /// In ar, this message translates to:
  /// **'الفلتر الدافئ'**
  String get nightFilter;

  /// No description provided for @skipOutro.
  ///
  /// In ar, this message translates to:
  /// **'تخطّي النهاية'**
  String get skipOutro;

  /// No description provided for @lastEpisode.
  ///
  /// In ar, this message translates to:
  /// **'الحلقة الأخيرة'**
  String get lastEpisode;

  /// No description provided for @nextCardStartsIn.
  ///
  /// In ar, this message translates to:
  /// **'بعد {seconds} ث'**
  String nextCardStartsIn(int seconds);

  /// No description provided for @episodesPanelTitle.
  ///
  /// In ar, this message translates to:
  /// **'الحلقات'**
  String get episodesPanelTitle;

  /// No description provided for @jumpToEpisodeHint.
  ///
  /// In ar, this message translates to:
  /// **'رقم الحلقة'**
  String get jumpToEpisodeHint;

  /// No description provided for @seasonLabel.
  ///
  /// In ar, this message translates to:
  /// **'الموسم {number}'**
  String seasonLabel(int number);

  /// No description provided for @allSeasons.
  ///
  /// In ar, this message translates to:
  /// **'كل المواسم'**
  String get allSeasons;

  /// No description provided for @watchedStatus.
  ///
  /// In ar, this message translates to:
  /// **'تمت المشاهدة'**
  String get watchedStatus;

  /// No description provided for @watchingStatus.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ المشاهدة'**
  String get watchingStatus;

  /// No description provided for @downloadedStatus.
  ///
  /// In ar, this message translates to:
  /// **'مُحمّلة'**
  String get downloadedStatus;

  /// No description provided for @currentStatus.
  ///
  /// In ar, this message translates to:
  /// **'الحالية'**
  String get currentStatus;

  /// No description provided for @playerNoSubtitles.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد ترجمات متاحة'**
  String get playerNoSubtitles;

  /// No description provided for @gestureDoubleTap.
  ///
  /// In ar, this message translates to:
  /// **'الضغط المزدوج للتقديم'**
  String get gestureDoubleTap;

  /// No description provided for @gestureVertical.
  ///
  /// In ar, this message translates to:
  /// **'سحب الصوت والسطوع'**
  String get gestureVertical;

  /// No description provided for @gestureBoost.
  ///
  /// In ar, this message translates to:
  /// **'الضغط المطوّل للسرعة'**
  String get gestureBoost;

  /// No description provided for @gesturePinch.
  ///
  /// In ar, this message translates to:
  /// **'القرص للتكبير'**
  String get gesturePinch;

  /// No description provided for @backgroundAudio.
  ///
  /// In ar, this message translates to:
  /// **'متابعة الصوت في الخلفية'**
  String get backgroundAudio;

  /// No description provided for @playerEndsAt.
  ///
  /// In ar, this message translates to:
  /// **'ينتهي {time}'**
  String playerEndsAt(String time);

  /// No description provided for @pause.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف مؤقت'**
  String get pause;

  /// No description provided for @voiceSearch.
  ///
  /// In ar, this message translates to:
  /// **'بحث صوتي'**
  String get voiceSearch;

  /// No description provided for @voicePermissionDenied.
  ///
  /// In ar, this message translates to:
  /// **'لم يتم منح إذن الميكروفون. افتح الإعدادات لتمكينه.'**
  String get voicePermissionDenied;

  /// No description provided for @voiceOpenSettings.
  ///
  /// In ar, this message translates to:
  /// **'فتح الإعدادات'**
  String get voiceOpenSettings;

  /// No description provided for @voiceNoSpeechService.
  ///
  /// In ar, this message translates to:
  /// **'التعرّف على الصوت غير متاح على هذا الجهاز.'**
  String get voiceNoSpeechService;

  /// No description provided for @voiceNoInternet.
  ///
  /// In ar, this message translates to:
  /// **'يلزم اتصال بالإنترنت لخدمة التعرّف على الصوت.'**
  String get voiceNoInternet;

  /// No description provided for @voiceRecognitionError.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر التعرّف على الصوت. حاول مرة أخرى.'**
  String get voiceRecognitionError;

  /// No description provided for @voiceBusy.
  ///
  /// In ar, this message translates to:
  /// **'محرك التعرّف مشغول. حاول لاحقاً.'**
  String get voiceBusy;

  /// No description provided for @voiceNoSpeechDetected.
  ///
  /// In ar, this message translates to:
  /// **'لم أسمع شيئاً، حاول مرة أخرى.'**
  String get voiceNoSpeechDetected;

  /// No description provided for @voiceInitializing.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ التهيئة…'**
  String get voiceInitializing;

  /// No description provided for @voiceListeningNow.
  ///
  /// In ar, this message translates to:
  /// **'تحدّث الآن'**
  String get voiceListeningNow;

  /// No description provided for @voiceProcessing.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ المعالجة…'**
  String get voiceProcessing;

  /// No description provided for @voiceListeningIndicator.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ الاستماع…'**
  String get voiceListeningIndicator;

  /// No description provided for @voiceRetry.
  ///
  /// In ar, this message translates to:
  /// **'إعادة المحاولة'**
  String get voiceRetry;

  /// No description provided for @voiceContinue.
  ///
  /// In ar, this message translates to:
  /// **'متابعة'**
  String get voiceContinue;

  /// No description provided for @voiceClose.
  ///
  /// In ar, this message translates to:
  /// **'إغلاق'**
  String get voiceClose;

  /// No description provided for @voiceStop.
  ///
  /// In ar, this message translates to:
  /// **'إنهاء'**
  String get voiceStop;

  /// No description provided for @voiceCancel.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء البحث الصوتي'**
  String get voiceCancel;

  /// No description provided for @voicePermissionRationale.
  ///
  /// In ar, this message translates to:
  /// **'يحتاج البحث الصوتي إلى الميكروفون لتحويل كلامك إلى نص. لا يُسجَّل شيء بعد انتهاء البحث.'**
  String get voicePermissionRationale;

  /// No description provided for @voicePermanentlyDenied.
  ///
  /// In ar, this message translates to:
  /// **'إذن الميكروفون مرفوض. فعّله من إعدادات التطبيق ثم حاول مرة أخرى.'**
  String get voicePermanentlyDenied;

  /// No description provided for @voiceNoLocales.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد لغة تعرّف صوتي مثبتة على هذا الجهاز.'**
  String get voiceNoLocales;

  /// No description provided for @voiceLanguageTitle.
  ///
  /// In ar, this message translates to:
  /// **'لغة البحث الصوتي'**
  String get voiceLanguageTitle;

  /// No description provided for @voiceLanguageApp.
  ///
  /// In ar, this message translates to:
  /// **'لغة التطبيق'**
  String get voiceLanguageApp;

  /// No description provided for @voiceLanguageMore.
  ///
  /// In ar, this message translates to:
  /// **'المزيد من اللغات'**
  String get voiceLanguageMore;

  /// No description provided for @voiceLanguageSearch.
  ///
  /// In ar, this message translates to:
  /// **'ابحث عن لغة'**
  String get voiceLanguageSearch;

  /// No description provided for @voiceLanguageEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد لغة مطابقة.'**
  String get voiceLanguageEmpty;

  /// No description provided for @serverQualityGood.
  ///
  /// In ar, this message translates to:
  /// **'جيد'**
  String get serverQualityGood;

  /// No description provided for @serverQualityMedium.
  ///
  /// In ar, this message translates to:
  /// **'متوسط'**
  String get serverQualityMedium;

  /// No description provided for @serverQualityWeak.
  ///
  /// In ar, this message translates to:
  /// **'ضعيف'**
  String get serverQualityWeak;

  /// No description provided for @serverQualityUnavailable.
  ///
  /// In ar, this message translates to:
  /// **'غير متاح'**
  String get serverQualityUnavailable;

  /// No description provided for @serverQualityUnmeasured.
  ///
  /// In ar, this message translates to:
  /// **'غير مُقاس'**
  String get serverQualityUnmeasured;

  /// No description provided for @serverManualSelection.
  ///
  /// In ar, this message translates to:
  /// **'اختيار يدوي'**
  String get serverManualSelection;

  /// No description provided for @serversAutoSorted.
  ///
  /// In ar, this message translates to:
  /// **'مرتّب تلقائياً'**
  String get serversAutoSorted;

  /// No description provided for @reportProblemTypePlayback.
  ///
  /// In ar, this message translates to:
  /// **'الحلقة لا تعمل'**
  String get reportProblemTypePlayback;

  /// No description provided for @reportProblemTypeQuality.
  ///
  /// In ar, this message translates to:
  /// **'جودة سيئة'**
  String get reportProblemTypeQuality;

  /// No description provided for @reportProblemTypeSubtitles.
  ///
  /// In ar, this message translates to:
  /// **'ترجمة خاطئة'**
  String get reportProblemTypeSubtitles;

  /// No description provided for @reportProblemTypeAudioSync.
  ///
  /// In ar, this message translates to:
  /// **'الصوت غير متزامن'**
  String get reportProblemTypeAudioSync;

  /// No description provided for @reportProblemTypeWrongInfo.
  ///
  /// In ar, this message translates to:
  /// **'معلومات خاطئة'**
  String get reportProblemTypeWrongInfo;

  /// No description provided for @reportProblemTypeOther.
  ///
  /// In ar, this message translates to:
  /// **'أخرى'**
  String get reportProblemTypeOther;

  /// No description provided for @reportProblemFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر إرسال البلاغ'**
  String get reportProblemFailed;

  /// No description provided for @authErrorTransient.
  ///
  /// In ar, this message translates to:
  /// **'الخادم مشغول. حاول مجددًا.'**
  String get authErrorTransient;

  /// No description provided for @profileUnknownTitle.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ التحقق من حسابك…'**
  String get profileUnknownTitle;

  /// No description provided for @profileUnknownBody.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر قراءة ملفك الآن. سنعيد المحاولة تلقائيًا.'**
  String get profileUnknownBody;

  /// No description provided for @deletionResumeTitle.
  ///
  /// In ar, this message translates to:
  /// **'إكمال حذف الحساب'**
  String get deletionResumeTitle;

  /// No description provided for @deletionResumeBody.
  ///
  /// In ar, this message translates to:
  /// **'بدأ حذف حسابك ولم يكتمل. أعد تسجيل الدخول لإكماله.'**
  String get deletionResumeBody;

  /// No description provided for @toastOffline.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد اتصال'**
  String get toastOffline;

  /// No description provided for @toastTimeout.
  ///
  /// In ar, this message translates to:
  /// **'انتهت المهلة'**
  String get toastTimeout;

  /// No description provided for @toastSourceDown.
  ///
  /// In ar, this message translates to:
  /// **'المصدر غير متاح الآن'**
  String get toastSourceDown;

  /// No description provided for @toastPermission.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد إذن لهذا الإجراء'**
  String get toastPermission;

  /// No description provided for @toastQuota.
  ///
  /// In ar, this message translates to:
  /// **'تجاوزت الحد المسموح'**
  String get toastQuota;

  /// No description provided for @toastNotFound.
  ///
  /// In ar, this message translates to:
  /// **'العنصر غير موجود'**
  String get toastNotFound;

  /// No description provided for @toastUnknown.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر تنفيذ الإجراء'**
  String get toastUnknown;

  /// No description provided for @toastRetry.
  ///
  /// In ar, this message translates to:
  /// **'إعادة'**
  String get toastRetry;

  /// No description provided for @downloadNoLinks.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد روابط متاحة لهذه الحلقة'**
  String get downloadNoLinks;

  /// No description provided for @downloadOffline.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد اتصال بالإنترنت'**
  String get downloadOffline;

  /// No description provided for @downloadPermissionNeeded.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد إذن لحفظ الملفات'**
  String get downloadPermissionNeeded;

  /// No description provided for @downloadSourceUnavailable.
  ///
  /// In ar, this message translates to:
  /// **'المصدر غير متاح الآن'**
  String get downloadSourceUnavailable;

  /// No description provided for @downloadExists.
  ///
  /// In ar, this message translates to:
  /// **'هذه الحلقة قيد التنزيل بالفعل'**
  String get downloadExists;

  /// No description provided for @downloadOptionsFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر قراءة خيارات التنزيل'**
  String get downloadOptionsFailed;

  /// No description provided for @downloadRetryOptions.
  ///
  /// In ar, this message translates to:
  /// **'إعادة المحاولة'**
  String get downloadRetryOptions;

  /// No description provided for @downloadResolving.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ قراءة الجودات…'**
  String get downloadResolving;

  /// No description provided for @downloadFallbackCount.
  ///
  /// In ar, this message translates to:
  /// **'ستُستخدم الجودة البديلة لـ {count} حلقة'**
  String downloadFallbackCount(int count);

  /// No description provided for @downloadPartialAvailability.
  ///
  /// In ar, this message translates to:
  /// **'غير متاحة لبعض الحلقات'**
  String get downloadPartialAvailability;

  /// No description provided for @downloadUnknownPartNote.
  ///
  /// In ar, this message translates to:
  /// **'+ بعض الحلقات بلا تقدير'**
  String get downloadUnknownPartNote;

  /// No description provided for @downloadContinueMobile.
  ///
  /// In ar, this message translates to:
  /// **'المتابعة على بيانات الهاتف'**
  String get downloadContinueMobile;

  /// No description provided for @downloadStorageLocation.
  ///
  /// In ar, this message translates to:
  /// **'مكان التنزيل'**
  String get downloadStorageLocation;

  /// No description provided for @downloadStorageExternal.
  ///
  /// In ar, this message translates to:
  /// **'ذاكرة الجهاز'**
  String get downloadStorageExternal;

  /// No description provided for @downloadStorageApp.
  ///
  /// In ar, this message translates to:
  /// **'ذاكرة التطبيق'**
  String get downloadStorageApp;

  /// No description provided for @downloadResolvedLabel.
  ///
  /// In ar, this message translates to:
  /// **'الجودة المحمّلة: {quality}'**
  String downloadResolvedLabel(String quality);

  /// No description provided for @downloadApproxSize.
  ///
  /// In ar, this message translates to:
  /// **'≈ {size}'**
  String downloadApproxSize(String size);

  /// No description provided for @diagnosticsDownloads.
  ///
  /// In ar, this message translates to:
  /// **'التنزيل'**
  String get diagnosticsDownloads;

  /// No description provided for @diagnosticsDownloadsHint.
  ///
  /// In ar, this message translates to:
  /// **'قيم إعدادات التنزيل وآخر عشرة أخطاء بدء، بدون بيانات شخصية أو أسماء مصادر.'**
  String get diagnosticsDownloadsHint;

  /// No description provided for @diagnosticsTestOptions.
  ///
  /// In ar, this message translates to:
  /// **'اختبار الخيارات'**
  String get diagnosticsTestOptions;

  /// No description provided for @diagnosticsTestRunning.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ اختبار الخيارات…'**
  String get diagnosticsTestRunning;

  /// No description provided for @diagnosticsTestCopy.
  ///
  /// In ar, this message translates to:
  /// **'نسخ تقرير التنزيل'**
  String get diagnosticsTestCopy;

  /// No description provided for @diagnosticsTestEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد تقرير بعد'**
  String get diagnosticsTestEmpty;

  /// No description provided for @diagnosticsTestCopied.
  ///
  /// In ar, this message translates to:
  /// **'نُسخ التقرير'**
  String get diagnosticsTestCopied;

  /// No description provided for @diagnosticsTestNoEpisode.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد حلقة متاحة للاختبار'**
  String get diagnosticsTestNoEpisode;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
