import 'package:anilord/core/constants/app_links.dart';

/// One heading with its paragraphs.
class LegalSection {
  const LegalSection(this.title, this.body);

  final String title;
  final List<String> body;
}

/// The long-form legal copy. Documents are static read-only content, not UI
/// labels, so they live here rather than in the ARB files.
class LegalContent {
  const LegalContent._();

  static List<LegalSection> privacy(String languageCode) =>
      languageCode == 'en' ? _privacyEn : _privacyAr;

  static List<LegalSection> terms(String languageCode) =>
      languageCode == 'en' ? _termsEn : _termsAr;

  static final List<LegalSection> _privacyAr = <LegalSection>[
    const LegalSection('نظرة عامة', <String>[
      'يوضح هذا المستند ما يخزّنه Anilord على جهازك، وما لا يخزّنه، وكيف تتحكم فيه. لا نجمع بيانات شخصية على خوادمنا، فالتطبيق يعمل بلا حساب إلزامي.',
    ]),
    const LegalSection('البيانات المحفوظة على جهازك', <String>[
      'تحفظ قائمتك، تقدّم المشاهدة، التفضيلات، عمليات البحث الأخيرة، سجل التنزيلات وإعدادات الإشعارات محلياً فقط. لا تُرفع هذه البيانات إلى أي خدمة خارجية.',
      'يمكنك حذفها بالكامل في أي وقت من إعدادات النظام بمسح بيانات التطبيق.',
    ]),
    const LegalSection('بيانات الحساب', <String>[
      'الحساب اختياري. عند إنشاء حساب تُحفظ بيانات المصادقة لدى مزوّد المصادقة الذي نستخدمه، ولا نحتفظ بكلمة المرور على الجهاز.',
      'تستخدم بعض الميزات المستقبلية مزوّد مصادقة سحابي؛ وسيُحدَّث هذا المستند قبل تفعيلها.',
    ]),
    const LegalSection('الإشعارات', <String>[
      'تنبيهات الحلقات الجديدة تُنشأ على جهازك من فحص دوري للمصادر. لا تحمل الإشعارات أي معرّفات شخصية، ويمكن إيقافها من الإعدادات أو من إعدادات النظام.',
    ]),
    const LegalSection('التنزيلات', <String>[
      'تُخزَّن الملفات المنزَّلة في مساحة التطبيق الخاصة. التطبيق لا يشاركها ولا يرفعها، وتُحذف عند حذف التنزيل أو مسح بيانات التطبيق.',
    ]),
    const LegalSection('النسخ الاحتياطي', <String>[
      'ملف النسخة الاحتياطية يُنشأ على جهازك ويُحفظ حيث تختار أنت. لا يمرّ عبر خوادمنا. الملف لا يتضمن كلمات مرور ولا رموز قفل.',
    ]),
    const LegalSection('قفل التطبيق', <String>[
      'يُحفظ رمز القفل كتجزئة مملّحة في التخزين الآمن للنظام، ولا يمكن استرجاعه كنص. بصمة الإصبع تُعالج داخل النظام ولا تصل إلى التطبيق.',
    ]),
    const LegalSection('الحد العمري', <String>[
      'التطبيق موجّه لمن هم في سن 13 عاماً أو أكبر. إن كنت أصغر، فيجب استخدامه بإشراف أحد الوالدين أو من ينوب عنهما.',
    ]),
    const LegalSection('تغييرات السياسة', <String>[
      'قد نحدّث هذا المستند عند إضافة ميزات جديدة. سيظهر تاريخ آخر تحديث أعلى الصفحة، ويُعد استمرارك في الاستخدام موافقة على النسخة المحدّثة.',
    ]),
    const LegalSection('تواصل معنا', <String>[
      'لأي سؤال يتعلق بالخصوصية راسلنا على $supportEmail.',
    ]),
  ];

  static final List<LegalSection> _privacyEn = <LegalSection>[
    const LegalSection('Overview', <String>[
      'This document explains what Anilord stores on your device, what it never stores, and how you stay in control. Nothing is collected on our servers; the app works without an account.',
    ]),
    const LegalSection('Data kept on your device', <String>[
      'Your library, watch progress, preferences, recent searches, download history and notification settings are stored locally only. They are never uploaded to an external service.',
      'You can erase all of it at any time by clearing the app data from the system settings.',
    ]),
    const LegalSection('Account data', <String>[
      'An account is optional. When you create one, authentication data is held by the identity provider we use, and your password is never kept on the device.',
      'Some upcoming features rely on a cloud identity provider; this document will be updated before they are enabled.',
    ]),
    const LegalSection('Notifications', <String>[
      'New-episode alerts are generated on your device from periodic checks. Notifications carry no personal identifiers, and you can disable them in the app or in the system settings.',
    ]),
    const LegalSection('Downloads', <String>[
      'Downloaded files live in the app private storage. The app never shares or uploads them, and they are removed when you delete a download or clear app data.',
    ]),
    const LegalSection('Backups', <String>[
      'A backup file is created on your device and saved wherever you choose. It never passes through our servers, and it contains no passwords or lock codes.',
    ]),
    const LegalSection('App lock', <String>[
      'Your lock code is stored as a salted hash in the system secure storage and cannot be recovered as text. Fingerprints are handled by the operating system and never reach the app.',
    ]),
    const LegalSection('Age requirement', <String>[
      'The app is intended for people aged 13 and over. If you are younger, use it with the supervision of a parent or guardian.',
    ]),
    const LegalSection('Changes to this policy', <String>[
      'We may update this document when new features arrive. The last-updated date appears at the top of the page, and continued use means you accept the revised version.',
    ]),
    const LegalSection('Contact', <String>[
      'For any privacy question, write to $supportEmail.',
    ]),
  ];

