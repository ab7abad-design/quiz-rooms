// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'لوحة تحكم غرف المسابقات';

  @override
  String get configMissing =>
      'ملف الإعدادات ناقص. شغّل اللوحة مع config/dev.json';

  @override
  String startupFailed(String error) {
    return 'تعذّر التشغيل: $error';
  }

  @override
  String get loading => 'جارٍ التحميل';

  @override
  String get retry => 'أعد المحاولة';

  @override
  String get save => 'حفظ';

  @override
  String get saved => 'تم الحفظ';

  @override
  String get cancel => 'إلغاء';

  @override
  String get confirm => 'تأكيد';

  @override
  String get create => 'إنشاء';

  @override
  String get delete => 'حذف';

  @override
  String get search => 'بحث';

  @override
  String get nothingFound => 'لا توجد نتائج';

  @override
  String get enabled => 'مفعّل';

  @override
  String get disabled => 'موقوف';

  @override
  String get yes => 'نعم';

  @override
  String get no => 'لا';

  @override
  String get none => 'بدون';

  @override
  String get key => 'المفتاح';

  @override
  String get keyHelp =>
      'بالإنجليزية الصغيرة وأرقام و _ ، ولا يتغير بعد الإنشاء';

  @override
  String get keyInvalid => 'المفتاح أو الاسم غير صالح';

  @override
  String get nameAr => 'الاسم بالعربية';

  @override
  String get descriptionAr => 'الوصف بالعربية';

  @override
  String get badgeAr => 'نص الشارة';

  @override
  String get sortOrder => 'الترتيب';

  @override
  String get params => 'الأرقام والخيارات';

  @override
  String get noParams => 'لا توجد أرقام لهذا العنصر';

  @override
  String get fixInvalidFields => 'صحّح الحقول غير الصالحة قبل الحفظ';

  @override
  String get invalidInt => 'اكتب عدداً صحيحاً (0 أو أكثر)';

  @override
  String get invalidNumber => 'اكتب رقماً (0 أو أكثر)';

  @override
  String get invalidJson => 'الصيغة غير صالحة';

  @override
  String get invalidVersion => 'رقم الإصدار يجب أن يكون مثل 1.2.3';

  @override
  String get errorNotAllowed => 'ليست لديك صلاحية لهذا الإجراء';

  @override
  String get errorDuplicate => 'هذا موجود مسبقاً';

  @override
  String errorServer(String message) {
    return 'حدث خطأ في الخادم: $message';
  }

  @override
  String get unknownUser => 'غير معروف';

  @override
  String get guestUser => 'زائر';

  @override
  String get changeUser => 'تغيير';

  @override
  String get findUser => 'ابحث عن حساب';

  @override
  String get findUserHelp => 'بالبريد أو الاسم أو المعرّف، 3 أحرف على الأقل';

  @override
  String get email => 'البريد الإلكتروني';

  @override
  String get invalidEmail => 'اكتب بريداً صحيحاً';

  @override
  String get loginHint => 'اكتب بريدك، وسنرسل لك رابط دخول.';

  @override
  String get loginSendLink => 'أرسل رابط الدخول';

  @override
  String get loginWithGoogle => 'الدخول بـ Google';

  @override
  String get loginOr => 'أو';

  @override
  String loginLinkSent(String email) {
    return 'أرسلنا رابط الدخول إلى $email. افتحه في هذا المتصفح.';
  }

  @override
  String get loginUseAnotherEmail => 'استخدم بريداً آخر';

  @override
  String get noAccessTitle => 'لا توجد صلاحيات';

  @override
  String noAccessBody(String email) {
    return 'الحساب $email ليس له صلاحيات في لوحة التحكم. اطلب من المالك إعطاءك دوراً.';
  }

  @override
  String get signOut => 'تسجيل الخروج';

  @override
  String signedInAsOwner(String email) {
    return '$email · المالك';
  }

  @override
  String get noSectionsYet => 'أقسامك تُضاف في المراحل القادمة.';

  @override
  String get groupGame => 'اللعب';

  @override
  String get groupAccounts => 'الحسابات';

  @override
  String get groupGeneral => 'عام';

  @override
  String get groupStaff => 'المشرفون';

  @override
  String get sectionModes => 'الأنماط';

  @override
  String get sectionRules => 'القوانين والنقاط';

  @override
  String get sectionLifelines => 'وسائل المساعدة';

  @override
  String get sectionTransitions => 'الشاشات الانتقالية';

  @override
  String get sectionTiers => 'المستويات';

  @override
  String get sectionProducts => 'خطط المتجر';

  @override
  String get sectionGrants => 'المنح اليدوي';

  @override
  String get sectionSettings => 'الإعدادات';

  @override
  String get sectionTexts => 'النصوص';

  @override
  String get sectionRoles => 'الأدوار';

  @override
  String get sectionMembers => 'المشرفون';

  @override
  String get sectionAudit => 'سجل الأعمال';

  @override
  String get settingsSubtitle =>
      'كل رقم وإعداد في التطبيق. الأرقام عدّادات حرة، والمؤقتات بالملّي ثانية.';

  @override
  String get settingsSectionTimers => 'المؤقتات';

  @override
  String get settingsSectionRooms => 'الغرف';

  @override
  String get settingsSectionAnswers => 'الإجابات';

  @override
  String get settingsSectionChat => 'الدردشة';

  @override
  String get settingsSectionRetention => 'مدة حفظ البيانات';

  @override
  String get settingsSectionAccounts => 'الحسابات';

  @override
  String get settingsSectionSubscriptions => 'الاشتراكات';

  @override
  String get settingsSectionAds => 'الإعلانات المكافئة';

  @override
  String get settingsSectionMedia => 'الصور والفيديو';

  @override
  String get settingsSectionStaff => 'المشرفون';

  @override
  String get appVersionsTitle => 'إجبار التحديث';

  @override
  String get appVersionsSubtitle =>
      'من يملك نسخة أقدم من «أقل نسخة» يُطلب منه التحديث قبل اللعب.';

  @override
  String get minVersion => 'أقل نسخة';

  @override
  String get latestVersion => 'أحدث نسخة';

  @override
  String get storeUrl => 'رابط المتجر';

  @override
  String textsSubtitle(int count) {
    return 'عدد النصوص: $count. كل كلمة يعرضها التطبيق من هنا.';
  }

  @override
  String get textAdd => 'إضافة نص';

  @override
  String get textEdit => 'تعديل نص';

  @override
  String get textKey => 'مفتاح النص';

  @override
  String get textKeyHelp => 'مثل home.tab.games';

  @override
  String get textKeyInvalid =>
      'المفتاح يجب أن يكون مثل section.name بأحرف إنجليزية صغيرة';

  @override
  String get textValue => 'النص';

  @override
  String get textPlaceholdersHelp =>
      'الكلمات بين الأقواس المعقوفة يملؤها التطبيق، فلا تغيّرها';

  @override
  String get textNote => 'ملاحظة (اختيارية)';

  @override
  String get textDeleteTitle => 'حذف النص؟';

  @override
  String textDeleteBody(String key) {
    return 'سيُحذف النص «$key». إذا كان التطبيق يستخدمه سيظهر مكانه المفتاح.';
  }

  @override
  String textKeyIs(String key) {
    return 'مفتاح النص: $key';
  }

  @override
  String get modesSubtitle =>
      'كل نمط يجمع أشكالاً وأنواع نقاط وإضافات ووسائل موجودة.';

  @override
  String get modeCreate => 'نمط جديد';

  @override
  String get backToModes => 'كل الأنماط';

  @override
  String get modeBasics => 'الأساسيات';

  @override
  String modeKeyLabel(String key) {
    return 'المفتاح: $key';
  }

  @override
  String get delivery => 'طريقة الطرح';

  @override
  String get teamDelivery => 'طريقة الطرح في وضع الفرق';

  @override
  String get deliveryAll => 'على الجميع';

  @override
  String get deliveryBoard => 'لوحة بالدور';

  @override
  String get deliveryTeamRotation => 'تناوب الفرق';

  @override
  String get ruleMode => 'القانون';

  @override
  String get ruleModeDraw => 'قرعة لكل سؤال';

  @override
  String get ruleModeFixed => 'ثابت';

  @override
  String get separateBank => 'بنك أسئلة منفصل';

  @override
  String get separateBankHelp =>
      'عند التفعيل يستخدم النمط تصنيفاته الخاصة بدل الشجرة المشتركة';

  @override
  String get creatorOptions => 'ما يستطيع منشئ الغرفة تغييره';

  @override
  String get optCategories => 'التصنيفات';

  @override
  String get optQuestionTime => 'وقت السؤال';

  @override
  String get optRounds => 'عدد الجولات';

  @override
  String get optCategoryCount => 'عدد الفئات';

  @override
  String get optMaxPlayers => 'عدد المشاركين';

  @override
  String get optLifelines => 'وسائل المساعدة';

  @override
  String get optPrivate => 'غرفة خاصة';

  @override
  String get optTeams => 'وضع الفرق';

  @override
  String get optFormat => 'شكل واحد للأسئلة (يختاره المنشئ لكل الجولات)';

  @override
  String get modeParams => 'خيارات النمط';

  @override
  String get modeComponents => 'مكوّنات النمط';

  @override
  String get modeComponentsHelp =>
      'الوزن = فرصة المكوّن في القرعة مقارنة بغيره';

  @override
  String get weight => 'الوزن';

  @override
  String get kindFormats => 'الأشكال';

  @override
  String get kindScoring => 'أنواع النقاط';

  @override
  String get kindAddons => 'الإضافات';

  @override
  String get kindLifelines => 'الوسائل';

  @override
  String get boardLevels => 'مستويات لوحة الفئات';

  @override
  String get boardLevelsHelp =>
      'عدد ما يراه كل مستوى حساب يُضبط في قسم المستويات';

  @override
  String levelN(int level) {
    return 'المستوى $level';
  }

  @override
  String get points => 'النقاط';

  @override
  String get levelAdd => 'إضافة مستوى';

  @override
  String get levelDeleteTitle => 'حذف المستوى؟';

  @override
  String levelDeleteBody(int level) {
    return 'سيُحذف المستوى $level من لوحة الفئات.';
  }

  @override
  String get compatibility => 'التوافق';

  @override
  String get formatsSubtitle =>
      'أشكال الأسئلة ونقاطها الأساسية. الشكل الموقوف لا يدخل القرعة.';

  @override
  String get scoringSubtitle => 'طريقة توزيع النقاط على من أجاب صحيحاً.';

  @override
  String get addonsSubtitle =>
      'إضافات تدخل القرعة فوق الشكل. فرصة القرعة من 0 إلى 1.';

  @override
  String get drawChance => 'فرصة القرعة';

  @override
  String get compatibilitySubtitle =>
      'أي نوع نقاط وأي إضافة يصلح مع كل شكل. مرّر المؤشر على المربع لقراءة الملاحظة.';

  @override
  String get lifelinesSubtitle =>
      'اسم كل وسيلة ووصفها ومرات استخدامها وأرقامها والأشكال التي تعمل معها.';

  @override
  String get usesPerMatch => 'مرات الاستخدام في المباراة';

  @override
  String get affectsOthers => 'تؤثر على لاعبين آخرين';

  @override
  String get worksWithFormats => 'تعمل مع';

  @override
  String get transitionsSubtitle =>
      'الحركات بين الشاشات. نصوصها في قسم النصوص بالمفتاح المكتوب.';

  @override
  String get durationMs => 'المدة (ملّي ثانية)';

  @override
  String get animation => 'الحركة';

  @override
  String get sound => 'الصوت';

  @override
  String get tiersSubtitle =>
      'اضغط على أي قيمة لتعديلها. الميزة الجديدة تظهر في كل المستويات بقيمتها الافتراضية.';

  @override
  String get feature => 'الميزة';

  @override
  String get featureAdd => 'ميزة جديدة';

  @override
  String get featureKeyHelp => 'مثل max_teams، ويقرؤه التطبيق';

  @override
  String get tierAdd => 'مستوى جديد';

  @override
  String get tierEdit => 'تعديل المستوى';

  @override
  String get tierRank => 'الأولوية';

  @override
  String get tierRankHelp => 'الأعلى يغلب إذا كان لدى اللاعب أكثر من منحة';

  @override
  String defaultValue(String value) {
    return '$value (افتراضي)';
  }

  @override
  String get defaultValueLabel => 'القيمة الافتراضية';

  @override
  String get typeNumber => 'رقم';

  @override
  String get typeYesNo => 'نعم / لا';

  @override
  String get productsSubtitle =>
      'السعر الفعلي يُضبط في Google Play وApp Store. هنا رقم المنتج والسعر المشطوب والخصم والشارة.';

  @override
  String get productsEmpty =>
      'لا توجد خطط بعد. تُربط بالمتجر في خطوة الاشتراكات.';

  @override
  String get productAdd => 'خطة جديدة';

  @override
  String get productEdit => 'تعديل الخطة';

  @override
  String get tier => 'المستوى';

  @override
  String get store => 'المتجر';

  @override
  String get storeGoogle => 'Google Play';

  @override
  String get storeApple => 'App Store';

  @override
  String get plan => 'الخطة';

  @override
  String get planHelp => 'daily أو monthly أو yearly';

  @override
  String get productId => 'رقم المنتج في المتجر';

  @override
  String get durationDays => 'المدة بالأيام';

  @override
  String get durationDaysHelp => 'اتركها فارغة للاشتراك المتجدد';

  @override
  String strikePrice(String currency) {
    return 'السعر المشطوب ($currency)';
  }

  @override
  String get discountPct => 'نسبة الخصم %';

  @override
  String get badgeTextKey => 'مفتاح نص الشارة';

  @override
  String get badgeTextKeyHelp =>
      'مثل upgrade.badge.best_value، ونصه في قسم النصوص';

  @override
  String get renewing => 'متجدد';

  @override
  String get grantsSubtitle =>
      'امنح أي حساب أي مستوى بدون دفع، لمدة أو دائماً، واسحبه متى شئت.';

  @override
  String get recentGrants => 'آخر المنح';

  @override
  String get userGrants => 'منح هذا الحساب';

  @override
  String get noGrants => 'لا توجد منح';

  @override
  String get grant => 'منح';

  @override
  String grantTitle(String user) {
    return 'منح مستوى لـ $user';
  }

  @override
  String get days => 'عدد الأيام';

  @override
  String get daysForeverHelp => 'اتركه فارغاً للمنح الدائم';

  @override
  String get forever => 'دائم';

  @override
  String grantLine(String source, String from, String to, String revoked) {
    return '$source · من $from إلى $to $revoked';
  }

  @override
  String revokedOn(String date) {
    return '· سُحب في $date';
  }

  @override
  String get sourcePurchase => 'شراء';

  @override
  String get sourceAdmin => 'منح يدوي';

  @override
  String get sourceTrial => 'تجربة';

  @override
  String get revoke => 'سحب';

  @override
  String get revokeTitle => 'سحب المنحة؟';

  @override
  String get revokeBody => 'يرجع اللاعب لمستواه السابق فوراً.';

  @override
  String get rolesSubtitle =>
      'أنشئ دوراً واختر صلاحياته، ثم أعطه لأي حساب من قسم المشرفين.';

  @override
  String get rolesEmpty => 'لا توجد أدوار بعد';

  @override
  String get roleAdd => 'دور جديد';

  @override
  String get roleEdit => 'تعديل الدور';

  @override
  String get role => 'الدور';

  @override
  String get permissions => 'الصلاحيات';

  @override
  String permissionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count صلاحية',
      few: '$count صلاحيات',
      two: 'صلاحيتان',
      one: 'صلاحية واحدة',
      zero: 'بدون صلاحيات',
    );
    return '$_temp0';
  }

  @override
  String get ownerDefaultPermission => 'للمالك افتراضياً، أعطها بحذر';

  @override
  String get showBadge => 'تظهر شارة بجانب اسمه في الدردشة';

  @override
  String get roleDeleteTitle => 'حذف الدور؟';

  @override
  String roleDeleteBody(String role) {
    return 'سيُحذف الدور «$role» ويفقد كل من يحمله صلاحياته.';
  }

  @override
  String get membersSubtitle =>
      'من يحمل كل دور. السحب يوقف الصلاحيات فوراً ويبقى في السجل.';

  @override
  String get membersEmpty => 'لا يوجد مشرفون بعد';

  @override
  String get createRoleFirst => 'أنشئ دوراً أولاً من قسم الأدوار.';

  @override
  String get memberAdd => 'تعيين مشرف';

  @override
  String get assign => 'تعيين';

  @override
  String get memberRevokeTitle => 'سحب الدور؟';

  @override
  String memberRevokeBody(String user, String role) {
    return 'سيفقد $user دور «$role».';
  }

  @override
  String get ownersTitle => 'الملّاك';

  @override
  String get ownerAdd => 'إضافة مالك';

  @override
  String ownerAddConfirm(String user) {
    return 'سيحصل $user على كل الصلاحيات، ومنها إضافة الملّاك وحذفهم. متأكد؟';
  }

  @override
  String get ownerRemove => 'إزالة مالك';

  @override
  String ownerRemoveConfirm(String user) {
    return 'سيفقد $user صلاحيات المالك. لا يمكن إزالة آخر مالك.';
  }

  @override
  String auditSubtitle(int count) {
    return 'آخر $count إجراء. افتح أي سطر لترى ما تغيّر.';
  }

  @override
  String get auditEmpty => 'لا توجد إجراءات مسجّلة';

  @override
  String get filterByTable => 'تصفية باسم الجدول';

  @override
  String get actionInsert => 'إضافة';

  @override
  String get actionUpdate => 'تعديل';

  @override
  String get actionDelete => 'حذف';

  @override
  String get actionRevert => 'تراجع';

  @override
  String get revert => 'تراجع';

  @override
  String get revertTitle => 'التراجع عن هذا الإجراء؟';

  @override
  String get revertBody =>
      'يرجع الصف لقيمته قبل الإجراء، ويُسجّل التراجع نفسه.';

  @override
  String revertedBy(String user) {
    return 'تراجع عنه $user';
  }

  @override
  String get noChanges => 'لا توجد تغييرات ظاهرة';

  @override
  String get groupBank => 'بنك الأسئلة';

  @override
  String get sectionQuestions => 'الأسئلة';

  @override
  String get sectionBank => 'التصنيفات والفئات';

  @override
  String get all => 'الكل';

  @override
  String get more => 'المزيد';

  @override
  String get rename => 'إعادة التسمية';

  @override
  String get moveUp => 'تحريك للأعلى';

  @override
  String get moveDown => 'تحريك للأسفل';

  @override
  String get group => 'التصنيف';

  @override
  String get category => 'الفئة';

  @override
  String get format => 'الشكل';

  @override
  String get level => 'المستوى';

  @override
  String get levelHelp => 'يحدد خانته في لوحة الفئات';

  @override
  String get bankSubtitle =>
      'التصنيفات وفئاتها. الموقوف لا يظهر في اللعب، والفئة التي فيها أسئلة لا تُحذف.';

  @override
  String get bankTree => 'الشجرة';

  @override
  String get bankShared => 'المشتركة بين الأنماط';

  @override
  String get bankEmpty => 'لا توجد تصنيفات في هذه الشجرة';

  @override
  String get groupAdd => 'تصنيف جديد';

  @override
  String get groupEmpty => 'لا توجد فئات. أضف فئة من قائمة التصنيف.';

  @override
  String groupSummary(int categories, int questions) {
    return '$categories فئة · $questions سؤال';
  }

  @override
  String get groupNotEmpty => 'انقل فئات هذا التصنيف أو احذفها أولاً';

  @override
  String get groupDeleteTitle => 'حذف التصنيف؟';

  @override
  String groupDeleteBody(String name) {
    return 'سيُحذف التصنيف «$name».';
  }

  @override
  String get categoryAdd => 'فئة جديدة';

  @override
  String get categoryMove => 'نقل إلى تصنيف آخر';

  @override
  String get categoryCopy => 'نسخ مع أسئلتها';

  @override
  String categoryCounts(int approved, int pending) {
    return 'معتمد $approved · بانتظار المراجعة $pending';
  }

  @override
  String categoryNotEmpty(int count) {
    return 'في هذه الفئة $count سؤال. انقلها أو أوقف الفئة بدل حذفها.';
  }

  @override
  String get categoryDeleteTitle => 'حذف الفئة؟';

  @override
  String categoryDeleteBody(String name) {
    return 'ستُحذف الفئة «$name».';
  }

  @override
  String get questionsSubtitle =>
      'اكتب الأسئلة وراجعها. السؤال لا يظهر في اللعب حتى يُعتمد.';

  @override
  String get questionsEmpty => 'لا توجد أسئلة بهذه التصفية';

  @override
  String get questionAdd => 'سؤال جديد';

  @override
  String get searchQuestions => 'بحث في نص السؤال';

  @override
  String get statusPending => 'بانتظار المراجعة';

  @override
  String get statusApproved => 'معتمد';

  @override
  String get statusRejected => 'مرفوض';

  @override
  String get statusDisabled => 'موقوف';

  @override
  String get approve => 'اعتماد';

  @override
  String get reject => 'رفض';

  @override
  String get disable => 'إيقاف';

  @override
  String get hasMedia => 'فيه وسائط';

  @override
  String get needsMedia => 'يحتاج صورة';

  @override
  String get previousPage => 'الصفحة السابقة';

  @override
  String get nextPage => 'الصفحة التالية';

  @override
  String pageN(int n) {
    return 'صفحة $n';
  }

  @override
  String get backToQuestions => 'كل الأسئلة';

  @override
  String get questionLocked =>
      'هذا السؤال تمت مراجعته، ولا يعدّله إلا المراجع.';

  @override
  String get questionSection => 'السؤال';

  @override
  String get prompt => 'نص السؤال';

  @override
  String get answersSection => 'الأجوبة';

  @override
  String get answersHelpTopTen =>
      'رتّبها من الأشهر (#1) إلى الأندر. الصيغ المقبولة تُفصل بفاصلة.';

  @override
  String get answersHelpOrder =>
      'اكتب العناصر بالترتيب الصحيح، والتطبيق يخلطها للاعبين.';

  @override
  String get answersHelpMcq => 'اختر الخيار الصحيح بالدائرة.';

  @override
  String get answersHelpTyped =>
      'الجواب الصحيح، وصيغ أخرى مقبولة. الأخطاء الإملائية البسيطة تُقبل تلقائياً.';

  @override
  String get answersHelpBluff =>
      'جواب صحيح غريب حتى تنجح الأجوبة المزيفة، وصيغه الأخرى.';

  @override
  String get answer => 'الجواب';

  @override
  String optionN(int n) {
    return 'الخيار $n';
  }

  @override
  String get aliases => 'صيغ أخرى مقبولة';

  @override
  String get aliasesHelp => 'افصل بينها بفاصلة';

  @override
  String get addItem => 'إضافة عنصر';

  @override
  String get modesSection => 'الأنماط التي يظهر فيها';

  @override
  String get noModeForFormat =>
      'لا يوجد نمط يقبل هذا الشكل. فعّله من قسم الأنماط.';

  @override
  String get mediaSection => 'الصورة أو الفيديو أو الرموز';

  @override
  String get noMedia => 'بدون وسائط';

  @override
  String get mediaImage => 'صورة السؤال';

  @override
  String get mediaRemove => 'إزالة من السؤال';

  @override
  String get uploadImage => 'رفع صورة';

  @override
  String get uploadVideo => 'رفع فيديو';

  @override
  String get emojiContent => 'رموز (إيموجي)';

  @override
  String get useEmoji => 'استخدم الرموز';

  @override
  String get noUploadPermission => 'رفع الصور والفيديو يحتاج صلاحية الوسائط.';

  @override
  String get mediaNote => 'ملاحظة بالصورة المطلوبة';

  @override
  String get mediaNoteHelp => 'إذا كان السؤال يحتاج صورة لم تُرفع بعد';

  @override
  String videoSeconds(String seconds) {
    return 'فيديو $seconds ثانية';
  }

  @override
  String mediaTooBig(String size, String max) {
    return 'حجم الملف $size ميغابايت، والحد $max ميغابايت.';
  }

  @override
  String mediaTooLong(String seconds, String max) {
    return 'مدة الفيديو $seconds ثانية، والحد $max ثانية. قصّه ثم ارفعه.';
  }

  @override
  String get mediaUnreadable => 'تعذّرت قراءة الملف';

  @override
  String get questionDeleteTitle => 'حذف السؤال؟';

  @override
  String get questionDeleteBody => 'سيُحذف السؤال وأجوبته نهائياً.';

  @override
  String reasonAnswersCount(int min, int max) {
    return 'عدد الأجوبة غير صحيح: المطلوب من $min إلى $max.';
  }

  @override
  String get reasonEmptyText => 'يوجد جواب فارغ.';

  @override
  String get reasonOneCorrect => 'اختر خياراً صحيحاً واحداً.';

  @override
  String get reasonNoModes => 'اختر نمطاً واحداً على الأقل.';

  @override
  String get reasonModeFormat => 'أحد الأنماط المختارة لا يقبل هذا الشكل.';

  @override
  String get reasonUnknownFormat => 'شكل غير معروف.';

  @override
  String get reasonNoPrompt => 'اكتب نص السؤال.';

  @override
  String get reasonNoCategory => 'اختر الفئة.';

  @override
  String get reasonBadLevel => 'المستوى رقم 1 أو أكثر.';

  @override
  String get tryAnswerSection => 'جرّب جواباً';

  @override
  String get tryAnswerHelp =>
      'اكتب جواباً كما قد يكتبه لاعب، وشاهد هل يقبله الخادم. نسبة الأخطاء المقبولة في الإعدادات ← الإجابات.';

  @override
  String get tryAnswerSaveFirst => 'احفظ السؤال أولاً ثم جرّب الأجوبة.';

  @override
  String get tryAnswerInput => 'جواب اللاعب';

  @override
  String get tryAnswer => 'جرّب';

  @override
  String tryAnswerAccepted(String answer, int distance) {
    return 'مقبول: يطابق «$answer» بعدد أخطاء $distance.';
  }

  @override
  String tryAnswerRejected(String answer, int distance, int allowed) {
    return 'مرفوض: أقرب جواب «$answer» بعدد أخطاء $distance، والمسموح $allowed.';
  }

  @override
  String get tryAnswerNoMatch => 'مرفوض: لا يشبه أي جواب.';

  @override
  String get sectionAvatars => 'الصور الجاهزة';

  @override
  String get avatarsSubtitle =>
      'صور يختار منها اللاعبون في «حسابي»، ومنهم الزوار. الموقوفة لا تظهر لهم.';

  @override
  String get avatarsEmpty => 'لا توجد صور بعد';

  @override
  String get avatarAdd => 'إضافة صورة';

  @override
  String get avatarDeleteTitle => 'حذف الصورة؟';

  @override
  String get avatarDeleteBody =>
      'من يستخدم هذه الصورة سيظهر بدون صورة حتى يختار غيرها.';

  @override
  String get categoryTier => 'من يستطيع اختيارها';

  @override
  String get categoryTierHelp =>
      'الفئة المحجوزة تظهر للجميع في صفحة الانتظار، لكنها مقفلة لمن هو أقل من المستوى المختار.';

  @override
  String get everyone => 'الجميع';

  @override
  String tierAndAbove(String tier) {
    return '$tier فأعلى';
  }

  @override
  String categoryTierOnly(String tier) {
    return '$tier فقط';
  }

  @override
  String get groupChat => 'الدردشة';

  @override
  String get sectionChatPresets => 'عبارات الغرف';

  @override
  String get chatPresetsSubtitle =>
      'العبارات الجاهزة التي يرسلها اللاعبون داخل الغرفة. الحصرية تظهر مقفلة لمن لا يملك ميزة «دردشة حصرية» في فئته.';

  @override
  String get presetAdd => 'عبارة جديدة';

  @override
  String get presetEdit => 'تعديل العبارة';

  @override
  String get presetText => 'نص العبارة';

  @override
  String get presetExclusive => 'حصرية';

  @override
  String get presetExclusiveHelp =>
      'متاحة فقط للفئات التي فيها ميزة الدردشة الحصرية';

  @override
  String get presetDeleteTitle => 'حذف العبارة؟';

  @override
  String get sectionBannedWords => 'الكلمات الممنوعة';

  @override
  String get bannedWordsSubtitle =>
      'تُفحص رسائل الدردشة العامة. «رفض» يمنع الرسالة، و«إخفاء» يستبدل الكلمة بنجوم. المطابقة تتجاهل الهمزات والتشكيل و«ال».';

  @override
  String get word => 'الكلمة';

  @override
  String get add => 'إضافة';

  @override
  String get wordActionReject => 'رفض';

  @override
  String get wordActionMask => 'إخفاء';

  @override
  String get bannedWordsEmpty => 'لا توجد كلمات ممنوعة بعد';

  @override
  String get sectionChatModeration => 'الإشراف على الدردشة';

  @override
  String get chatModerationSubtitle =>
      'البلاغات وحالات الكتم والحظر وآخر الرسائل العامة. كل إجراء يُسجَّل في السجل.';

  @override
  String get modReports => 'البلاغات';

  @override
  String get modRestrictions => 'الكتم والحظر';

  @override
  String get modRecent => 'آخر الرسائل';

  @override
  String get modNoName => 'بدون اسم';

  @override
  String get modNoReports => 'لا توجد بلاغات مفتوحة';

  @override
  String get modNoRestrictions => 'لا يوجد كتم أو حظر فعّال';

  @override
  String get modNoMessages => 'لا توجد رسائل';

  @override
  String modReportedBy(String names) {
    return 'أبلغ عنها: $names';
  }

  @override
  String get modDeleteTitle => 'حذف الرسالة؟';

  @override
  String get modDeleteMessage => 'حذف الرسالة';

  @override
  String get modRestrictSender => 'كتم أو حظر المرسل';

  @override
  String get modDismiss => 'تجاهل البلاغ';

  @override
  String get modMute => 'كتم';

  @override
  String get modBan => 'حظر';

  @override
  String get modMuteHelp => 'الكتم: يقرأ الدردشة العامة ولا يكتب فيها.';

  @override
  String get modBanHelp =>
      'الحظر: لا يكتب في الدردشة العامة ولا يرسل عبارات في الغرف.';

  @override
  String get modForever => 'حتى الرفع';

  @override
  String modUntil(String time) {
    return 'حتى $time';
  }

  @override
  String get modHour => 'ساعة';

  @override
  String get modDay => 'يوم';

  @override
  String get modWeek => 'أسبوع';

  @override
  String get modLift => 'رفع';

  @override
  String get modReason => 'السبب (اختياري)';

  @override
  String modRestrictTitle(String name) {
    return 'تقييد $name';
  }

  @override
  String get tabTopTenByMode => 'توب تن حسب طريقة اللعب';

  @override
  String get topTenByModeSubtitle =>
      'الأسئلة بنك واحد، لكن كل نمط فيه توب تن له محاولاته ونقاطه. يُحسب السؤال بأرقام النمط الذي ظهر فيه.';

  @override
  String get ttSolo => 'فردي';

  @override
  String get ttTeams => 'فرق (السؤال يمر على الفرق بالدور)';

  @override
  String get ttAttempts => 'المحاولات (أو الأخطاء المسموحة) لكل لاعب';

  @override
  String get ttCountWrongOnly =>
      'احسب الأخطاء فقط: الإجابة الصحيحة لا تُنقص المحاولات';

  @override
  String get ttRankPoints => 'نقاط الترتيب من #1 إلى #10';

  @override
  String get ttLock => 'كل إجابة لأول من يجدها';

  @override
  String get ttLiveReveal => 'الكشف المباشر: تظهر الإجابة للجميع فوراً';

  @override
  String get ttTeamAttempts => 'محاولات الفريق حسب عدد الفرق (فريقان، 3، 4 …)';

  @override
  String get ttTeamRankPoints => 'نقاط الترتيب للفرق من #1 إلى #10';

  @override
  String get ttTeamDuplicate => 'تكرار إجابة وجدها الزميل يضيّع محاولة';

  @override
  String get ttReadMs => 'وقت قراءة السؤال قبل الإجابة (ملّي ثانية، 0 = بدون)';

  @override
  String get filterMode => 'النمط';

  @override
  String questionsTotal(int n) {
    return 'عدد الأسئلة المطابقة: $n';
  }

  @override
  String get selectPage => 'تحديد كل الصفحة';

  @override
  String selectedN(int n) {
    return 'تم تحديد $n';
  }

  @override
  String get bulkApprove => 'اعتماد المحدد';

  @override
  String get bulkAddMode => 'إضافة نمط';

  @override
  String get bulkRemoveMode => 'إزالة نمط';

  @override
  String get bulkSetLevel => 'تغيير المستوى';

  @override
  String get clearSelection => 'إلغاء التحديد';

  @override
  String bulkDone(int n) {
    return 'تم تحديث $n سؤالاً';
  }

  @override
  String get chooseMode => 'اختر النمط';

  @override
  String get chooseLevel => 'اختر المستوى';

  @override
  String get bulkAddModeHelp => 'يُضاف فقط للأسئلة التي يسمح النمط بشكلها.';

  @override
  String displayPrice(String currency) {
    return 'السعر المعروض ($currency)';
  }

  @override
  String get displayPriceHelp =>
      'يظهر حتى يرسل المتجر سعره الفعلي (والسعر الحقيقي يُضبط في المتجر)';

  @override
  String get paramBoardTransfers => 'مرات انتقال السؤال في اللوحة';

  @override
  String get paramBoardPassTwoTeamsOnly =>
      'ينتقل السؤال فقط مع فريقين (في الفردي أو 3 فرق فأكثر تحترق الخانة)';

  @override
  String get paramTeamsDefault => 'تبدأ الغرفة بالفرق مفعّلة';

  @override
  String get paramTeamsDefaultCount => 'عدد الفرق الافتراضي';

  @override
  String get paramLobbyStartMinReady =>
      'عدد الجاهزين لبدء مؤقت الانطلاق (في الفرق: جاهز من كل فريق)';

  @override
  String get paramLobbyCountdownMs => 'مدة مؤقت الانطلاق (ملّي ثانية)';

  @override
  String get paramLobbyResetOnJoin => 'يُعاد المؤقت عند دخول لاعب جديد';

  @override
  String get paramLobbyMaxResets => 'أقصى مرات إعادة المؤقت';

  @override
  String get paramLobbyEarlyStart => 'زر «ابدأ الآن» لصاحب الغرفة';

  @override
  String get paramLobbyCategoryLimit => 'عدد الفئات لكل لاعب';

  @override
  String get weakestRated => 'الأضعف تقييماً من اللاعبين';

  @override
  String ratingCounts(int up, int down) {
    return '👍 $up · 👎 $down';
  }

  @override
  String get sectionNews => 'الأخبار';

  @override
  String get newsSubtitle =>
      'أخبار صفحة «آخر الأخبار» في التطبيق: المسودة لا تظهر حتى تنشرها، والمميّز يتصدّر الصفحة.';

  @override
  String get newsAdd => 'خبر جديد';

  @override
  String get newsEdit => 'تعديل الخبر';

  @override
  String get newsDeleteTitle => 'حذف هذا الخبر؟';

  @override
  String get newsKind => 'النوع';

  @override
  String get newsKindUpdate => 'تحديث';

  @override
  String get newsKindContest => 'مسابقة';

  @override
  String get newsKindCategory => 'فئة جديدة';

  @override
  String get newsKindGold => 'الذهبي';

  @override
  String get newsTitle => 'العنوان';

  @override
  String get newsBody => 'النص';

  @override
  String get newsCtaTarget => 'زر في الخبر';

  @override
  String get newsCtaLabel => 'نص الزر';

  @override
  String get newsTargetNone => 'بلا زر';

  @override
  String get newsTargetRooms => 'يفتح الغرف';

  @override
  String get newsTargetModes => 'يفتح أنماط اللعب';

  @override
  String get newsTargetProfile => 'يفتح الاسم والشخصية';

  @override
  String get newsTargetAccount => 'يفتح حسابي';

  @override
  String get newsTargetChat => 'يفتح المحادثة';

  @override
  String get newsTargetStore => 'يفتح المتجر';

  @override
  String get newsTargetUrl => 'رابط موقع';

  @override
  String get newsEventAt => 'موعد الحدث (لزر «ذكّرني»)';

  @override
  String get newsEventNone => 'بلا موعد';

  @override
  String get newsFeatured => 'خبر مميّز';

  @override
  String get newsFeaturedHelp => 'يظهر بطاقة كبيرة أعلى الصفحة';

  @override
  String get newsPublished => 'منشور';

  @override
  String get newsLive => 'منشور';

  @override
  String get newsDraft => 'مسودة';

  @override
  String get settingsSectionGame => 'اللعب';

  @override
  String get settingsSectionTheme => 'الألوان والمظهر';

  @override
  String get settingsSectionBrand => 'المستوى الذهبي';

  @override
  String get settingsSectionTeams => 'الفرق';

  @override
  String get settingsSectionCharacter => 'صفحة الشخصية';

  @override
  String get invalidColor => 'اكتب اللون بصيغة #RRGGBB';

  @override
  String get edit => 'تعديل';

  @override
  String get modeQuick => 'سؤال سريع';

  @override
  String get modeTopTen => 'توب تن';

  @override
  String get modeByFormat => 'حسب النمط';

  @override
  String get modeBoard => 'لوحة الفئات';

  @override
  String get groupLook => 'المظهر';

  @override
  String get sectionPalettes => 'لوحات الألوان';

  @override
  String get palettesSubtitle =>
      'اختر لوحة الألوان المستعملة في التطبيق، أو عدّل لوحة، أو انسخها لتصنع لوحة جديدة.';

  @override
  String get paletteInUse => 'المستعملة الآن';

  @override
  String get paletteUse => 'استعملها';

  @override
  String get paletteCopy => 'نسخ إلى لوحة جديدة';

  @override
  String get paletteEdit => 'تعديل اللوحة';

  @override
  String get paletteBg1 => 'الخلفية (الوسط)';

  @override
  String get paletteBg2 => 'الخلفية (الأطراف)';

  @override
  String get paletteTitle => 'العناوين';

  @override
  String get paletteSub => 'النصوص الثانوية';

  @override
  String get paletteAccent => 'الأزرار الرئيسية';

  @override
  String get paletteOnAccent => 'نص الأزرار الرئيسية';

  @override
  String get paletteInk => 'الحدود والنص الداكن';

  @override
  String get paletteBar => 'الشريط السفلي';

  @override
  String get paletteBarIcon => 'أيقونات الشريط السفلي';

  @override
  String get paletteModes => 'ألوان الأنماط';

  @override
  String get paletteMain => 'أساسي';

  @override
  String get paletteLight => 'فاتح';

  @override
  String get paletteTiles => 'ألوان مربعات الخلفية';

  @override
  String get paletteTile => 'مربع';

  @override
  String get sectionCharacterParts => 'أجزاء الشخصية';

  @override
  String get characterPartsSubtitle =>
      'ألوان شخصية الروبوت ووجوهها وإضافاتها. كل جزء مجاني أو ذهبي، ويمكن إيقافه.';

  @override
  String get partColors => 'الألوان';

  @override
  String get partFaces => 'الوجوه';

  @override
  String get partExtras => 'الإضافات';

  @override
  String get partAdd => 'جزء جديد';

  @override
  String get partEdit => 'تعديل الجزء';

  @override
  String get partKey => 'المفتاح';

  @override
  String get partKeyHelp =>
      'حروف إنجليزية صغيرة وأرقام و _ فقط، ولا يتغير بعد الحفظ';

  @override
  String get partColorMain => 'اللون الأساسي';

  @override
  String get partColorLight => 'اللون الفاتح';

  @override
  String get partColorDark => 'لون الحدود';

  @override
  String get partDrawing => 'الرسمة (SVG)';

  @override
  String get partDrawingHelp =>
      'تُرسم على شاشة الشخصية بمقاس 120×120. يجهّزها المصمم.';

  @override
  String get partGold => 'ذهبي فقط';

  @override
  String get partGoldHelp => 'لا يختاره إلا المشتركون في المستوى الذهبي';

  @override
  String get partFree => 'مجاني';

  @override
  String get textColor => 'لون النص (اختياري)';

  @override
  String get textHidden => 'إخفاء هذا النص في التطبيق';

  @override
  String get textHiddenChip => 'مخفي';

  @override
  String get modeIcon => 'أيقونة النمط';

  @override
  String get modeColor => 'لون النمط (فارغ = من لوحة الألوان)';

  @override
  String get iconBolt => 'برق';

  @override
  String get iconCup => 'كأس';

  @override
  String get iconGrid => 'شبكة';

  @override
  String get iconStar => 'نجمة';

  @override
  String get iconTarget => 'هدف';

  @override
  String get iconBrain => 'دماغ';

  @override
  String get iconFlag => 'علم';

  @override
  String get categoryImage => 'صورة الفئة';

  @override
  String get categoryImageRemove => 'إزالة الصورة';

  @override
  String get categoryInfo => 'نص المعلومات (ⓘ)';

  @override
  String get categoryInfoLabel => 'يظهر للاعبين عند الضغط على ⓘ في بطاقة الفئة';

  @override
  String get categoryHasInfo => 'فيها نص معلومات';

  @override
  String get paramBoardQuestionsPerLevel =>
      'أسئلة كل مستوى في اللوحة (اختيار 2 يحتاج ضعف الأسئلة المعتمدة في كل فئة)';

  @override
  String get importButton => 'استيراد أسئلة';

  @override
  String get importTitle => 'استيراد أسئلة';

  @override
  String get importSubtitle =>
      'اطلب الأسئلة من أي ذكاء اصطناعي، ثم الصق ما أعطاك. كل سؤال يُفحص قبل الحفظ، ويدخل بانتظار المراجعة.';

  @override
  String get importBack => 'رجوع للأسئلة';

  @override
  String get importStep1 => 'اطلب الأسئلة من الذكاء الاصطناعي';

  @override
  String get importStep1Body =>
      'انسخ التعليمات والصقها في محادثة الذكاء الاصطناعي (Claude أو ChatGPT أو Gemini)، ثم اكتب بعدها طلبك، مثل: «أعطني 30 سؤالاً عن الدوري السعودي». يمكنك أن ترفق له ملف PDF ليصنع منه الأسئلة.';

  @override
  String get importCopy => 'انسخ التعليمات';

  @override
  String get importCopied =>
      'نُسخت التعليمات، الصقها في محادثة الذكاء الاصطناعي';

  @override
  String get importShowInstructions => 'عرض التعليمات';

  @override
  String get importClose => 'إغلاق';

  @override
  String get importStep2 => 'الصق ما أعطاك';

  @override
  String get importStep2Body =>
      'الصق الرد كما هو (حتى لو فيه كلام قبل الأسئلة أو بعدها)، أو اختر ملفاً حفظته منه.';

  @override
  String get importPasteHint => 'الصق هنا…';

  @override
  String get importCheck => 'افحص الأسئلة';

  @override
  String get importPickFile => 'اختر ملفاً (json أو txt)';

  @override
  String get importStep3 => 'راجع وأدخل';

  @override
  String importSummary(int good, int bad) {
    return 'صالح: $good · فيه مشكلة: $bad. الأسئلة التي فيها مشكلة لا تُدخل؛ صحّحها في النص وافحص مرة أخرى.';
  }

  @override
  String importSave(int n) {
    return 'أدخل $n سؤالاً بانتظار المراجعة';
  }

  @override
  String importSaved(int n) {
    return 'أُدخل $n سؤالاً. تجدها في الأسئلة بحالة «بانتظار المراجعة».';
  }

  @override
  String importLevel(int n) {
    return 'المستوى $n';
  }

  @override
  String importCorrect(String text) {
    return '$text (الصحيحة)';
  }

  @override
  String get importFormatOne => 'إجابة واحدة';

  @override
  String importFormatCount(int n) {
    return '$n إجابات بالضبط';
  }

  @override
  String importFormatRange(int min, int max) {
    return 'من $min إلى $max عناصر';
  }

  @override
  String get importPromptIntro =>
      'أنت تكتب أسئلة لتطبيق مسابقات عربي للاعبين في السعودية والخليج. أعطني الأسئلة بصيغة JSON فقط، دون أي شرح قبلها أو بعدها، على هذا الشكل:';

  @override
  String importPromptRules(String categories, String formats) {
    return 'القواعد:\n1. c هي الفئة، واكتبها حرفياً كما في هذه القائمة فقط (التصنيف/الفئة):\n$categories\n\n2. f هو شكل السؤال، واحد من هذه (وبين القوسين عدد الإجابات):\n$formats\n\n3. l هو المستوى: 1 سهل، 2 متوسط، 3 صعب.\n4. q نص السؤال، و a قائمة الإجابات:\n- في الخيارات المتعددة ضع * قبل الإجابة الصحيحة الوحيدة.\n- في توب تن رتّب الإجابات من الأشهر إلى الأندر.\n- في رتّب العناصر اكتب العناصر بترتيبها الصحيح.\n- في الكتابة والخداع إجابة واحدة.\n5. لكتابة صيغ أخرى مقبولة للإجابة نفسها افصل بينها بالعلامة | مثل: أبوظبي|ابوظبي\n6. معلومات صحيحة ومؤكدة وثابتة مع الوقت، بلا تكرار، بالعربية الواضحة.\n\nطلبي:';
  }

  @override
  String get importErrJson =>
      'لم أجد أسئلة بصيغة JSON في النص. الصق رد الذكاء الاصطناعي كاملاً.';

  @override
  String importErrCategory(String name) {
    return 'الفئة «$name» غير موجودة في البنك';
  }

  @override
  String importErrFormat(String name) {
    return 'الشكل «$name» غير معروف';
  }

  @override
  String importErrLevel(int max) {
    return 'المستوى يجب أن يكون من 1 إلى $max';
  }

  @override
  String get importErrPrompt => 'نص السؤال فارغ';

  @override
  String get importErrAnswers => 'الإجابات ناقصة أو فيها إجابة فارغة';

  @override
  String importErrCount(String n) {
    return 'عدد الإجابات لهذا الشكل: $n';
  }

  @override
  String get importErrOneCorrect =>
      'يجب أن تكون إجابة صحيحة واحدة بالضبط (عليها *)';

  @override
  String get importErrNoModes => 'لا يوجد نمط لعب يقبل هذا الشكل';

  @override
  String get importErrDuplicate => 'السؤال موجود في البنك في الفئة نفسها';

  @override
  String get importErrDuplicateInFile => 'السؤال مكرر في النص نفسه';

  @override
  String importErrServer(String message) {
    return 'رفضه الخادم: $message';
  }

  @override
  String get modeSteps => 'خطوات «كيف تلعب» (سطر لكل خطوة)';

  @override
  String get modeStepsHelp => 'تظهر مرقمة في صفحة النمط الكاملة فوق الشرح';

  @override
  String get modeCover => 'صورة صفحة النمط';

  @override
  String get modeCoverRemove => 'إزالة الصورة';

  @override
  String get sectionStats => 'الإحصائيات';

  @override
  String get statsSubtitle =>
      'أرقام اللعبة من الخادم. اختر الفترة لترى الجديد فيها.';

  @override
  String get statsToday => 'آخر يوم';

  @override
  String get statsWeek => '٧ أيام';

  @override
  String get statsMonth => '٣٠ يوماً';

  @override
  String get statsAll => 'الكل';

  @override
  String get statsRefresh => 'تحديث';

  @override
  String get statsAccounts => 'الحسابات';

  @override
  String get statsRegistered => 'حسابات مسجّلة';

  @override
  String get statsGuests => 'زوّار';

  @override
  String get statsNewRegistered => 'مسجّلون جدد في الفترة';

  @override
  String get statsNewGuests => 'زوّار جدد في الفترة';

  @override
  String get statsActiveDay => 'نشطون آخر ٢٤ ساعة';

  @override
  String get statsActivePeriod => 'نشطون في الفترة';

  @override
  String get statsGold => 'مشتركون ذهبيون';

  @override
  String get statsBanned => 'حسابات محظورة';

  @override
  String get statsAdRewards => 'مكافآت إعلانات في الفترة';

  @override
  String get statsRooms => 'الغرف المنشأة حسب النمط (في الفترة)';

  @override
  String get statsRoomsTotal => 'غرفة';

  @override
  String get statsWaiting => 'تنتظر';

  @override
  String get statsPlaying => 'تلعب';

  @override
  String get statsFinished => 'انتهت';

  @override
  String get statsClosed => 'أُغلقت قبل اللعب';

  @override
  String get statsFormats => 'حسب شكل الأسئلة';

  @override
  String get statsMatches => 'المباريات';

  @override
  String get statsMatchesFinished => 'مباريات مكتملة في الفترة';

  @override
  String get statsAvgPlayers => 'متوسط اللاعبين في المباراة';

  @override
  String get statsQuestions => 'بنك الأسئلة';

  @override
  String get statsApproved => 'معتمدة';

  @override
  String get statsPending => 'بانتظار المراجعة';

  @override
  String get statsRejected => 'مرفوضة';

  @override
  String get statsDisabled => 'موقوفة';

  @override
  String get statsDaily => 'يوماً بيوم';

  @override
  String get statsDay => 'اليوم';

  @override
  String get statsDailyRooms => 'غرف';

  @override
  String get sectionAccounts => 'الحسابات';

  @override
  String get accountsSubtitle =>
      'ابحث عن أي لاعب، اعرض تفاصيله، واحظره أو ارفع حظره. كل حظر يُسجَّل في سجل الأعمال.';

  @override
  String get accountsSearch => 'بحث بالاسم أو البريد أو رقم الحساب';

  @override
  String get accountsAll => 'الكل';

  @override
  String get accountsRegistered => 'مسجّل';

  @override
  String get accountsGuest => 'زائر';

  @override
  String get accountsGold => 'ذهبي';

  @override
  String get accountsBannedFilter => 'محظور';

  @override
  String accountsTotal(int count) {
    return '$count حساب';
  }

  @override
  String get accountsMore => 'عرض المزيد';

  @override
  String get accountsNoName => 'بدون اسم';

  @override
  String accountsJoined(String date) {
    return 'سجّل $date';
  }

  @override
  String accountsLastSeen(String date) {
    return 'آخر ظهور $date';
  }

  @override
  String accountsBannedUntil(String date) {
    return 'محظور حتى $date';
  }

  @override
  String get accountsBannedForever => 'محظور دائماً';

  @override
  String get accountsOwner => 'المالك';

  @override
  String get accountsDetails => 'تفاصيل الحساب';

  @override
  String get accountsId => 'رقم الحساب';

  @override
  String get accountsEmail => 'البريد';

  @override
  String get accountsType => 'النوع';

  @override
  String get accountsTier => 'المستوى';

  @override
  String get accountsSignIn => 'طريقة الدخول';

  @override
  String get accountsMatches => 'مباريات';

  @override
  String get accountsWins => 'فوز';

  @override
  String get accountsAnswers => 'إجابات صحيحة';

  @override
  String get accountsRoomsCreated => 'غرف أنشأها';

  @override
  String get accountsRoomsJoined => 'غرف دخلها';

  @override
  String get accountsMessages => 'رسائل في الدردشة العامة';

  @override
  String get accountsReports => 'بلاغات على رسائله';

  @override
  String get accountsChatRestriction => 'قيد الدردشة';

  @override
  String get accountsBanHistory => 'سجل الحظر';

  @override
  String get accountsNoBans => 'لم يُحظر من قبل';

  @override
  String accountsBanLine(String from, String until, String by) {
    return '$from → $until · $by';
  }

  @override
  String accountsLifted(String date) {
    return 'رُفع $date';
  }

  @override
  String get accountsRecentRooms => 'آخر الغرف';

  @override
  String get accountsHosted => 'أنشأها';

  @override
  String get accountsBan => 'حظر الحساب';

  @override
  String get accountsUnban => 'رفع الحظر';

  @override
  String accountsBanTitle(String name) {
    return 'حظر $name';
  }

  @override
  String get accountsBanHelp =>
      'لن يستطيع إنشاء غرفة أو دخولها أو الإجابة أو الكتابة في أي دردشة حتى ينتهي الحظر.';

  @override
  String get accountsBan30 => 'شهر';

  @override
  String accountsUnbanConfirm(String name) {
    return 'يعود $name للعب والدردشة فوراً.';
  }

  @override
  String get accountsCannotBanOwner => 'لا يمكن حظر المالك';

  @override
  String get accountsCannotBanSelf => 'لا يمكنك حظر نفسك';

  @override
  String get accountsClose => 'إغلاق';

  @override
  String get modePicturePuzzle => 'لغز ترتيب الصورة';

  @override
  String get sectionPuzzleImages => 'صور الألغاز';

  @override
  String get puzzleImagesSubtitle =>
      'ارفع صور لغز ترتيب الصورة (3×3) وحدّد عنوان كل صورة ومستواها. الصور المفعّلة فقط تظهر في الجولات.';

  @override
  String get puzzleAddImage => 'إضافة صورة لغز';

  @override
  String get puzzleEditImage => 'تعديل صورة اللغز';

  @override
  String get puzzleImagesEmpty => 'لا توجد صور ألغاز بعد';

  @override
  String get puzzleImageTitle => 'عنوان الصورة (مثال: برج المملكة)';

  @override
  String get puzzleDifficultyEasy => 'سهل';

  @override
  String get puzzleDifficultyMedium => 'متوسط';

  @override
  String get puzzleDifficultyHard => 'صعب';

  @override
  String puzzleTimesUsed(int count) {
    return 'استُخدمت $count مرة';
  }

  @override
  String get puzzleDeleteTitle => 'حذف صورة اللغز؟';

  @override
  String get puzzleDeleteBody => 'لن تظهر هذه الصورة في الجولات القادمة.';
}