  static final List<LegalSection> _termsAr = <LegalSection>[
    const LegalSection('قبول الشروط', <String>[
      'باستخدامك Anilord فإنك توافق على هذه الشروط. إن لم تكن موافقاً عليها، يُرجى التوقف عن استخدام التطبيق.',
    ]),
    const LegalSection('الاستخدام المقبول', <String>[
      'التطبيق أداة تصفح وتنظيم محتوى للاستخدام الشخصي غير التجاري. يُمنع إعادة نشر المحتوى، أو بيعه، أو استخدام التطبيق في أي نشاط يخالف القانون في بلدك.',
      'يُمنع محاولة تعطيل حماية التطبيق أو فكّه أو إساءة استخدام خدماته الآلية.',
    ]),
    const LegalSection('الملكية', <String>[
      'التطبيق واسمه وهويته البصرية ملك لأصحابه. المحتوى المعروض ملك لأصحاب الحقوق، ويُعرض عبر خدمات طرف ثالث لا نتحكم فيها.',
    ]),
    const LegalSection('إخلاء المسؤولية', <String>[
      'يُقدَّم التطبيق «كما هو». لا نضمن استمرار توفر المحتوى أو دقته، ولا نتحمل مسؤولية أي انقطاع ناتج عن خدمات خارجية أو شبكة المستخدم.',
    ]),
    const LegalSection('الحساب والأمان', <String>[
      'أنت مسؤول عن الحفاظ على سرية بيانات حسابك وقفل تطبيقك. أبلغنا فوراً عن أي استخدام غير مصرّح به.',
    ]),
    const LegalSection('التنزيلات والتخزين', <String>[
      'أنت مسؤول عن المساحة التي تستهلكها التنزيلات على جهازك، وعن الالتزام بما يسمح به قانون بلدك بشأن نسخ المحتوى للاستخدام الشخصي.',
    ]),
    const LegalSection('التعديلات', <String>[
      'قد نغيّر هذه الشروط عند تطوير التطبيق. يُنشر تاريخ آخر تحديث أعلى الصفحة، ويُعد استمرارك في الاستخدام قبولاً لها.',
    ]),
    const LegalSection('إنهاء الاستخدام', <String>[
      'يمكنك التوقف عن استخدام التطبيق في أي وقت وحذف بياناته من جهازك. ويحق لنا تعليق الوصول عند إساءة الاستخدام.',
    ]),
    const LegalSection('تواصل معنا', <String>[
      'لأي استفسار حول هذه الشروط راسلنا على $supportEmail.',
    ]),
  ];

  static final List<LegalSection> _termsEn = <LegalSection>[
    const LegalSection('Acceptance', <String>[
      'By using Anilord you agree to these terms. If you do not agree, please stop using the app.',
    ]),
    const LegalSection('Acceptable use', <String>[
      'The app is a browsing and organising tool for personal, non-commercial use. You may not republish or sell its content, or use the app for any activity that breaks the law where you live.',
      'Attempting to disable or reverse-engineer the app protections, or to abuse its automated services, is not permitted.',
    ]),
    const LegalSection('Ownership', <String>[
      'The app, its name and its visual identity belong to their owners. Displayed content belongs to its rights holders and is delivered by third-party services we do not control.',
    ]),
    const LegalSection('Disclaimer', <String>[
      'The app is provided as is. We do not guarantee that content stays available or accurate, and we are not responsible for interruptions caused by external services or by your network.',
    ]),
    const LegalSection('Account and security', <String>[
      'You are responsible for keeping your account credentials and app lock confidential. Tell us immediately about any unauthorised use.',
    ]),
    const LegalSection('Downloads and storage', <String>[
      'You are responsible for the storage your downloads use on your device, and for following the rules your country applies to personal copies of content.',
    ]),
    const LegalSection('Changes', <String>[
      'We may change these terms as the app evolves. The last-updated date is published at the top of the page, and continued use means you accept them.',
    ]),
    const LegalSection('Ending use', <String>[
      'You may stop using the app at any time and delete its data from your device. We may suspend access where the app is misused.',
    ]),
    const LegalSection('Contact', <String>[
      'For any question about these terms, write to $supportEmail.',
    ]),
  ];
}
