import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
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
  static const List<Locale> supportedLocales = <Locale>[Locale('ar')];

  /// No description provided for @appTitle.
  ///
  /// In ar, this message translates to:
  /// **'لوحة تحكم غرف المسابقات'**
  String get appTitle;

  /// No description provided for @configMissing.
  ///
  /// In ar, this message translates to:
  /// **'ملف الإعدادات ناقص. شغّل اللوحة مع config/dev.json'**
  String get configMissing;

  /// No description provided for @startupFailed.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر التشغيل: {error}'**
  String startupFailed(String error);

  /// No description provided for @loading.
  ///
  /// In ar, this message translates to:
  /// **'جارٍ التحميل'**
  String get loading;

  /// No description provided for @retry.
  ///
  /// In ar, this message translates to:
  /// **'أعد المحاولة'**
  String get retry;

  /// No description provided for @save.
  ///
  /// In ar, this message translates to:
  /// **'حفظ'**
  String get save;

  /// No description provided for @saved.
  ///
  /// In ar, this message translates to:
  /// **'تم الحفظ'**
  String get saved;

  /// No description provided for @cancel.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء'**
  String get cancel;

  /// No description provided for @confirm.
  ///
  /// In ar, this message translates to:
  /// **'تأكيد'**
  String get confirm;

  /// No description provided for @create.
  ///
  /// In ar, this message translates to:
  /// **'إنشاء'**
  String get create;

  /// No description provided for @delete.
  ///
  /// In ar, this message translates to:
  /// **'حذف'**
  String get delete;

  /// No description provided for @search.
  ///
  /// In ar, this message translates to:
  /// **'بحث'**
  String get search;

  /// No description provided for @nothingFound.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد نتائج'**
  String get nothingFound;

  /// No description provided for @enabled.
  ///
  /// In ar, this message translates to:
  /// **'مفعّل'**
  String get enabled;

  /// No description provided for @disabled.
  ///
  /// In ar, this message translates to:
  /// **'موقوف'**
  String get disabled;

  /// No description provided for @yes.
  ///
  /// In ar, this message translates to:
  /// **'نعم'**
  String get yes;

  /// No description provided for @no.
  ///
  /// In ar, this message translates to:
  /// **'لا'**
  String get no;

  /// No description provided for @none.
  ///
  /// In ar, this message translates to:
  /// **'بدون'**
  String get none;

  /// No description provided for @key.
  ///
  /// In ar, this message translates to:
  /// **'المفتاح'**
  String get key;

  /// No description provided for @keyHelp.
  ///
  /// In ar, this message translates to:
  /// **'بالإنجليزية الصغيرة وأرقام و _ ، ولا يتغير بعد الإنشاء'**
  String get keyHelp;

  /// No description provided for @keyInvalid.
  ///
  /// In ar, this message translates to:
  /// **'المفتاح أو الاسم غير صالح'**
  String get keyInvalid;

  /// No description provided for @nameAr.
  ///
  /// In ar, this message translates to:
  /// **'الاسم بالعربية'**
  String get nameAr;

  /// No description provided for @descriptionAr.
  ///
  /// In ar, this message translates to:
  /// **'الوصف بالعربية'**
  String get descriptionAr;

  /// No description provided for @badgeAr.
  ///
  /// In ar, this message translates to:
  /// **'نص الشارة'**
  String get badgeAr;

  /// No description provided for @sortOrder.
  ///
  /// In ar, this message translates to:
  /// **'الترتيب'**
  String get sortOrder;

  /// No description provided for @params.
  ///
  /// In ar, this message translates to:
  /// **'الأرقام والخيارات'**
  String get params;

  /// No description provided for @noParams.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد أرقام لهذا العنصر'**
  String get noParams;

  /// No description provided for @fixInvalidFields.
  ///
  /// In ar, this message translates to:
  /// **'صحّح الحقول غير الصالحة قبل الحفظ'**
  String get fixInvalidFields;

  /// No description provided for @invalidInt.
  ///
  /// In ar, this message translates to:
  /// **'اكتب عدداً صحيحاً (0 أو أكثر)'**
  String get invalidInt;

  /// No description provided for @invalidNumber.
  ///
  /// In ar, this message translates to:
  /// **'اكتب رقماً (0 أو أكثر)'**
  String get invalidNumber;

  /// No description provided for @invalidJson.
  ///
  /// In ar, this message translates to:
  /// **'الصيغة غير صالحة'**
  String get invalidJson;

  /// No description provided for @invalidVersion.
  ///
  /// In ar, this message translates to:
  /// **'رقم الإصدار يجب أن يكون مثل 1.2.3'**
  String get invalidVersion;

  /// No description provided for @errorNotAllowed.
  ///
  /// In ar, this message translates to:
  /// **'ليست لديك صلاحية لهذا الإجراء'**
  String get errorNotAllowed;

  /// No description provided for @errorDuplicate.
  ///
  /// In ar, this message translates to:
  /// **'هذا موجود مسبقاً'**
  String get errorDuplicate;

  /// No description provided for @errorServer.
  ///
  /// In ar, this message translates to:
  /// **'حدث خطأ في الخادم: {message}'**
  String errorServer(String message);

  /// No description provided for @unknownUser.
  ///
  /// In ar, this message translates to:
  /// **'غير معروف'**
  String get unknownUser;

  /// No description provided for @guestUser.
  ///
  /// In ar, this message translates to:
  /// **'زائر'**
  String get guestUser;

  /// No description provided for @changeUser.
  ///
  /// In ar, this message translates to:
  /// **'تغيير'**
  String get changeUser;

  /// No description provided for @findUser.
  ///
  /// In ar, this message translates to:
  /// **'ابحث عن حساب'**
  String get findUser;

  /// No description provided for @findUserHelp.
  ///
  /// In ar, this message translates to:
  /// **'بالبريد أو الاسم أو المعرّف، 3 أحرف على الأقل'**
  String get findUserHelp;

  /// No description provided for @email.
  ///
  /// In ar, this message translates to:
  /// **'البريد الإلكتروني'**
  String get email;

  /// No description provided for @invalidEmail.
  ///
  /// In ar, this message translates to:
  /// **'اكتب بريداً صحيحاً'**
  String get invalidEmail;

  /// No description provided for @loginHint.
  ///
  /// In ar, this message translates to:
  /// **'اكتب بريدك، وسنرسل لك رابط دخول.'**
  String get loginHint;

  /// No description provided for @loginSendLink.
  ///
  /// In ar, this message translates to:
  /// **'أرسل رابط الدخول'**
  String get loginSendLink;

  /// No description provided for @loginWithGoogle.
  ///
  /// In ar, this message translates to:
  /// **'الدخول بـ Google'**
  String get loginWithGoogle;

  /// No description provided for @loginOr.
  ///
  /// In ar, this message translates to:
  /// **'أو'**
  String get loginOr;

  /// No description provided for @loginLinkSent.
  ///
  /// In ar, this message translates to:
  /// **'أرسلنا رابط الدخول إلى {email}. افتحه في هذا المتصفح.'**
  String loginLinkSent(String email);

  /// No description provided for @loginUseAnotherEmail.
  ///
  /// In ar, this message translates to:
  /// **'استخدم بريداً آخر'**
  String get loginUseAnotherEmail;

  /// No description provided for @noAccessTitle.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد صلاحيات'**
  String get noAccessTitle;

  /// No description provided for @noAccessBody.
  ///
  /// In ar, this message translates to:
  /// **'الحساب {email} ليس له صلاحيات في لوحة التحكم. اطلب من المالك إعطاءك دوراً.'**
  String noAccessBody(String email);

  /// No description provided for @signOut.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الخروج'**
  String get signOut;

  /// No description provided for @signedInAsOwner.
  ///
  /// In ar, this message translates to:
  /// **'{email} · المالك'**
  String signedInAsOwner(String email);

  /// No description provided for @noSectionsYet.
  ///
  /// In ar, this message translates to:
  /// **'أقسامك تُضاف في المراحل القادمة.'**
  String get noSectionsYet;

  /// No description provided for @groupGame.
  ///
  /// In ar, this message translates to:
  /// **'اللعب'**
  String get groupGame;

  /// No description provided for @groupAccounts.
  ///
  /// In ar, this message translates to:
  /// **'الحسابات'**
  String get groupAccounts;

  /// No description provided for @groupGeneral.
  ///
  /// In ar, this message translates to:
  /// **'عام'**
  String get groupGeneral;

  /// No description provided for @groupStaff.
  ///
  /// In ar, this message translates to:
  /// **'المشرفون'**
  String get groupStaff;

  /// No description provided for @sectionModes.
  ///
  /// In ar, this message translates to:
  /// **'الأنماط'**
  String get sectionModes;

  /// No description provided for @sectionRules.
  ///
  /// In ar, this message translates to:
  /// **'القوانين والنقاط'**
  String get sectionRules;

  /// No description provided for @sectionLifelines.
  ///
  /// In ar, this message translates to:
  /// **'وسائل المساعدة'**
  String get sectionLifelines;

  /// No description provided for @sectionTransitions.
  ///
  /// In ar, this message translates to:
  /// **'الشاشات الانتقالية'**
  String get sectionTransitions;

  /// No description provided for @sectionTiers.
  ///
  /// In ar, this message translates to:
  /// **'المستويات'**
  String get sectionTiers;

  /// No description provided for @sectionProducts.
  ///
  /// In ar, this message translates to:
  /// **'خطط المتجر'**
  String get sectionProducts;

  /// No description provided for @sectionGrants.
  ///
  /// In ar, this message translates to:
  /// **'المنح اليدوي'**
  String get sectionGrants;

  /// No description provided for @sectionSettings.
  ///
  /// In ar, this message translates to:
  /// **'الإعدادات'**
  String get sectionSettings;

  /// No description provided for @sectionTexts.
  ///
  /// In ar, this message translates to:
  /// **'النصوص'**
  String get sectionTexts;

  /// No description provided for @sectionRoles.
  ///
  /// In ar, this message translates to:
  /// **'الأدوار'**
  String get sectionRoles;

  /// No description provided for @sectionMembers.
  ///
  /// In ar, this message translates to:
  /// **'المشرفون'**
  String get sectionMembers;

  /// No description provided for @sectionAudit.
  ///
  /// In ar, this message translates to:
  /// **'سجل الأعمال'**
  String get sectionAudit;

  /// No description provided for @settingsSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'كل رقم وإعداد في التطبيق. الأرقام عدّادات حرة، والمؤقتات بالملّي ثانية.'**
  String get settingsSubtitle;

  /// No description provided for @settingsSectionTimers.
  ///
  /// In ar, this message translates to:
  /// **'المؤقتات'**
  String get settingsSectionTimers;

  /// No description provided for @settingsSectionRooms.
  ///
  /// In ar, this message translates to:
  /// **'الغرف'**
  String get settingsSectionRooms;

  /// No description provided for @settingsSectionAnswers.
  ///
  /// In ar, this message translates to:
  /// **'الإجابات'**
  String get settingsSectionAnswers;

  /// No description provided for @settingsSectionChat.
  ///
  /// In ar, this message translates to:
  /// **'الدردشة'**
  String get settingsSectionChat;

  /// No description provided for @settingsSectionRetention.
  ///
  /// In ar, this message translates to:
  /// **'مدة حفظ البيانات'**
  String get settingsSectionRetention;

  /// No description provided for @settingsSectionAccounts.
  ///
  /// In ar, this message translates to:
  /// **'الحسابات'**
  String get settingsSectionAccounts;

  /// No description provided for @settingsSectionSubscriptions.
  ///
  /// In ar, this message translates to:
  /// **'الاشتراكات'**
  String get settingsSectionSubscriptions;

  /// No description provided for @settingsSectionAds.
  ///
  /// In ar, this message translates to:
  /// **'الإعلانات المكافئة'**
  String get settingsSectionAds;

  /// No description provided for @settingsSectionMedia.
  ///
  /// In ar, this message translates to:
  /// **'الصور والفيديو'**
  String get settingsSectionMedia;

  /// No description provided for @settingsSectionStaff.
  ///
  /// In ar, this message translates to:
  /// **'المشرفون'**
  String get settingsSectionStaff;

  /// No description provided for @appVersionsTitle.
  ///
  /// In ar, this message translates to:
  /// **'إجبار التحديث'**
  String get appVersionsTitle;

  /// No description provided for @appVersionsSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'من يملك نسخة أقدم من «أقل نسخة» يُطلب منه التحديث قبل اللعب.'**
  String get appVersionsSubtitle;

  /// No description provided for @minVersion.
  ///
  /// In ar, this message translates to:
  /// **'أقل نسخة'**
  String get minVersion;

  /// No description provided for @latestVersion.
  ///
  /// In ar, this message translates to:
  /// **'أحدث نسخة'**
  String get latestVersion;

  /// No description provided for @storeUrl.
  ///
  /// In ar, this message translates to:
  /// **'رابط المتجر'**
  String get storeUrl;

  /// No description provided for @textsSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'عدد النصوص: {count}. كل كلمة يعرضها التطبيق من هنا.'**
  String textsSubtitle(int count);

  /// No description provided for @textAdd.
  ///
  /// In ar, this message translates to:
  /// **'إضافة نص'**
  String get textAdd;

  /// No description provided for @textEdit.
  ///
  /// In ar, this message translates to:
  /// **'تعديل نص'**
  String get textEdit;

  /// No description provided for @textKey.
  ///
  /// In ar, this message translates to:
  /// **'مفتاح النص'**
  String get textKey;

  /// No description provided for @textKeyHelp.
  ///
  /// In ar, this message translates to:
  /// **'مثل home.tab.games'**
  String get textKeyHelp;

  /// No description provided for @textKeyInvalid.
  ///
  /// In ar, this message translates to:
  /// **'المفتاح يجب أن يكون مثل section.name بأحرف إنجليزية صغيرة'**
  String get textKeyInvalid;

  /// No description provided for @textValue.
  ///
  /// In ar, this message translates to:
  /// **'النص'**
  String get textValue;

  /// No description provided for @textPlaceholdersHelp.
  ///
  /// In ar, this message translates to:
  /// **'الكلمات بين الأقواس المعقوفة يملؤها التطبيق، فلا تغيّرها'**
  String get textPlaceholdersHelp;

  /// No description provided for @textNote.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظة (اختيارية)'**
  String get textNote;

  /// No description provided for @textDeleteTitle.
  ///
  /// In ar, this message translates to:
  /// **'حذف النص؟'**
  String get textDeleteTitle;

  /// No description provided for @textDeleteBody.
  ///
  /// In ar, this message translates to:
  /// **'سيُحذف النص «{key}». إذا كان التطبيق يستخدمه سيظهر مكانه المفتاح.'**
  String textDeleteBody(String key);

  /// No description provided for @textKeyIs.
  ///
  /// In ar, this message translates to:
  /// **'مفتاح النص: {key}'**
  String textKeyIs(String key);

  /// No description provided for @modesSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'كل نمط يجمع أشكالاً وأنواع نقاط وإضافات ووسائل موجودة.'**
  String get modesSubtitle;

  /// No description provided for @modeCreate.
  ///
  /// In ar, this message translates to:
  /// **'نمط جديد'**
  String get modeCreate;

  /// No description provided for @backToModes.
  ///
  /// In ar, this message translates to:
  /// **'كل الأنماط'**
  String get backToModes;

  /// No description provided for @modeBasics.
  ///
  /// In ar, this message translates to:
  /// **'الأساسيات'**
  String get modeBasics;

  /// No description provided for @modeKeyLabel.
  ///
  /// In ar, this message translates to:
  /// **'المفتاح: {key}'**
  String modeKeyLabel(String key);

  /// No description provided for @delivery.
  ///
  /// In ar, this message translates to:
  /// **'طريقة الطرح'**
  String get delivery;

  /// No description provided for @teamDelivery.
  ///
  /// In ar, this message translates to:
  /// **'طريقة الطرح في وضع الفرق'**
  String get teamDelivery;

  /// No description provided for @deliveryAll.
  ///
  /// In ar, this message translates to:
  /// **'على الجميع'**
  String get deliveryAll;

  /// No description provided for @deliveryBoard.
  ///
  /// In ar, this message translates to:
  /// **'لوحة بالدور'**
  String get deliveryBoard;

  /// No description provided for @deliveryTeamRotation.
  ///
  /// In ar, this message translates to:
  /// **'تناوب الفرق'**
  String get deliveryTeamRotation;

  /// No description provided for @ruleMode.
  ///
  /// In ar, this message translates to:
  /// **'القانون'**
  String get ruleMode;

  /// No description provided for @ruleModeDraw.
  ///
  /// In ar, this message translates to:
  /// **'قرعة لكل سؤال'**
  String get ruleModeDraw;

  /// No description provided for @ruleModeFixed.
  ///
  /// In ar, this message translates to:
  /// **'ثابت'**
  String get ruleModeFixed;

  /// No description provided for @separateBank.
  ///
  /// In ar, this message translates to:
  /// **'بنك أسئلة منفصل'**
  String get separateBank;

  /// No description provided for @separateBankHelp.
  ///
  /// In ar, this message translates to:
  /// **'عند التفعيل يستخدم النمط تصنيفاته الخاصة بدل الشجرة المشتركة'**
  String get separateBankHelp;

  /// No description provided for @creatorOptions.
  ///
  /// In ar, this message translates to:
  /// **'ما يستطيع منشئ الغرفة تغييره'**
  String get creatorOptions;

  /// No description provided for @optCategories.
  ///
  /// In ar, this message translates to:
  /// **'التصنيفات'**
  String get optCategories;

  /// No description provided for @optQuestionTime.
  ///
  /// In ar, this message translates to:
  /// **'وقت السؤال'**
  String get optQuestionTime;

  /// No description provided for @optRounds.
  ///
  /// In ar, this message translates to:
  /// **'عدد الجولات'**
  String get optRounds;

  /// No description provided for @optCategoryCount.
  ///
  /// In ar, this message translates to:
  /// **'عدد الفئات'**
  String get optCategoryCount;

  /// No description provided for @optMaxPlayers.
  ///
  /// In ar, this message translates to:
  /// **'عدد المشاركين'**
  String get optMaxPlayers;

  /// No description provided for @optLifelines.
  ///
  /// In ar, this message translates to:
  /// **'وسائل المساعدة'**
  String get optLifelines;

  /// No description provided for @optPrivate.
  ///
  /// In ar, this message translates to:
  /// **'غرفة خاصة'**
  String get optPrivate;

  /// No description provided for @optTeams.
  ///
  /// In ar, this message translates to:
  /// **'وضع الفرق'**
  String get optTeams;

  /// No description provided for @optFormat.
  ///
  /// In ar, this message translates to:
  /// **'شكل واحد للأسئلة (يختاره المنشئ لكل الجولات)'**
  String get optFormat;

  /// No description provided for @modeParams.
  ///
  /// In ar, this message translates to:
  /// **'خيارات النمط'**
  String get modeParams;

  /// No description provided for @modeComponents.
  ///
  /// In ar, this message translates to:
  /// **'مكوّنات النمط'**
  String get modeComponents;

  /// No description provided for @modeComponentsHelp.
  ///
  /// In ar, this message translates to:
  /// **'الوزن = فرصة المكوّن في القرعة مقارنة بغيره'**
  String get modeComponentsHelp;

  /// No description provided for @weight.
  ///
  /// In ar, this message translates to:
  /// **'الوزن'**
  String get weight;

  /// No description provided for @kindFormats.
  ///
  /// In ar, this message translates to:
  /// **'الأشكال'**
  String get kindFormats;

  /// No description provided for @kindScoring.
  ///
  /// In ar, this message translates to:
  /// **'أنواع النقاط'**
  String get kindScoring;

  /// No description provided for @kindAddons.
  ///
  /// In ar, this message translates to:
  /// **'الإضافات'**
  String get kindAddons;

  /// No description provided for @kindLifelines.
  ///
  /// In ar, this message translates to:
  /// **'الوسائل'**
  String get kindLifelines;

  /// No description provided for @boardLevels.
  ///
  /// In ar, this message translates to:
  /// **'مستويات لوحة الفئات'**
  String get boardLevels;

  /// No description provided for @boardLevelsHelp.
  ///
  /// In ar, this message translates to:
  /// **'عدد ما يراه كل مستوى حساب يُضبط في قسم المستويات'**
  String get boardLevelsHelp;

  /// No description provided for @levelN.
  ///
  /// In ar, this message translates to:
  /// **'المستوى {level}'**
  String levelN(int level);

  /// No description provided for @points.
  ///
  /// In ar, this message translates to:
  /// **'النقاط'**
  String get points;

  /// No description provided for @levelAdd.
  ///
  /// In ar, this message translates to:
  /// **'إضافة مستوى'**
  String get levelAdd;

  /// No description provided for @levelDeleteTitle.
  ///
  /// In ar, this message translates to:
  /// **'حذف المستوى؟'**
  String get levelDeleteTitle;

  /// No description provided for @levelDeleteBody.
  ///
  /// In ar, this message translates to:
  /// **'سيُحذف المستوى {level} من لوحة الفئات.'**
  String levelDeleteBody(int level);

  /// No description provided for @compatibility.
  ///
  /// In ar, this message translates to:
  /// **'التوافق'**
  String get compatibility;

  /// No description provided for @formatsSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'أشكال الأسئلة ونقاطها الأساسية. الشكل الموقوف لا يدخل القرعة.'**
  String get formatsSubtitle;

  /// No description provided for @scoringSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'طريقة توزيع النقاط على من أجاب صحيحاً.'**
  String get scoringSubtitle;

  /// No description provided for @addonsSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'إضافات تدخل القرعة فوق الشكل. فرصة القرعة من 0 إلى 1.'**
  String get addonsSubtitle;

  /// No description provided for @drawChance.
  ///
  /// In ar, this message translates to:
  /// **'فرصة القرعة'**
  String get drawChance;

  /// No description provided for @compatibilitySubtitle.
  ///
  /// In ar, this message translates to:
  /// **'أي نوع نقاط وأي إضافة يصلح مع كل شكل. مرّر المؤشر على المربع لقراءة الملاحظة.'**
  String get compatibilitySubtitle;

  /// No description provided for @lifelinesSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'اسم كل وسيلة ووصفها ومرات استخدامها وأرقامها والأشكال التي تعمل معها.'**
  String get lifelinesSubtitle;

  /// No description provided for @usesPerMatch.
  ///
  /// In ar, this message translates to:
  /// **'مرات الاستخدام في المباراة'**
  String get usesPerMatch;

  /// No description provided for @affectsOthers.
  ///
  /// In ar, this message translates to:
  /// **'تؤثر على لاعبين آخرين'**
  String get affectsOthers;

  /// No description provided for @worksWithFormats.
  ///
  /// In ar, this message translates to:
  /// **'تعمل مع'**
  String get worksWithFormats;

  /// No description provided for @transitionsSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'الحركات بين الشاشات. نصوصها في قسم النصوص بالمفتاح المكتوب.'**
  String get transitionsSubtitle;

  /// No description provided for @durationMs.
  ///
  /// In ar, this message translates to:
  /// **'المدة (ملّي ثانية)'**
  String get durationMs;

  /// No description provided for @animation.
  ///
  /// In ar, this message translates to:
  /// **'الحركة'**
  String get animation;

  /// No description provided for @sound.
  ///
  /// In ar, this message translates to:
  /// **'الصوت'**
  String get sound;

  /// No description provided for @tiersSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'اضغط على أي قيمة لتعديلها. الميزة الجديدة تظهر في كل المستويات بقيمتها الافتراضية.'**
  String get tiersSubtitle;

  /// No description provided for @feature.
  ///
  /// In ar, this message translates to:
  /// **'الميزة'**
  String get feature;

  /// No description provided for @featureAdd.
  ///
  /// In ar, this message translates to:
  /// **'ميزة جديدة'**
  String get featureAdd;

  /// No description provided for @featureKeyHelp.
  ///
  /// In ar, this message translates to:
  /// **'مثل max_teams، ويقرؤه التطبيق'**
  String get featureKeyHelp;

  /// No description provided for @tierAdd.
  ///
  /// In ar, this message translates to:
  /// **'مستوى جديد'**
  String get tierAdd;

  /// No description provided for @tierEdit.
  ///
  /// In ar, this message translates to:
  /// **'تعديل المستوى'**
  String get tierEdit;

  /// No description provided for @tierRank.
  ///
  /// In ar, this message translates to:
  /// **'الأولوية'**
  String get tierRank;

  /// No description provided for @tierRankHelp.
  ///
  /// In ar, this message translates to:
  /// **'الأعلى يغلب إذا كان لدى اللاعب أكثر من منحة'**
  String get tierRankHelp;

  /// No description provided for @defaultValue.
  ///
  /// In ar, this message translates to:
  /// **'{value} (افتراضي)'**
  String defaultValue(String value);

  /// No description provided for @defaultValueLabel.
  ///
  /// In ar, this message translates to:
  /// **'القيمة الافتراضية'**
  String get defaultValueLabel;

  /// No description provided for @typeNumber.
  ///
  /// In ar, this message translates to:
  /// **'رقم'**
  String get typeNumber;

  /// No description provided for @typeYesNo.
  ///
  /// In ar, this message translates to:
  /// **'نعم / لا'**
  String get typeYesNo;

  /// No description provided for @productsSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'السعر الفعلي يُضبط في Google Play وApp Store. هنا رقم المنتج والسعر المشطوب والخصم والشارة.'**
  String get productsSubtitle;

  /// No description provided for @productsEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد خطط بعد. تُربط بالمتجر في خطوة الاشتراكات.'**
  String get productsEmpty;

  /// No description provided for @productAdd.
  ///
  /// In ar, this message translates to:
  /// **'خطة جديدة'**
  String get productAdd;

  /// No description provided for @productEdit.
  ///
  /// In ar, this message translates to:
  /// **'تعديل الخطة'**
  String get productEdit;

  /// No description provided for @tier.
  ///
  /// In ar, this message translates to:
  /// **'المستوى'**
  String get tier;

  /// No description provided for @store.
  ///
  /// In ar, this message translates to:
  /// **'المتجر'**
  String get store;

  /// No description provided for @storeGoogle.
  ///
  /// In ar, this message translates to:
  /// **'Google Play'**
  String get storeGoogle;

  /// No description provided for @storeApple.
  ///
  /// In ar, this message translates to:
  /// **'App Store'**
  String get storeApple;

  /// No description provided for @plan.
  ///
  /// In ar, this message translates to:
  /// **'الخطة'**
  String get plan;

  /// No description provided for @planHelp.
  ///
  /// In ar, this message translates to:
  /// **'daily أو monthly أو yearly'**
  String get planHelp;

  /// No description provided for @productId.
  ///
  /// In ar, this message translates to:
  /// **'رقم المنتج في المتجر'**
  String get productId;

  /// No description provided for @durationDays.
  ///
  /// In ar, this message translates to:
  /// **'المدة بالأيام'**
  String get durationDays;

  /// No description provided for @durationDaysHelp.
  ///
  /// In ar, this message translates to:
  /// **'اتركها فارغة للاشتراك المتجدد'**
  String get durationDaysHelp;

  /// No description provided for @strikePrice.
  ///
  /// In ar, this message translates to:
  /// **'السعر المشطوب ({currency})'**
  String strikePrice(String currency);

  /// No description provided for @discountPct.
  ///
  /// In ar, this message translates to:
  /// **'نسبة الخصم %'**
  String get discountPct;

  /// No description provided for @badgeTextKey.
  ///
  /// In ar, this message translates to:
  /// **'مفتاح نص الشارة'**
  String get badgeTextKey;

  /// No description provided for @badgeTextKeyHelp.
  ///
  /// In ar, this message translates to:
  /// **'مثل upgrade.badge.best_value، ونصه في قسم النصوص'**
  String get badgeTextKeyHelp;

  /// No description provided for @renewing.
  ///
  /// In ar, this message translates to:
  /// **'متجدد'**
  String get renewing;

  /// No description provided for @grantsSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'امنح أي حساب أي مستوى بدون دفع، لمدة أو دائماً، واسحبه متى شئت.'**
  String get grantsSubtitle;

  /// No description provided for @recentGrants.
  ///
  /// In ar, this message translates to:
  /// **'آخر المنح'**
  String get recentGrants;

  /// No description provided for @userGrants.
  ///
  /// In ar, this message translates to:
  /// **'منح هذا الحساب'**
  String get userGrants;

  /// No description provided for @noGrants.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد منح'**
  String get noGrants;

  /// No description provided for @grant.
  ///
  /// In ar, this message translates to:
  /// **'منح'**
  String get grant;

  /// No description provided for @grantTitle.
  ///
  /// In ar, this message translates to:
  /// **'منح مستوى لـ {user}'**
  String grantTitle(String user);

  /// No description provided for @days.
  ///
  /// In ar, this message translates to:
  /// **'عدد الأيام'**
  String get days;

  /// No description provided for @daysForeverHelp.
  ///
  /// In ar, this message translates to:
  /// **'اتركه فارغاً للمنح الدائم'**
  String get daysForeverHelp;

  /// No description provided for @forever.
  ///
  /// In ar, this message translates to:
  /// **'دائم'**
  String get forever;

  /// No description provided for @grantLine.
  ///
  /// In ar, this message translates to:
  /// **'{source} · من {from} إلى {to} {revoked}'**
  String grantLine(String source, String from, String to, String revoked);

  /// No description provided for @revokedOn.
  ///
  /// In ar, this message translates to:
  /// **'· سُحب في {date}'**
  String revokedOn(String date);

  /// No description provided for @sourcePurchase.
  ///
  /// In ar, this message translates to:
  /// **'شراء'**
  String get sourcePurchase;

  /// No description provided for @sourceAdmin.
  ///
  /// In ar, this message translates to:
  /// **'منح يدوي'**
  String get sourceAdmin;

  /// No description provided for @sourceTrial.
  ///
  /// In ar, this message translates to:
  /// **'تجربة'**
  String get sourceTrial;

  /// No description provided for @revoke.
  ///
  /// In ar, this message translates to:
  /// **'سحب'**
  String get revoke;

  /// No description provided for @revokeTitle.
  ///
  /// In ar, this message translates to:
  /// **'سحب المنحة؟'**
  String get revokeTitle;

  /// No description provided for @revokeBody.
  ///
  /// In ar, this message translates to:
  /// **'يرجع اللاعب لمستواه السابق فوراً.'**
  String get revokeBody;

  /// No description provided for @rolesSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'أنشئ دوراً واختر صلاحياته، ثم أعطه لأي حساب من قسم المشرفين.'**
  String get rolesSubtitle;

  /// No description provided for @rolesEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد أدوار بعد'**
  String get rolesEmpty;

  /// No description provided for @roleAdd.
  ///
  /// In ar, this message translates to:
  /// **'دور جديد'**
  String get roleAdd;

  /// No description provided for @roleEdit.
  ///
  /// In ar, this message translates to:
  /// **'تعديل الدور'**
  String get roleEdit;

  /// No description provided for @role.
  ///
  /// In ar, this message translates to:
  /// **'الدور'**
  String get role;

  /// No description provided for @permissions.
  ///
  /// In ar, this message translates to:
  /// **'الصلاحيات'**
  String get permissions;

  /// No description provided for @permissionsCount.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, =0{بدون صلاحيات} =1{صلاحية واحدة} =2{صلاحيتان} few{{count} صلاحيات} other{{count} صلاحية}}'**
  String permissionsCount(int count);

  /// No description provided for @ownerDefaultPermission.
  ///
  /// In ar, this message translates to:
  /// **'للمالك افتراضياً، أعطها بحذر'**
  String get ownerDefaultPermission;

  /// No description provided for @showBadge.
  ///
  /// In ar, this message translates to:
  /// **'تظهر شارة بجانب اسمه في الدردشة'**
  String get showBadge;

  /// No description provided for @roleDeleteTitle.
  ///
  /// In ar, this message translates to:
  /// **'حذف الدور؟'**
  String get roleDeleteTitle;

  /// No description provided for @roleDeleteBody.
  ///
  /// In ar, this message translates to:
  /// **'سيُحذف الدور «{role}» ويفقد كل من يحمله صلاحياته.'**
  String roleDeleteBody(String role);

  /// No description provided for @membersSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'من يحمل كل دور. السحب يوقف الصلاحيات فوراً ويبقى في السجل.'**
  String get membersSubtitle;

  /// No description provided for @membersEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد مشرفون بعد'**
  String get membersEmpty;

  /// No description provided for @createRoleFirst.
  ///
  /// In ar, this message translates to:
  /// **'أنشئ دوراً أولاً من قسم الأدوار.'**
  String get createRoleFirst;

  /// No description provided for @memberAdd.
  ///
  /// In ar, this message translates to:
  /// **'تعيين مشرف'**
  String get memberAdd;

  /// No description provided for @assign.
  ///
  /// In ar, this message translates to:
  /// **'تعيين'**
  String get assign;

  /// No description provided for @memberRevokeTitle.
  ///
  /// In ar, this message translates to:
  /// **'سحب الدور؟'**
  String get memberRevokeTitle;

  /// No description provided for @memberRevokeBody.
  ///
  /// In ar, this message translates to:
  /// **'سيفقد {user} دور «{role}».'**
  String memberRevokeBody(String user, String role);

  /// No description provided for @ownersTitle.
  ///
  /// In ar, this message translates to:
  /// **'الملّاك'**
  String get ownersTitle;

  /// No description provided for @ownerAdd.
  ///
  /// In ar, this message translates to:
  /// **'إضافة مالك'**
  String get ownerAdd;

  /// No description provided for @ownerAddConfirm.
  ///
  /// In ar, this message translates to:
  /// **'سيحصل {user} على كل الصلاحيات، ومنها إضافة الملّاك وحذفهم. متأكد؟'**
  String ownerAddConfirm(String user);

  /// No description provided for @ownerRemove.
  ///
  /// In ar, this message translates to:
  /// **'إزالة مالك'**
  String get ownerRemove;

  /// No description provided for @ownerRemoveConfirm.
  ///
  /// In ar, this message translates to:
  /// **'سيفقد {user} صلاحيات المالك. لا يمكن إزالة آخر مالك.'**
  String ownerRemoveConfirm(String user);

  /// No description provided for @auditSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'آخر {count} إجراء. افتح أي سطر لترى ما تغيّر.'**
  String auditSubtitle(int count);

  /// No description provided for @auditEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد إجراءات مسجّلة'**
  String get auditEmpty;

  /// No description provided for @filterByTable.
  ///
  /// In ar, this message translates to:
  /// **'تصفية باسم الجدول'**
  String get filterByTable;

  /// No description provided for @actionInsert.
  ///
  /// In ar, this message translates to:
  /// **'إضافة'**
  String get actionInsert;

  /// No description provided for @actionUpdate.
  ///
  /// In ar, this message translates to:
  /// **'تعديل'**
  String get actionUpdate;

  /// No description provided for @actionDelete.
  ///
  /// In ar, this message translates to:
  /// **'حذف'**
  String get actionDelete;

  /// No description provided for @actionRevert.
  ///
  /// In ar, this message translates to:
  /// **'تراجع'**
  String get actionRevert;

  /// No description provided for @revert.
  ///
  /// In ar, this message translates to:
  /// **'تراجع'**
  String get revert;

  /// No description provided for @revertTitle.
  ///
  /// In ar, this message translates to:
  /// **'التراجع عن هذا الإجراء؟'**
  String get revertTitle;

  /// No description provided for @revertBody.
  ///
  /// In ar, this message translates to:
  /// **'يرجع الصف لقيمته قبل الإجراء، ويُسجّل التراجع نفسه.'**
  String get revertBody;

  /// No description provided for @revertedBy.
  ///
  /// In ar, this message translates to:
  /// **'تراجع عنه {user}'**
  String revertedBy(String user);

  /// No description provided for @noChanges.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد تغييرات ظاهرة'**
  String get noChanges;

  /// No description provided for @groupBank.
  ///
  /// In ar, this message translates to:
  /// **'بنك الأسئلة'**
  String get groupBank;

  /// No description provided for @sectionQuestions.
  ///
  /// In ar, this message translates to:
  /// **'الأسئلة'**
  String get sectionQuestions;

  /// No description provided for @sectionBank.
  ///
  /// In ar, this message translates to:
  /// **'التصنيفات والفئات'**
  String get sectionBank;

  /// No description provided for @all.
  ///
  /// In ar, this message translates to:
  /// **'الكل'**
  String get all;

  /// No description provided for @more.
  ///
  /// In ar, this message translates to:
  /// **'المزيد'**
  String get more;

  /// No description provided for @rename.
  ///
  /// In ar, this message translates to:
  /// **'إعادة التسمية'**
  String get rename;

  /// No description provided for @moveUp.
  ///
  /// In ar, this message translates to:
  /// **'تحريك للأعلى'**
  String get moveUp;

  /// No description provided for @moveDown.
  ///
  /// In ar, this message translates to:
  /// **'تحريك للأسفل'**
  String get moveDown;

  /// No description provided for @group.
  ///
  /// In ar, this message translates to:
  /// **'التصنيف'**
  String get group;

  /// No description provided for @category.
  ///
  /// In ar, this message translates to:
  /// **'الفئة'**
  String get category;

  /// No description provided for @format.
  ///
  /// In ar, this message translates to:
  /// **'الشكل'**
  String get format;

  /// No description provided for @level.
  ///
  /// In ar, this message translates to:
  /// **'المستوى'**
  String get level;

  /// No description provided for @levelHelp.
  ///
  /// In ar, this message translates to:
  /// **'يحدد خانته في لوحة الفئات'**
  String get levelHelp;

  /// No description provided for @bankSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'التصنيفات وفئاتها. الموقوف لا يظهر في اللعب، والفئة التي فيها أسئلة لا تُحذف.'**
  String get bankSubtitle;

  /// No description provided for @bankTree.
  ///
  /// In ar, this message translates to:
  /// **'الشجرة'**
  String get bankTree;

  /// No description provided for @bankShared.
  ///
  /// In ar, this message translates to:
  /// **'المشتركة بين الأنماط'**
  String get bankShared;

  /// No description provided for @bankEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد تصنيفات في هذه الشجرة'**
  String get bankEmpty;

  /// No description provided for @groupAdd.
  ///
  /// In ar, this message translates to:
  /// **'تصنيف جديد'**
  String get groupAdd;

  /// No description provided for @groupEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد فئات. أضف فئة من قائمة التصنيف.'**
  String get groupEmpty;

  /// No description provided for @groupSummary.
  ///
  /// In ar, this message translates to:
  /// **'{categories} فئة · {questions} سؤال'**
  String groupSummary(int categories, int questions);

  /// No description provided for @groupNotEmpty.
  ///
  /// In ar, this message translates to:
  /// **'انقل فئات هذا التصنيف أو احذفها أولاً'**
  String get groupNotEmpty;

  /// No description provided for @groupDeleteTitle.
  ///
  /// In ar, this message translates to:
  /// **'حذف التصنيف؟'**
  String get groupDeleteTitle;

  /// No description provided for @groupDeleteBody.
  ///
  /// In ar, this message translates to:
  /// **'سيُحذف التصنيف «{name}».'**
  String groupDeleteBody(String name);

  /// No description provided for @categoryAdd.
  ///
  /// In ar, this message translates to:
  /// **'فئة جديدة'**
  String get categoryAdd;

  /// No description provided for @categoryMove.
  ///
  /// In ar, this message translates to:
  /// **'نقل إلى تصنيف آخر'**
  String get categoryMove;

  /// No description provided for @categoryCopy.
  ///
  /// In ar, this message translates to:
  /// **'نسخ مع أسئلتها'**
  String get categoryCopy;

  /// No description provided for @categoryCounts.
  ///
  /// In ar, this message translates to:
  /// **'معتمد {approved} · بانتظار المراجعة {pending}'**
  String categoryCounts(int approved, int pending);

  /// No description provided for @categoryNotEmpty.
  ///
  /// In ar, this message translates to:
  /// **'في هذه الفئة {count} سؤال. انقلها أو أوقف الفئة بدل حذفها.'**
  String categoryNotEmpty(int count);

  /// No description provided for @categoryDeleteTitle.
  ///
  /// In ar, this message translates to:
  /// **'حذف الفئة؟'**
  String get categoryDeleteTitle;

  /// No description provided for @categoryDeleteBody.
  ///
  /// In ar, this message translates to:
  /// **'ستُحذف الفئة «{name}».'**
  String categoryDeleteBody(String name);

  /// No description provided for @questionsSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'اكتب الأسئلة وراجعها. السؤال لا يظهر في اللعب حتى يُعتمد.'**
  String get questionsSubtitle;

  /// No description provided for @questionsEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد أسئلة بهذه التصفية'**
  String get questionsEmpty;

  /// No description provided for @questionAdd.
  ///
  /// In ar, this message translates to:
  /// **'سؤال جديد'**
  String get questionAdd;

  /// No description provided for @searchQuestions.
  ///
  /// In ar, this message translates to:
  /// **'بحث في نص السؤال'**
  String get searchQuestions;

  /// No description provided for @statusPending.
  ///
  /// In ar, this message translates to:
  /// **'بانتظار المراجعة'**
  String get statusPending;

  /// No description provided for @statusApproved.
  ///
  /// In ar, this message translates to:
  /// **'معتمد'**
  String get statusApproved;

  /// No description provided for @statusRejected.
  ///
  /// In ar, this message translates to:
  /// **'مرفوض'**
  String get statusRejected;

  /// No description provided for @statusDisabled.
  ///
  /// In ar, this message translates to:
  /// **'موقوف'**
  String get statusDisabled;

  /// No description provided for @approve.
  ///
  /// In ar, this message translates to:
  /// **'اعتماد'**
  String get approve;

  /// No description provided for @reject.
  ///
  /// In ar, this message translates to:
  /// **'رفض'**
  String get reject;

  /// No description provided for @disable.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف'**
  String get disable;

  /// No description provided for @hasMedia.
  ///
  /// In ar, this message translates to:
  /// **'فيه وسائط'**
  String get hasMedia;

  /// No description provided for @needsMedia.
  ///
  /// In ar, this message translates to:
  /// **'يحتاج صورة'**
  String get needsMedia;

  /// No description provided for @previousPage.
  ///
  /// In ar, this message translates to:
  /// **'الصفحة السابقة'**
  String get previousPage;

  /// No description provided for @nextPage.
  ///
  /// In ar, this message translates to:
  /// **'الصفحة التالية'**
  String get nextPage;

  /// No description provided for @pageN.
  ///
  /// In ar, this message translates to:
  /// **'صفحة {n}'**
  String pageN(int n);

  /// No description provided for @backToQuestions.
  ///
  /// In ar, this message translates to:
  /// **'كل الأسئلة'**
  String get backToQuestions;

  /// No description provided for @questionLocked.
  ///
  /// In ar, this message translates to:
  /// **'هذا السؤال تمت مراجعته، ولا يعدّله إلا المراجع.'**
  String get questionLocked;

  /// No description provided for @questionSection.
  ///
  /// In ar, this message translates to:
  /// **'السؤال'**
  String get questionSection;

  /// No description provided for @prompt.
  ///
  /// In ar, this message translates to:
  /// **'نص السؤال'**
  String get prompt;

  /// No description provided for @answersSection.
  ///
  /// In ar, this message translates to:
  /// **'الأجوبة'**
  String get answersSection;

  /// No description provided for @answersHelpTopTen.
  ///
  /// In ar, this message translates to:
  /// **'رتّبها من الأشهر (#1) إلى الأندر. الصيغ المقبولة تُفصل بفاصلة.'**
  String get answersHelpTopTen;

  /// No description provided for @answersHelpOrder.
  ///
  /// In ar, this message translates to:
  /// **'اكتب العناصر بالترتيب الصحيح، والتطبيق يخلطها للاعبين.'**
  String get answersHelpOrder;

  /// No description provided for @answersHelpMcq.
  ///
  /// In ar, this message translates to:
  /// **'اختر الخيار الصحيح بالدائرة.'**
  String get answersHelpMcq;

  /// No description provided for @answersHelpTyped.
  ///
  /// In ar, this message translates to:
  /// **'الجواب الصحيح، وصيغ أخرى مقبولة. الأخطاء الإملائية البسيطة تُقبل تلقائياً.'**
  String get answersHelpTyped;

  /// No description provided for @answersHelpBluff.
  ///
  /// In ar, this message translates to:
  /// **'جواب صحيح غريب حتى تنجح الأجوبة المزيفة، وصيغه الأخرى.'**
  String get answersHelpBluff;

  /// No description provided for @answer.
  ///
  /// In ar, this message translates to:
  /// **'الجواب'**
  String get answer;

  /// No description provided for @optionN.
  ///
  /// In ar, this message translates to:
  /// **'الخيار {n}'**
  String optionN(int n);

  /// No description provided for @aliases.
  ///
  /// In ar, this message translates to:
  /// **'صيغ أخرى مقبولة'**
  String get aliases;

  /// No description provided for @aliasesHelp.
  ///
  /// In ar, this message translates to:
  /// **'افصل بينها بفاصلة'**
  String get aliasesHelp;

  /// No description provided for @addItem.
  ///
  /// In ar, this message translates to:
  /// **'إضافة عنصر'**
  String get addItem;

  /// No description provided for @modesSection.
  ///
  /// In ar, this message translates to:
  /// **'الأنماط التي يظهر فيها'**
  String get modesSection;

  /// No description provided for @noModeForFormat.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد نمط يقبل هذا الشكل. فعّله من قسم الأنماط.'**
  String get noModeForFormat;

  /// No description provided for @mediaSection.
  ///
  /// In ar, this message translates to:
  /// **'الصورة أو الفيديو أو الرموز'**
  String get mediaSection;

  /// No description provided for @noMedia.
  ///
  /// In ar, this message translates to:
  /// **'بدون وسائط'**
  String get noMedia;

  /// No description provided for @mediaImage.
  ///
  /// In ar, this message translates to:
  /// **'صورة السؤال'**
  String get mediaImage;

  /// No description provided for @mediaRemove.
  ///
  /// In ar, this message translates to:
  /// **'إزالة من السؤال'**
  String get mediaRemove;

  /// No description provided for @uploadImage.
  ///
  /// In ar, this message translates to:
  /// **'رفع صورة'**
  String get uploadImage;

  /// No description provided for @uploadVideo.
  ///
  /// In ar, this message translates to:
  /// **'رفع فيديو'**
  String get uploadVideo;

  /// No description provided for @emojiContent.
  ///
  /// In ar, this message translates to:
  /// **'رموز (إيموجي)'**
  String get emojiContent;

  /// No description provided for @useEmoji.
  ///
  /// In ar, this message translates to:
  /// **'استخدم الرموز'**
  String get useEmoji;

  /// No description provided for @noUploadPermission.
  ///
  /// In ar, this message translates to:
  /// **'رفع الصور والفيديو يحتاج صلاحية الوسائط.'**
  String get noUploadPermission;

  /// No description provided for @mediaNote.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظة بالصورة المطلوبة'**
  String get mediaNote;

  /// No description provided for @mediaNoteHelp.
  ///
  /// In ar, this message translates to:
  /// **'إذا كان السؤال يحتاج صورة لم تُرفع بعد'**
  String get mediaNoteHelp;

  /// No description provided for @videoSeconds.
  ///
  /// In ar, this message translates to:
  /// **'فيديو {seconds} ثانية'**
  String videoSeconds(String seconds);

  /// No description provided for @mediaTooBig.
  ///
  /// In ar, this message translates to:
  /// **'حجم الملف {size} ميغابايت، والحد {max} ميغابايت.'**
  String mediaTooBig(String size, String max);

  /// No description provided for @mediaTooLong.
  ///
  /// In ar, this message translates to:
  /// **'مدة الفيديو {seconds} ثانية، والحد {max} ثانية. قصّه ثم ارفعه.'**
  String mediaTooLong(String seconds, String max);

  /// No description provided for @mediaUnreadable.
  ///
  /// In ar, this message translates to:
  /// **'تعذّرت قراءة الملف'**
  String get mediaUnreadable;

  /// No description provided for @questionDeleteTitle.
  ///
  /// In ar, this message translates to:
  /// **'حذف السؤال؟'**
  String get questionDeleteTitle;

  /// No description provided for @questionDeleteBody.
  ///
  /// In ar, this message translates to:
  /// **'سيُحذف السؤال وأجوبته نهائياً.'**
  String get questionDeleteBody;

  /// No description provided for @reasonAnswersCount.
  ///
  /// In ar, this message translates to:
  /// **'عدد الأجوبة غير صحيح: المطلوب من {min} إلى {max}.'**
  String reasonAnswersCount(int min, int max);

  /// No description provided for @reasonEmptyText.
  ///
  /// In ar, this message translates to:
  /// **'يوجد جواب فارغ.'**
  String get reasonEmptyText;

  /// No description provided for @reasonOneCorrect.
  ///
  /// In ar, this message translates to:
  /// **'اختر خياراً صحيحاً واحداً.'**
  String get reasonOneCorrect;

  /// No description provided for @reasonNoModes.
  ///
  /// In ar, this message translates to:
  /// **'اختر نمطاً واحداً على الأقل.'**
  String get reasonNoModes;

  /// No description provided for @reasonModeFormat.
  ///
  /// In ar, this message translates to:
  /// **'أحد الأنماط المختارة لا يقبل هذا الشكل.'**
  String get reasonModeFormat;

  /// No description provided for @reasonUnknownFormat.
  ///
  /// In ar, this message translates to:
  /// **'شكل غير معروف.'**
  String get reasonUnknownFormat;

  /// No description provided for @reasonNoPrompt.
  ///
  /// In ar, this message translates to:
  /// **'اكتب نص السؤال.'**
  String get reasonNoPrompt;

  /// No description provided for @reasonNoCategory.
  ///
  /// In ar, this message translates to:
  /// **'اختر الفئة.'**
  String get reasonNoCategory;

  /// No description provided for @reasonBadLevel.
  ///
  /// In ar, this message translates to:
  /// **'المستوى رقم 1 أو أكثر.'**
  String get reasonBadLevel;

  /// No description provided for @tryAnswerSection.
  ///
  /// In ar, this message translates to:
  /// **'جرّب جواباً'**
  String get tryAnswerSection;

  /// No description provided for @tryAnswerHelp.
  ///
  /// In ar, this message translates to:
  /// **'اكتب جواباً كما قد يكتبه لاعب، وشاهد هل يقبله الخادم. نسبة الأخطاء المقبولة في الإعدادات ← الإجابات.'**
  String get tryAnswerHelp;

  /// No description provided for @tryAnswerSaveFirst.
  ///
  /// In ar, this message translates to:
  /// **'احفظ السؤال أولاً ثم جرّب الأجوبة.'**
  String get tryAnswerSaveFirst;

  /// No description provided for @tryAnswerInput.
  ///
  /// In ar, this message translates to:
  /// **'جواب اللاعب'**
  String get tryAnswerInput;

  /// No description provided for @tryAnswer.
  ///
  /// In ar, this message translates to:
  /// **'جرّب'**
  String get tryAnswer;

  /// No description provided for @tryAnswerAccepted.
  ///
  /// In ar, this message translates to:
  /// **'مقبول: يطابق «{answer}» بعدد أخطاء {distance}.'**
  String tryAnswerAccepted(String answer, int distance);

  /// No description provided for @tryAnswerRejected.
  ///
  /// In ar, this message translates to:
  /// **'مرفوض: أقرب جواب «{answer}» بعدد أخطاء {distance}، والمسموح {allowed}.'**
  String tryAnswerRejected(String answer, int distance, int allowed);

  /// No description provided for @tryAnswerNoMatch.
  ///
  /// In ar, this message translates to:
  /// **'مرفوض: لا يشبه أي جواب.'**
  String get tryAnswerNoMatch;

  /// No description provided for @sectionAvatars.
  ///
  /// In ar, this message translates to:
  /// **'الصور الجاهزة'**
  String get sectionAvatars;

  /// No description provided for @avatarsSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'صور يختار منها اللاعبون في «حسابي»، ومنهم الزوار. الموقوفة لا تظهر لهم.'**
  String get avatarsSubtitle;

  /// No description provided for @avatarsEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد صور بعد'**
  String get avatarsEmpty;

  /// No description provided for @avatarAdd.
  ///
  /// In ar, this message translates to:
  /// **'إضافة صورة'**
  String get avatarAdd;

  /// No description provided for @avatarDeleteTitle.
  ///
  /// In ar, this message translates to:
  /// **'حذف الصورة؟'**
  String get avatarDeleteTitle;

  /// No description provided for @avatarDeleteBody.
  ///
  /// In ar, this message translates to:
  /// **'من يستخدم هذه الصورة سيظهر بدون صورة حتى يختار غيرها.'**
  String get avatarDeleteBody;

  /// No description provided for @categoryTier.
  ///
  /// In ar, this message translates to:
  /// **'من يستطيع اختيارها'**
  String get categoryTier;

  /// No description provided for @categoryTierHelp.
  ///
  /// In ar, this message translates to:
  /// **'الفئة المحجوزة تظهر للجميع في صفحة الانتظار، لكنها مقفلة لمن هو أقل من المستوى المختار.'**
  String get categoryTierHelp;

  /// No description provided for @everyone.
  ///
  /// In ar, this message translates to:
  /// **'الجميع'**
  String get everyone;

  /// No description provided for @tierAndAbove.
  ///
  /// In ar, this message translates to:
  /// **'{tier} فأعلى'**
  String tierAndAbove(String tier);

  /// No description provided for @categoryTierOnly.
  ///
  /// In ar, this message translates to:
  /// **'{tier} فقط'**
  String categoryTierOnly(String tier);

  /// No description provided for @groupChat.
  ///
  /// In ar, this message translates to:
  /// **'الدردشة'**
  String get groupChat;

  /// No description provided for @sectionChatPresets.
  ///
  /// In ar, this message translates to:
  /// **'عبارات الغرف'**
  String get sectionChatPresets;

  /// No description provided for @chatPresetsSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'العبارات الجاهزة التي يرسلها اللاعبون داخل الغرفة. الحصرية تظهر مقفلة لمن لا يملك ميزة «دردشة حصرية» في فئته.'**
  String get chatPresetsSubtitle;

  /// No description provided for @presetAdd.
  ///
  /// In ar, this message translates to:
  /// **'عبارة جديدة'**
  String get presetAdd;

  /// No description provided for @presetEdit.
  ///
  /// In ar, this message translates to:
  /// **'تعديل العبارة'**
  String get presetEdit;

  /// No description provided for @presetText.
  ///
  /// In ar, this message translates to:
  /// **'نص العبارة'**
  String get presetText;

  /// No description provided for @presetExclusive.
  ///
  /// In ar, this message translates to:
  /// **'حصرية'**
  String get presetExclusive;

  /// No description provided for @presetExclusiveHelp.
  ///
  /// In ar, this message translates to:
  /// **'متاحة فقط للفئات التي فيها ميزة الدردشة الحصرية'**
  String get presetExclusiveHelp;

  /// No description provided for @presetDeleteTitle.
  ///
  /// In ar, this message translates to:
  /// **'حذف العبارة؟'**
  String get presetDeleteTitle;

  /// No description provided for @sectionBannedWords.
  ///
  /// In ar, this message translates to:
  /// **'الكلمات الممنوعة'**
  String get sectionBannedWords;

  /// No description provided for @bannedWordsSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'تُفحص رسائل الدردشة العامة. «رفض» يمنع الرسالة، و«إخفاء» يستبدل الكلمة بنجوم. المطابقة تتجاهل الهمزات والتشكيل و«ال».'**
  String get bannedWordsSubtitle;

  /// No description provided for @word.
  ///
  /// In ar, this message translates to:
  /// **'الكلمة'**
  String get word;

  /// No description provided for @add.
  ///
  /// In ar, this message translates to:
  /// **'إضافة'**
  String get add;

  /// No description provided for @wordActionReject.
  ///
  /// In ar, this message translates to:
  /// **'رفض'**
  String get wordActionReject;

  /// No description provided for @wordActionMask.
  ///
  /// In ar, this message translates to:
  /// **'إخفاء'**
  String get wordActionMask;

  /// No description provided for @bannedWordsEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد كلمات ممنوعة بعد'**
  String get bannedWordsEmpty;

  /// No description provided for @sectionChatModeration.
  ///
  /// In ar, this message translates to:
  /// **'الإشراف على الدردشة'**
  String get sectionChatModeration;

  /// No description provided for @chatModerationSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'البلاغات وحالات الكتم والحظر وآخر الرسائل العامة. كل إجراء يُسجَّل في السجل.'**
  String get chatModerationSubtitle;

  /// No description provided for @modReports.
  ///
  /// In ar, this message translates to:
  /// **'البلاغات'**
  String get modReports;

  /// No description provided for @modRestrictions.
  ///
  /// In ar, this message translates to:
  /// **'الكتم والحظر'**
  String get modRestrictions;

  /// No description provided for @modRecent.
  ///
  /// In ar, this message translates to:
  /// **'آخر الرسائل'**
  String get modRecent;

  /// No description provided for @modNoName.
  ///
  /// In ar, this message translates to:
  /// **'بدون اسم'**
  String get modNoName;

  /// No description provided for @modNoReports.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد بلاغات مفتوحة'**
  String get modNoReports;

  /// No description provided for @modNoRestrictions.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد كتم أو حظر فعّال'**
  String get modNoRestrictions;

  /// No description provided for @modNoMessages.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد رسائل'**
  String get modNoMessages;

  /// No description provided for @modReportedBy.
  ///
  /// In ar, this message translates to:
  /// **'أبلغ عنها: {names}'**
  String modReportedBy(String names);

  /// No description provided for @modDeleteTitle.
  ///
  /// In ar, this message translates to:
  /// **'حذف الرسالة؟'**
  String get modDeleteTitle;

  /// No description provided for @modDeleteMessage.
  ///
  /// In ar, this message translates to:
  /// **'حذف الرسالة'**
  String get modDeleteMessage;

  /// No description provided for @modRestrictSender.
  ///
  /// In ar, this message translates to:
  /// **'كتم أو حظر المرسل'**
  String get modRestrictSender;

  /// No description provided for @modDismiss.
  ///
  /// In ar, this message translates to:
  /// **'تجاهل البلاغ'**
  String get modDismiss;

  /// No description provided for @modMute.
  ///
  /// In ar, this message translates to:
  /// **'كتم'**
  String get modMute;

  /// No description provided for @modBan.
  ///
  /// In ar, this message translates to:
  /// **'حظر'**
  String get modBan;

  /// No description provided for @modMuteHelp.
  ///
  /// In ar, this message translates to:
  /// **'الكتم: يقرأ الدردشة العامة ولا يكتب فيها.'**
  String get modMuteHelp;

  /// No description provided for @modBanHelp.
  ///
  /// In ar, this message translates to:
  /// **'الحظر: لا يكتب في الدردشة العامة ولا يرسل عبارات في الغرف.'**
  String get modBanHelp;

  /// No description provided for @modForever.
  ///
  /// In ar, this message translates to:
  /// **'حتى الرفع'**
  String get modForever;

  /// No description provided for @modUntil.
  ///
  /// In ar, this message translates to:
  /// **'حتى {time}'**
  String modUntil(String time);

  /// No description provided for @modHour.
  ///
  /// In ar, this message translates to:
  /// **'ساعة'**
  String get modHour;

  /// No description provided for @modDay.
  ///
  /// In ar, this message translates to:
  /// **'يوم'**
  String get modDay;

  /// No description provided for @modWeek.
  ///
  /// In ar, this message translates to:
  /// **'أسبوع'**
  String get modWeek;

  /// No description provided for @modLift.
  ///
  /// In ar, this message translates to:
  /// **'رفع'**
  String get modLift;

  /// No description provided for @modReason.
  ///
  /// In ar, this message translates to:
  /// **'السبب (اختياري)'**
  String get modReason;

  /// No description provided for @modRestrictTitle.
  ///
  /// In ar, this message translates to:
  /// **'تقييد {name}'**
  String modRestrictTitle(String name);

  /// No description provided for @tabTopTenByMode.
  ///
  /// In ar, this message translates to:
  /// **'توب تن حسب طريقة اللعب'**
  String get tabTopTenByMode;

  /// No description provided for @topTenByModeSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'الأسئلة بنك واحد، لكن كل نمط فيه توب تن له محاولاته ونقاطه. يُحسب السؤال بأرقام النمط الذي ظهر فيه.'**
  String get topTenByModeSubtitle;

  /// No description provided for @ttSolo.
  ///
  /// In ar, this message translates to:
  /// **'فردي'**
  String get ttSolo;

  /// No description provided for @ttTeams.
  ///
  /// In ar, this message translates to:
  /// **'فرق (السؤال يمر على الفرق بالدور)'**
  String get ttTeams;

  /// No description provided for @ttAttempts.
  ///
  /// In ar, this message translates to:
  /// **'المحاولات (أو الأخطاء المسموحة) لكل لاعب'**
  String get ttAttempts;

  /// No description provided for @ttCountWrongOnly.
  ///
  /// In ar, this message translates to:
  /// **'احسب الأخطاء فقط: الإجابة الصحيحة لا تُنقص المحاولات'**
  String get ttCountWrongOnly;

  /// No description provided for @ttRankPoints.
  ///
  /// In ar, this message translates to:
  /// **'نقاط الترتيب من #1 إلى #10'**
  String get ttRankPoints;

  /// No description provided for @ttLock.
  ///
  /// In ar, this message translates to:
  /// **'كل إجابة لأول من يجدها'**
  String get ttLock;

  /// No description provided for @ttLiveReveal.
  ///
  /// In ar, this message translates to:
  /// **'الكشف المباشر: تظهر الإجابة للجميع فوراً'**
  String get ttLiveReveal;

  /// No description provided for @ttTeamAttempts.
  ///
  /// In ar, this message translates to:
  /// **'محاولات الفريق حسب عدد الفرق (فريقان، 3، 4 …)'**
  String get ttTeamAttempts;

  /// No description provided for @ttTeamRankPoints.
  ///
  /// In ar, this message translates to:
  /// **'نقاط الترتيب للفرق من #1 إلى #10'**
  String get ttTeamRankPoints;

  /// No description provided for @ttTeamDuplicate.
  ///
  /// In ar, this message translates to:
  /// **'تكرار إجابة وجدها الزميل يضيّع محاولة'**
  String get ttTeamDuplicate;

  /// No description provided for @ttReadMs.
  ///
  /// In ar, this message translates to:
  /// **'وقت قراءة السؤال قبل الإجابة (ملّي ثانية، 0 = بدون)'**
  String get ttReadMs;

  /// No description provided for @filterMode.
  ///
  /// In ar, this message translates to:
  /// **'النمط'**
  String get filterMode;

  /// No description provided for @questionsTotal.
  ///
  /// In ar, this message translates to:
  /// **'عدد الأسئلة المطابقة: {n}'**
  String questionsTotal(int n);

  /// No description provided for @selectPage.
  ///
  /// In ar, this message translates to:
  /// **'تحديد كل الصفحة'**
  String get selectPage;

  /// No description provided for @selectedN.
  ///
  /// In ar, this message translates to:
  /// **'تم تحديد {n}'**
  String selectedN(int n);

  /// No description provided for @bulkApprove.
  ///
  /// In ar, this message translates to:
  /// **'اعتماد المحدد'**
  String get bulkApprove;

  /// No description provided for @bulkAddMode.
  ///
  /// In ar, this message translates to:
  /// **'إضافة نمط'**
  String get bulkAddMode;

  /// No description provided for @bulkRemoveMode.
  ///
  /// In ar, this message translates to:
  /// **'إزالة نمط'**
  String get bulkRemoveMode;

  /// No description provided for @bulkSetLevel.
  ///
  /// In ar, this message translates to:
  /// **'تغيير المستوى'**
  String get bulkSetLevel;

  /// No description provided for @clearSelection.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء التحديد'**
  String get clearSelection;

  /// No description provided for @bulkDone.
  ///
  /// In ar, this message translates to:
  /// **'تم تحديث {n} سؤالاً'**
  String bulkDone(int n);

  /// No description provided for @chooseMode.
  ///
  /// In ar, this message translates to:
  /// **'اختر النمط'**
  String get chooseMode;

  /// No description provided for @chooseLevel.
  ///
  /// In ar, this message translates to:
  /// **'اختر المستوى'**
  String get chooseLevel;

  /// No description provided for @bulkAddModeHelp.
  ///
  /// In ar, this message translates to:
  /// **'يُضاف فقط للأسئلة التي يسمح النمط بشكلها.'**
  String get bulkAddModeHelp;

  /// No description provided for @displayPrice.
  ///
  /// In ar, this message translates to:
  /// **'السعر المعروض ({currency})'**
  String displayPrice(String currency);

  /// No description provided for @displayPriceHelp.
  ///
  /// In ar, this message translates to:
  /// **'يظهر حتى يرسل المتجر سعره الفعلي (والسعر الحقيقي يُضبط في المتجر)'**
  String get displayPriceHelp;

  /// No description provided for @paramBoardTransfers.
  ///
  /// In ar, this message translates to:
  /// **'مرات انتقال السؤال في اللوحة'**
  String get paramBoardTransfers;

  /// No description provided for @paramBoardPassTwoTeamsOnly.
  ///
  /// In ar, this message translates to:
  /// **'ينتقل السؤال فقط مع فريقين (في الفردي أو 3 فرق فأكثر تحترق الخانة)'**
  String get paramBoardPassTwoTeamsOnly;

  /// No description provided for @paramTeamsDefault.
  ///
  /// In ar, this message translates to:
  /// **'تبدأ الغرفة بالفرق مفعّلة'**
  String get paramTeamsDefault;

  /// No description provided for @paramTeamsDefaultCount.
  ///
  /// In ar, this message translates to:
  /// **'عدد الفرق الافتراضي'**
  String get paramTeamsDefaultCount;

  /// No description provided for @paramLobbyStartMinReady.
  ///
  /// In ar, this message translates to:
  /// **'عدد الجاهزين لبدء مؤقت الانطلاق (في الفرق: جاهز من كل فريق)'**
  String get paramLobbyStartMinReady;

  /// No description provided for @paramLobbyCountdownMs.
  ///
  /// In ar, this message translates to:
  /// **'مدة مؤقت الانطلاق (ملّي ثانية)'**
  String get paramLobbyCountdownMs;

  /// No description provided for @paramLobbyResetOnJoin.
  ///
  /// In ar, this message translates to:
  /// **'يُعاد المؤقت عند دخول لاعب جديد'**
  String get paramLobbyResetOnJoin;

  /// No description provided for @paramLobbyMaxResets.
  ///
  /// In ar, this message translates to:
  /// **'أقصى مرات إعادة المؤقت'**
  String get paramLobbyMaxResets;

  /// No description provided for @paramLobbyEarlyStart.
  ///
  /// In ar, this message translates to:
  /// **'زر «ابدأ الآن» لصاحب الغرفة'**
  String get paramLobbyEarlyStart;

  /// No description provided for @paramLobbyCategoryLimit.
  ///
  /// In ar, this message translates to:
  /// **'عدد الفئات لكل لاعب'**
  String get paramLobbyCategoryLimit;

  /// No description provided for @weakestRated.
  ///
  /// In ar, this message translates to:
  /// **'الأضعف تقييماً من اللاعبين'**
  String get weakestRated;

  /// No description provided for @ratingCounts.
  ///
  /// In ar, this message translates to:
  /// **'👍 {up} · 👎 {down}'**
  String ratingCounts(int up, int down);

  /// No description provided for @sectionNews.
  ///
  /// In ar, this message translates to:
  /// **'الأخبار'**
  String get sectionNews;

  /// No description provided for @newsSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'أخبار صفحة «آخر الأخبار» في التطبيق: المسودة لا تظهر حتى تنشرها، والمميّز يتصدّر الصفحة.'**
  String get newsSubtitle;

  /// No description provided for @newsAdd.
  ///
  /// In ar, this message translates to:
  /// **'خبر جديد'**
  String get newsAdd;

  /// No description provided for @newsEdit.
  ///
  /// In ar, this message translates to:
  /// **'تعديل الخبر'**
  String get newsEdit;

  /// No description provided for @newsDeleteTitle.
  ///
  /// In ar, this message translates to:
  /// **'حذف هذا الخبر؟'**
  String get newsDeleteTitle;

  /// No description provided for @newsKind.
  ///
  /// In ar, this message translates to:
  /// **'النوع'**
  String get newsKind;

  /// No description provided for @newsKindUpdate.
  ///
  /// In ar, this message translates to:
  /// **'تحديث'**
  String get newsKindUpdate;

  /// No description provided for @newsKindContest.
  ///
  /// In ar, this message translates to:
  /// **'مسابقة'**
  String get newsKindContest;

  /// No description provided for @newsKindCategory.
  ///
  /// In ar, this message translates to:
  /// **'فئة جديدة'**
  String get newsKindCategory;

  /// No description provided for @newsKindGold.
  ///
  /// In ar, this message translates to:
  /// **'الذهبي'**
  String get newsKindGold;

  /// No description provided for @newsTitle.
  ///
  /// In ar, this message translates to:
  /// **'العنوان'**
  String get newsTitle;

  /// No description provided for @newsBody.
  ///
  /// In ar, this message translates to:
  /// **'النص'**
  String get newsBody;

  /// No description provided for @newsCtaTarget.
  ///
  /// In ar, this message translates to:
  /// **'زر في الخبر'**
  String get newsCtaTarget;

  /// No description provided for @newsCtaLabel.
  ///
  /// In ar, this message translates to:
  /// **'نص الزر'**
  String get newsCtaLabel;

  /// No description provided for @newsTargetNone.
  ///
  /// In ar, this message translates to:
  /// **'بلا زر'**
  String get newsTargetNone;

  /// No description provided for @newsTargetRooms.
  ///
  /// In ar, this message translates to:
  /// **'يفتح الغرف'**
  String get newsTargetRooms;

  /// No description provided for @newsTargetModes.
  ///
  /// In ar, this message translates to:
  /// **'يفتح أنماط اللعب'**
  String get newsTargetModes;

  /// No description provided for @newsTargetProfile.
  ///
  /// In ar, this message translates to:
  /// **'يفتح الاسم والشخصية'**
  String get newsTargetProfile;

  /// No description provided for @newsTargetAccount.
  ///
  /// In ar, this message translates to:
  /// **'يفتح حسابي'**
  String get newsTargetAccount;

  /// No description provided for @newsTargetChat.
  ///
  /// In ar, this message translates to:
  /// **'يفتح المحادثة'**
  String get newsTargetChat;

  /// No description provided for @newsTargetStore.
  ///
  /// In ar, this message translates to:
  /// **'يفتح المتجر'**
  String get newsTargetStore;

  /// No description provided for @newsTargetUrl.
  ///
  /// In ar, this message translates to:
  /// **'رابط موقع'**
  String get newsTargetUrl;

  /// No description provided for @newsEventAt.
  ///
  /// In ar, this message translates to:
  /// **'موعد الحدث (لزر «ذكّرني»)'**
  String get newsEventAt;

  /// No description provided for @newsEventNone.
  ///
  /// In ar, this message translates to:
  /// **'بلا موعد'**
  String get newsEventNone;

  /// No description provided for @newsFeatured.
  ///
  /// In ar, this message translates to:
  /// **'خبر مميّز'**
  String get newsFeatured;

  /// No description provided for @newsFeaturedHelp.
  ///
  /// In ar, this message translates to:
  /// **'يظهر بطاقة كبيرة أعلى الصفحة'**
  String get newsFeaturedHelp;

  /// No description provided for @newsPublished.
  ///
  /// In ar, this message translates to:
  /// **'منشور'**
  String get newsPublished;

  /// No description provided for @newsLive.
  ///
  /// In ar, this message translates to:
  /// **'منشور'**
  String get newsLive;

  /// No description provided for @newsDraft.
  ///
  /// In ar, this message translates to:
  /// **'مسودة'**
  String get newsDraft;

  /// No description provided for @settingsSectionGame.
  ///
  /// In ar, this message translates to:
  /// **'اللعب'**
  String get settingsSectionGame;

  /// No description provided for @settingsSectionTheme.
  ///
  /// In ar, this message translates to:
  /// **'الألوان والمظهر'**
  String get settingsSectionTheme;

  /// No description provided for @settingsSectionBrand.
  ///
  /// In ar, this message translates to:
  /// **'المستوى الذهبي'**
  String get settingsSectionBrand;

  /// No description provided for @settingsSectionTeams.
  ///
  /// In ar, this message translates to:
  /// **'الفرق'**
  String get settingsSectionTeams;

  /// No description provided for @settingsSectionCharacter.
  ///
  /// In ar, this message translates to:
  /// **'صفحة الشخصية'**
  String get settingsSectionCharacter;

  /// No description provided for @invalidColor.
  ///
  /// In ar, this message translates to:
  /// **'اكتب اللون بصيغة #RRGGBB'**
  String get invalidColor;

  /// No description provided for @edit.
  ///
  /// In ar, this message translates to:
  /// **'تعديل'**
  String get edit;

  /// No description provided for @modeQuick.
  ///
  /// In ar, this message translates to:
  /// **'سؤال سريع'**
  String get modeQuick;

  /// No description provided for @modeTopTen.
  ///
  /// In ar, this message translates to:
  /// **'توب تن'**
  String get modeTopTen;

  /// No description provided for @modeByFormat.
  ///
  /// In ar, this message translates to:
  /// **'حسب النمط'**
  String get modeByFormat;

  /// No description provided for @modeBoard.
  ///
  /// In ar, this message translates to:
  /// **'لوحة الفئات'**
  String get modeBoard;

  /// No description provided for @groupLook.
  ///
  /// In ar, this message translates to:
  /// **'المظهر'**
  String get groupLook;

  /// No description provided for @sectionPalettes.
  ///
  /// In ar, this message translates to:
  /// **'لوحات الألوان'**
  String get sectionPalettes;

  /// No description provided for @palettesSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'اختر لوحة الألوان المستعملة في التطبيق، أو عدّل لوحة، أو انسخها لتصنع لوحة جديدة.'**
  String get palettesSubtitle;

  /// No description provided for @paletteInUse.
  ///
  /// In ar, this message translates to:
  /// **'المستعملة الآن'**
  String get paletteInUse;

  /// No description provided for @paletteUse.
  ///
  /// In ar, this message translates to:
  /// **'استعملها'**
  String get paletteUse;

  /// No description provided for @paletteCopy.
  ///
  /// In ar, this message translates to:
  /// **'نسخ إلى لوحة جديدة'**
  String get paletteCopy;

  /// No description provided for @paletteEdit.
  ///
  /// In ar, this message translates to:
  /// **'تعديل اللوحة'**
  String get paletteEdit;

  /// No description provided for @paletteBg1.
  ///
  /// In ar, this message translates to:
  /// **'الخلفية (الوسط)'**
  String get paletteBg1;

  /// No description provided for @paletteBg2.
  ///
  /// In ar, this message translates to:
  /// **'الخلفية (الأطراف)'**
  String get paletteBg2;

  /// No description provided for @paletteTitle.
  ///
  /// In ar, this message translates to:
  /// **'العناوين'**
  String get paletteTitle;

  /// No description provided for @paletteSub.
  ///
  /// In ar, this message translates to:
  /// **'النصوص الثانوية'**
  String get paletteSub;

  /// No description provided for @paletteAccent.
  ///
  /// In ar, this message translates to:
  /// **'الأزرار الرئيسية'**
  String get paletteAccent;

  /// No description provided for @paletteOnAccent.
  ///
  /// In ar, this message translates to:
  /// **'نص الأزرار الرئيسية'**
  String get paletteOnAccent;

  /// No description provided for @paletteInk.
  ///
  /// In ar, this message translates to:
  /// **'الحدود والنص الداكن'**
  String get paletteInk;

  /// No description provided for @paletteBar.
  ///
  /// In ar, this message translates to:
  /// **'الشريط السفلي'**
  String get paletteBar;

  /// No description provided for @paletteBarIcon.
  ///
  /// In ar, this message translates to:
  /// **'أيقونات الشريط السفلي'**
  String get paletteBarIcon;

  /// No description provided for @paletteModes.
  ///
  /// In ar, this message translates to:
  /// **'ألوان الأنماط'**
  String get paletteModes;

  /// No description provided for @paletteMain.
  ///
  /// In ar, this message translates to:
  /// **'أساسي'**
  String get paletteMain;

  /// No description provided for @paletteLight.
  ///
  /// In ar, this message translates to:
  /// **'فاتح'**
  String get paletteLight;

  /// No description provided for @paletteTiles.
  ///
  /// In ar, this message translates to:
  /// **'ألوان مربعات الخلفية'**
  String get paletteTiles;

  /// No description provided for @paletteTile.
  ///
  /// In ar, this message translates to:
  /// **'مربع'**
  String get paletteTile;

  /// No description provided for @sectionCharacterParts.
  ///
  /// In ar, this message translates to:
  /// **'أجزاء الشخصية'**
  String get sectionCharacterParts;

  /// No description provided for @characterPartsSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'ألوان شخصية الروبوت ووجوهها وإضافاتها. كل جزء مجاني أو ذهبي، ويمكن إيقافه.'**
  String get characterPartsSubtitle;

  /// No description provided for @partColors.
  ///
  /// In ar, this message translates to:
  /// **'الألوان'**
  String get partColors;

  /// No description provided for @partFaces.
  ///
  /// In ar, this message translates to:
  /// **'الوجوه'**
  String get partFaces;

  /// No description provided for @partExtras.
  ///
  /// In ar, this message translates to:
  /// **'الإضافات'**
  String get partExtras;

  /// No description provided for @partAdd.
  ///
  /// In ar, this message translates to:
  /// **'جزء جديد'**
  String get partAdd;

  /// No description provided for @partEdit.
  ///
  /// In ar, this message translates to:
  /// **'تعديل الجزء'**
  String get partEdit;

  /// No description provided for @partKey.
  ///
  /// In ar, this message translates to:
  /// **'المفتاح'**
  String get partKey;

  /// No description provided for @partKeyHelp.
  ///
  /// In ar, this message translates to:
  /// **'حروف إنجليزية صغيرة وأرقام و _ فقط، ولا يتغير بعد الحفظ'**
  String get partKeyHelp;

  /// No description provided for @partColorMain.
  ///
  /// In ar, this message translates to:
  /// **'اللون الأساسي'**
  String get partColorMain;

  /// No description provided for @partColorLight.
  ///
  /// In ar, this message translates to:
  /// **'اللون الفاتح'**
  String get partColorLight;

  /// No description provided for @partColorDark.
  ///
  /// In ar, this message translates to:
  /// **'لون الحدود'**
  String get partColorDark;

  /// No description provided for @partDrawing.
  ///
  /// In ar, this message translates to:
  /// **'الرسمة (SVG)'**
  String get partDrawing;

  /// No description provided for @partDrawingHelp.
  ///
  /// In ar, this message translates to:
  /// **'تُرسم على شاشة الشخصية بمقاس 120×120. يجهّزها المصمم.'**
  String get partDrawingHelp;

  /// No description provided for @partGold.
  ///
  /// In ar, this message translates to:
  /// **'ذهبي فقط'**
  String get partGold;

  /// No description provided for @partGoldHelp.
  ///
  /// In ar, this message translates to:
  /// **'لا يختاره إلا المشتركون في المستوى الذهبي'**
  String get partGoldHelp;

  /// No description provided for @partFree.
  ///
  /// In ar, this message translates to:
  /// **'مجاني'**
  String get partFree;

  /// No description provided for @textColor.
  ///
  /// In ar, this message translates to:
  /// **'لون النص (اختياري)'**
  String get textColor;

  /// No description provided for @textHidden.
  ///
  /// In ar, this message translates to:
  /// **'إخفاء هذا النص في التطبيق'**
  String get textHidden;

  /// No description provided for @textHiddenChip.
  ///
  /// In ar, this message translates to:
  /// **'مخفي'**
  String get textHiddenChip;

  /// No description provided for @modeIcon.
  ///
  /// In ar, this message translates to:
  /// **'أيقونة النمط'**
  String get modeIcon;

  /// No description provided for @modeColor.
  ///
  /// In ar, this message translates to:
  /// **'لون النمط (فارغ = من لوحة الألوان)'**
  String get modeColor;

  /// No description provided for @iconBolt.
  ///
  /// In ar, this message translates to:
  /// **'برق'**
  String get iconBolt;

  /// No description provided for @iconCup.
  ///
  /// In ar, this message translates to:
  /// **'كأس'**
  String get iconCup;

  /// No description provided for @iconGrid.
  ///
  /// In ar, this message translates to:
  /// **'شبكة'**
  String get iconGrid;

  /// No description provided for @iconStar.
  ///
  /// In ar, this message translates to:
  /// **'نجمة'**
  String get iconStar;

  /// No description provided for @iconTarget.
  ///
  /// In ar, this message translates to:
  /// **'هدف'**
  String get iconTarget;

  /// No description provided for @iconBrain.
  ///
  /// In ar, this message translates to:
  /// **'دماغ'**
  String get iconBrain;

  /// No description provided for @iconFlag.
  ///
  /// In ar, this message translates to:
  /// **'علم'**
  String get iconFlag;

  /// No description provided for @categoryImage.
  ///
  /// In ar, this message translates to:
  /// **'صورة الفئة'**
  String get categoryImage;

  /// No description provided for @categoryImageRemove.
  ///
  /// In ar, this message translates to:
  /// **'إزالة الصورة'**
  String get categoryImageRemove;

  /// No description provided for @categoryInfo.
  ///
  /// In ar, this message translates to:
  /// **'نص المعلومات (ⓘ)'**
  String get categoryInfo;

  /// No description provided for @categoryInfoLabel.
  ///
  /// In ar, this message translates to:
  /// **'يظهر للاعبين عند الضغط على ⓘ في بطاقة الفئة'**
  String get categoryInfoLabel;

  /// No description provided for @categoryHasInfo.
  ///
  /// In ar, this message translates to:
  /// **'فيها نص معلومات'**
  String get categoryHasInfo;

  /// No description provided for @paramBoardQuestionsPerLevel.
  ///
  /// In ar, this message translates to:
  /// **'أسئلة كل مستوى في اللوحة (اختيار 2 يحتاج ضعف الأسئلة المعتمدة في كل فئة)'**
  String get paramBoardQuestionsPerLevel;

  /// No description provided for @importButton.
  ///
  /// In ar, this message translates to:
  /// **'استيراد أسئلة'**
  String get importButton;

  /// No description provided for @importTitle.
  ///
  /// In ar, this message translates to:
  /// **'استيراد أسئلة'**
  String get importTitle;

  /// No description provided for @importSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'اطلب الأسئلة من أي ذكاء اصطناعي، ثم الصق ما أعطاك. كل سؤال يُفحص قبل الحفظ، ويدخل بانتظار المراجعة.'**
  String get importSubtitle;

  /// No description provided for @importBack.
  ///
  /// In ar, this message translates to:
  /// **'رجوع للأسئلة'**
  String get importBack;

  /// No description provided for @importStep1.
  ///
  /// In ar, this message translates to:
  /// **'اطلب الأسئلة من الذكاء الاصطناعي'**
  String get importStep1;

  /// No description provided for @importStep1Body.
  ///
  /// In ar, this message translates to:
  /// **'انسخ التعليمات والصقها في محادثة الذكاء الاصطناعي (Claude أو ChatGPT أو Gemini)، ثم اكتب بعدها طلبك، مثل: «أعطني 30 سؤالاً عن الدوري السعودي». يمكنك أن ترفق له ملف PDF ليصنع منه الأسئلة.'**
  String get importStep1Body;

  /// No description provided for @importCopy.
  ///
  /// In ar, this message translates to:
  /// **'انسخ التعليمات'**
  String get importCopy;

  /// No description provided for @importCopied.
  ///
  /// In ar, this message translates to:
  /// **'نُسخت التعليمات، الصقها في محادثة الذكاء الاصطناعي'**
  String get importCopied;

  /// No description provided for @importShowInstructions.
  ///
  /// In ar, this message translates to:
  /// **'عرض التعليمات'**
  String get importShowInstructions;

  /// No description provided for @importClose.
  ///
  /// In ar, this message translates to:
  /// **'إغلاق'**
  String get importClose;

  /// No description provided for @importStep2.
  ///
  /// In ar, this message translates to:
  /// **'الصق ما أعطاك'**
  String get importStep2;

  /// No description provided for @importStep2Body.
  ///
  /// In ar, this message translates to:
  /// **'الصق الرد كما هو (حتى لو فيه كلام قبل الأسئلة أو بعدها)، أو اختر ملفاً حفظته منه.'**
  String get importStep2Body;

  /// No description provided for @importPasteHint.
  ///
  /// In ar, this message translates to:
  /// **'الصق هنا…'**
  String get importPasteHint;

  /// No description provided for @importCheck.
  ///
  /// In ar, this message translates to:
  /// **'افحص الأسئلة'**
  String get importCheck;

  /// No description provided for @importPickFile.
  ///
  /// In ar, this message translates to:
  /// **'اختر ملفاً (json أو txt)'**
  String get importPickFile;

  /// No description provided for @importStep3.
  ///
  /// In ar, this message translates to:
  /// **'راجع وأدخل'**
  String get importStep3;

  /// No description provided for @importSummary.
  ///
  /// In ar, this message translates to:
  /// **'صالح: {good} · فيه مشكلة: {bad}. الأسئلة التي فيها مشكلة لا تُدخل؛ صحّحها في النص وافحص مرة أخرى.'**
  String importSummary(int good, int bad);

  /// No description provided for @importSave.
  ///
  /// In ar, this message translates to:
  /// **'أدخل {n} سؤالاً بانتظار المراجعة'**
  String importSave(int n);

  /// No description provided for @importSaved.
  ///
  /// In ar, this message translates to:
  /// **'أُدخل {n} سؤالاً. تجدها في الأسئلة بحالة «بانتظار المراجعة».'**
  String importSaved(int n);

  /// No description provided for @importLevel.
  ///
  /// In ar, this message translates to:
  /// **'المستوى {n}'**
  String importLevel(int n);

  /// No description provided for @importCorrect.
  ///
  /// In ar, this message translates to:
  /// **'{text} (الصحيحة)'**
  String importCorrect(String text);

  /// No description provided for @importFormatOne.
  ///
  /// In ar, this message translates to:
  /// **'إجابة واحدة'**
  String get importFormatOne;

  /// No description provided for @importFormatCount.
  ///
  /// In ar, this message translates to:
  /// **'{n} إجابات بالضبط'**
  String importFormatCount(int n);

  /// No description provided for @importFormatRange.
  ///
  /// In ar, this message translates to:
  /// **'من {min} إلى {max} عناصر'**
  String importFormatRange(int min, int max);

  /// No description provided for @importPromptIntro.
  ///
  /// In ar, this message translates to:
  /// **'أنت تكتب أسئلة لتطبيق مسابقات عربي للاعبين في السعودية والخليج. أعطني الأسئلة بصيغة JSON فقط، دون أي شرح قبلها أو بعدها، على هذا الشكل:'**
  String get importPromptIntro;

  /// No description provided for @importPromptRules.
  ///
  /// In ar, this message translates to:
  /// **'القواعد:\n1. c هي الفئة، واكتبها حرفياً كما في هذه القائمة فقط (التصنيف/الفئة):\n{categories}\n\n2. f هو شكل السؤال، واحد من هذه (وبين القوسين عدد الإجابات):\n{formats}\n\n3. l هو المستوى: 1 سهل، 2 متوسط، 3 صعب.\n4. q نص السؤال، و a قائمة الإجابات:\n- في الخيارات المتعددة ضع * قبل الإجابة الصحيحة الوحيدة.\n- في توب تن رتّب الإجابات من الأشهر إلى الأندر.\n- في رتّب العناصر اكتب العناصر بترتيبها الصحيح.\n- في الكتابة والخداع إجابة واحدة.\n5. لكتابة صيغ أخرى مقبولة للإجابة نفسها افصل بينها بالعلامة | مثل: أبوظبي|ابوظبي\n6. معلومات صحيحة ومؤكدة وثابتة مع الوقت، بلا تكرار، بالعربية الواضحة.\n\nطلبي:'**
  String importPromptRules(String categories, String formats);

  /// No description provided for @importErrJson.
  ///
  /// In ar, this message translates to:
  /// **'لم أجد أسئلة بصيغة JSON في النص. الصق رد الذكاء الاصطناعي كاملاً.'**
  String get importErrJson;

  /// No description provided for @importErrCategory.
  ///
  /// In ar, this message translates to:
  /// **'الفئة «{name}» غير موجودة في البنك'**
  String importErrCategory(String name);

  /// No description provided for @importErrFormat.
  ///
  /// In ar, this message translates to:
  /// **'الشكل «{name}» غير معروف'**
  String importErrFormat(String name);

  /// No description provided for @importErrLevel.
  ///
  /// In ar, this message translates to:
  /// **'المستوى يجب أن يكون من 1 إلى {max}'**
  String importErrLevel(int max);

  /// No description provided for @importErrPrompt.
  ///
  /// In ar, this message translates to:
  /// **'نص السؤال فارغ'**
  String get importErrPrompt;

  /// No description provided for @importErrAnswers.
  ///
  /// In ar, this message translates to:
  /// **'الإجابات ناقصة أو فيها إجابة فارغة'**
  String get importErrAnswers;

  /// No description provided for @importErrCount.
  ///
  /// In ar, this message translates to:
  /// **'عدد الإجابات لهذا الشكل: {n}'**
  String importErrCount(String n);

  /// No description provided for @importErrOneCorrect.
  ///
  /// In ar, this message translates to:
  /// **'يجب أن تكون إجابة صحيحة واحدة بالضبط (عليها *)'**
  String get importErrOneCorrect;

  /// No description provided for @importErrNoModes.
  ///
  /// In ar, this message translates to:
  /// **'لا يوجد نمط لعب يقبل هذا الشكل'**
  String get importErrNoModes;

  /// No description provided for @importErrDuplicate.
  ///
  /// In ar, this message translates to:
  /// **'السؤال موجود في البنك في الفئة نفسها'**
  String get importErrDuplicate;

  /// No description provided for @importErrDuplicateInFile.
  ///
  /// In ar, this message translates to:
  /// **'السؤال مكرر في النص نفسه'**
  String get importErrDuplicateInFile;

  /// No description provided for @importErrServer.
  ///
  /// In ar, this message translates to:
  /// **'رفضه الخادم: {message}'**
  String importErrServer(String message);

  /// No description provided for @modeSteps.
  ///
  /// In ar, this message translates to:
  /// **'خطوات «كيف تلعب» (سطر لكل خطوة)'**
  String get modeSteps;

  /// No description provided for @modeStepsHelp.
  ///
  /// In ar, this message translates to:
  /// **'تظهر مرقمة في صفحة النمط الكاملة فوق الشرح'**
  String get modeStepsHelp;

  /// No description provided for @modeCover.
  ///
  /// In ar, this message translates to:
  /// **'صورة صفحة النمط'**
  String get modeCover;

  /// No description provided for @modeCoverRemove.
  ///
  /// In ar, this message translates to:
  /// **'إزالة الصورة'**
  String get modeCoverRemove;

  /// No description provided for @sectionStats.
  ///
  /// In ar, this message translates to:
  /// **'الإحصائيات'**
  String get sectionStats;

  /// No description provided for @statsSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'أرقام اللعبة من الخادم. اختر الفترة لترى الجديد فيها.'**
  String get statsSubtitle;

  /// No description provided for @statsToday.
  ///
  /// In ar, this message translates to:
  /// **'آخر يوم'**
  String get statsToday;

  /// No description provided for @statsWeek.
  ///
  /// In ar, this message translates to:
  /// **'٧ أيام'**
  String get statsWeek;

  /// No description provided for @statsMonth.
  ///
  /// In ar, this message translates to:
  /// **'٣٠ يوماً'**
  String get statsMonth;

  /// No description provided for @statsAll.
  ///
  /// In ar, this message translates to:
  /// **'الكل'**
  String get statsAll;

  /// No description provided for @statsRefresh.
  ///
  /// In ar, this message translates to:
  /// **'تحديث'**
  String get statsRefresh;

  /// No description provided for @statsAccounts.
  ///
  /// In ar, this message translates to:
  /// **'الحسابات'**
  String get statsAccounts;

  /// No description provided for @statsRegistered.
  ///
  /// In ar, this message translates to:
  /// **'حسابات مسجّلة'**
  String get statsRegistered;

  /// No description provided for @statsGuests.
  ///
  /// In ar, this message translates to:
  /// **'زوّار'**
  String get statsGuests;

  /// No description provided for @statsNewRegistered.
  ///
  /// In ar, this message translates to:
  /// **'مسجّلون جدد في الفترة'**
  String get statsNewRegistered;

  /// No description provided for @statsNewGuests.
  ///
  /// In ar, this message translates to:
  /// **'زوّار جدد في الفترة'**
  String get statsNewGuests;

  /// No description provided for @statsActiveDay.
  ///
  /// In ar, this message translates to:
  /// **'نشطون آخر ٢٤ ساعة'**
  String get statsActiveDay;

  /// No description provided for @statsActivePeriod.
  ///
  /// In ar, this message translates to:
  /// **'نشطون في الفترة'**
  String get statsActivePeriod;

  /// No description provided for @statsGold.
  ///
  /// In ar, this message translates to:
  /// **'مشتركون ذهبيون'**
  String get statsGold;

  /// No description provided for @statsBanned.
  ///
  /// In ar, this message translates to:
  /// **'حسابات محظورة'**
  String get statsBanned;

  /// No description provided for @statsAdRewards.
  ///
  /// In ar, this message translates to:
  /// **'مكافآت إعلانات في الفترة'**
  String get statsAdRewards;

  /// No description provided for @statsRooms.
  ///
  /// In ar, this message translates to:
  /// **'الغرف المنشأة حسب النمط (في الفترة)'**
  String get statsRooms;

  /// No description provided for @statsRoomsTotal.
  ///
  /// In ar, this message translates to:
  /// **'غرفة'**
  String get statsRoomsTotal;

  /// No description provided for @statsWaiting.
  ///
  /// In ar, this message translates to:
  /// **'تنتظر'**
  String get statsWaiting;

  /// No description provided for @statsPlaying.
  ///
  /// In ar, this message translates to:
  /// **'تلعب'**
  String get statsPlaying;

  /// No description provided for @statsFinished.
  ///
  /// In ar, this message translates to:
  /// **'انتهت'**
  String get statsFinished;

  /// No description provided for @statsClosed.
  ///
  /// In ar, this message translates to:
  /// **'أُغلقت قبل اللعب'**
  String get statsClosed;

  /// No description provided for @statsFormats.
  ///
  /// In ar, this message translates to:
  /// **'حسب شكل الأسئلة'**
  String get statsFormats;

  /// No description provided for @statsMatches.
  ///
  /// In ar, this message translates to:
  /// **'المباريات'**
  String get statsMatches;

  /// No description provided for @statsMatchesFinished.
  ///
  /// In ar, this message translates to:
  /// **'مباريات مكتملة في الفترة'**
  String get statsMatchesFinished;

  /// No description provided for @statsAvgPlayers.
  ///
  /// In ar, this message translates to:
  /// **'متوسط اللاعبين في المباراة'**
  String get statsAvgPlayers;

  /// No description provided for @statsQuestions.
  ///
  /// In ar, this message translates to:
  /// **'بنك الأسئلة'**
  String get statsQuestions;

  /// No description provided for @statsApproved.
  ///
  /// In ar, this message translates to:
  /// **'معتمدة'**
  String get statsApproved;

  /// No description provided for @statsPending.
  ///
  /// In ar, this message translates to:
  /// **'بانتظار المراجعة'**
  String get statsPending;

  /// No description provided for @statsRejected.
  ///
  /// In ar, this message translates to:
  /// **'مرفوضة'**
  String get statsRejected;

  /// No description provided for @statsDisabled.
  ///
  /// In ar, this message translates to:
  /// **'موقوفة'**
  String get statsDisabled;

  /// No description provided for @statsDaily.
  ///
  /// In ar, this message translates to:
  /// **'يوماً بيوم'**
  String get statsDaily;

  /// No description provided for @statsDay.
  ///
  /// In ar, this message translates to:
  /// **'اليوم'**
  String get statsDay;

  /// No description provided for @statsDailyRooms.
  ///
  /// In ar, this message translates to:
  /// **'غرف'**
  String get statsDailyRooms;

  /// No description provided for @sectionAccounts.
  ///
  /// In ar, this message translates to:
  /// **'الحسابات'**
  String get sectionAccounts;

  /// No description provided for @accountsSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'ابحث عن أي لاعب، اعرض تفاصيله، واحظره أو ارفع حظره. كل حظر يُسجَّل في سجل الأعمال.'**
  String get accountsSubtitle;

  /// No description provided for @accountsSearch.
  ///
  /// In ar, this message translates to:
  /// **'بحث بالاسم أو البريد أو رقم الحساب'**
  String get accountsSearch;

  /// No description provided for @accountsAll.
  ///
  /// In ar, this message translates to:
  /// **'الكل'**
  String get accountsAll;

  /// No description provided for @accountsRegistered.
  ///
  /// In ar, this message translates to:
  /// **'مسجّل'**
  String get accountsRegistered;

  /// No description provided for @accountsGuest.
  ///
  /// In ar, this message translates to:
  /// **'زائر'**
  String get accountsGuest;

  /// No description provided for @accountsGold.
  ///
  /// In ar, this message translates to:
  /// **'ذهبي'**
  String get accountsGold;

  /// No description provided for @accountsBannedFilter.
  ///
  /// In ar, this message translates to:
  /// **'محظور'**
  String get accountsBannedFilter;

  /// No description provided for @accountsTotal.
  ///
  /// In ar, this message translates to:
  /// **'{count} حساب'**
  String accountsTotal(int count);

  /// No description provided for @accountsMore.
  ///
  /// In ar, this message translates to:
  /// **'عرض المزيد'**
  String get accountsMore;

  /// No description provided for @accountsNoName.
  ///
  /// In ar, this message translates to:
  /// **'بدون اسم'**
  String get accountsNoName;

  /// No description provided for @accountsJoined.
  ///
  /// In ar, this message translates to:
  /// **'سجّل {date}'**
  String accountsJoined(String date);

  /// No description provided for @accountsLastSeen.
  ///
  /// In ar, this message translates to:
  /// **'آخر ظهور {date}'**
  String accountsLastSeen(String date);

  /// No description provided for @accountsBannedUntil.
  ///
  /// In ar, this message translates to:
  /// **'محظور حتى {date}'**
  String accountsBannedUntil(String date);

  /// No description provided for @accountsBannedForever.
  ///
  /// In ar, this message translates to:
  /// **'محظور دائماً'**
  String get accountsBannedForever;

  /// No description provided for @accountsOwner.
  ///
  /// In ar, this message translates to:
  /// **'المالك'**
  String get accountsOwner;

  /// No description provided for @accountsDetails.
  ///
  /// In ar, this message translates to:
  /// **'تفاصيل الحساب'**
  String get accountsDetails;

  /// No description provided for @accountsId.
  ///
  /// In ar, this message translates to:
  /// **'رقم الحساب'**
  String get accountsId;

  /// No description provided for @accountsEmail.
  ///
  /// In ar, this message translates to:
  /// **'البريد'**
  String get accountsEmail;

  /// No description provided for @accountsType.
  ///
  /// In ar, this message translates to:
  /// **'النوع'**
  String get accountsType;

  /// No description provided for @accountsTier.
  ///
  /// In ar, this message translates to:
  /// **'المستوى'**
  String get accountsTier;

  /// No description provided for @accountsSignIn.
  ///
  /// In ar, this message translates to:
  /// **'طريقة الدخول'**
  String get accountsSignIn;

  /// No description provided for @accountsMatches.
  ///
  /// In ar, this message translates to:
  /// **'مباريات'**
  String get accountsMatches;

  /// No description provided for @accountsWins.
  ///
  /// In ar, this message translates to:
  /// **'فوز'**
  String get accountsWins;

  /// No description provided for @accountsAnswers.
  ///
  /// In ar, this message translates to:
  /// **'إجابات صحيحة'**
  String get accountsAnswers;

  /// No description provided for @accountsRoomsCreated.
  ///
  /// In ar, this message translates to:
  /// **'غرف أنشأها'**
  String get accountsRoomsCreated;

  /// No description provided for @accountsRoomsJoined.
  ///
  /// In ar, this message translates to:
  /// **'غرف دخلها'**
  String get accountsRoomsJoined;

  /// No description provided for @accountsMessages.
  ///
  /// In ar, this message translates to:
  /// **'رسائل في الدردشة العامة'**
  String get accountsMessages;

  /// No description provided for @accountsReports.
  ///
  /// In ar, this message translates to:
  /// **'بلاغات على رسائله'**
  String get accountsReports;

  /// No description provided for @accountsChatRestriction.
  ///
  /// In ar, this message translates to:
  /// **'قيد الدردشة'**
  String get accountsChatRestriction;

  /// No description provided for @accountsBanHistory.
  ///
  /// In ar, this message translates to:
  /// **'سجل الحظر'**
  String get accountsBanHistory;

  /// No description provided for @accountsNoBans.
  ///
  /// In ar, this message translates to:
  /// **'لم يُحظر من قبل'**
  String get accountsNoBans;

  /// No description provided for @accountsBanLine.
  ///
  /// In ar, this message translates to:
  /// **'{from} → {until} · {by}'**
  String accountsBanLine(String from, String until, String by);

  /// No description provided for @accountsLifted.
  ///
  /// In ar, this message translates to:
  /// **'رُفع {date}'**
  String accountsLifted(String date);

  /// No description provided for @accountsRecentRooms.
  ///
  /// In ar, this message translates to:
  /// **'آخر الغرف'**
  String get accountsRecentRooms;

  /// No description provided for @accountsHosted.
  ///
  /// In ar, this message translates to:
  /// **'أنشأها'**
  String get accountsHosted;

  /// No description provided for @accountsBan.
  ///
  /// In ar, this message translates to:
  /// **'حظر الحساب'**
  String get accountsBan;

  /// No description provided for @accountsUnban.
  ///
  /// In ar, this message translates to:
  /// **'رفع الحظر'**
  String get accountsUnban;

  /// No description provided for @accountsBanTitle.
  ///
  /// In ar, this message translates to:
  /// **'حظر {name}'**
  String accountsBanTitle(String name);

  /// No description provided for @accountsBanHelp.
  ///
  /// In ar, this message translates to:
  /// **'لن يستطيع إنشاء غرفة أو دخولها أو الإجابة أو الكتابة في أي دردشة حتى ينتهي الحظر.'**
  String get accountsBanHelp;

  /// No description provided for @accountsBan30.
  ///
  /// In ar, this message translates to:
  /// **'شهر'**
  String get accountsBan30;

  /// No description provided for @accountsUnbanConfirm.
  ///
  /// In ar, this message translates to:
  /// **'يعود {name} للعب والدردشة فوراً.'**
  String accountsUnbanConfirm(String name);

  /// No description provided for @accountsCannotBanOwner.
  ///
  /// In ar, this message translates to:
  /// **'لا يمكن حظر المالك'**
  String get accountsCannotBanOwner;

  /// No description provided for @accountsCannotBanSelf.
  ///
  /// In ar, this message translates to:
  /// **'لا يمكنك حظر نفسك'**
  String get accountsCannotBanSelf;

  /// No description provided for @accountsClose.
  ///
  /// In ar, this message translates to:
  /// **'إغلاق'**
  String get accountsClose;

  /// No description provided for @modePicturePuzzle.
  ///
  /// In ar, this message translates to:
  /// **'لغز ترتيب الصورة'**
  String get modePicturePuzzle;

  /// No description provided for @sectionPuzzleImages.
  ///
  /// In ar, this message translates to:
  /// **'صور الألغاز'**
  String get sectionPuzzleImages;

  /// No description provided for @puzzleImagesSubtitle.
  ///
  /// In ar, this message translates to:
  /// **'ارفع صور لغز ترتيب الصورة (3×3) وحدّد عنوان كل صورة ومستواها. الصور المفعّلة فقط تظهر في الجولات.'**
  String get puzzleImagesSubtitle;

  /// No description provided for @puzzleAddImage.
  ///
  /// In ar, this message translates to:
  /// **'إضافة صورة لغز'**
  String get puzzleAddImage;

  /// No description provided for @puzzleEditImage.
  ///
  /// In ar, this message translates to:
  /// **'تعديل صورة اللغز'**
  String get puzzleEditImage;

  /// No description provided for @puzzleImagesEmpty.
  ///
  /// In ar, this message translates to:
  /// **'لا توجد صور ألغاز بعد'**
  String get puzzleImagesEmpty;

  /// No description provided for @puzzleImageTitle.
  ///
  /// In ar, this message translates to:
  /// **'عنوان الصورة (مثال: برج المملكة)'**
  String get puzzleImageTitle;

  /// No description provided for @puzzleDifficultyEasy.
  ///
  /// In ar, this message translates to:
  /// **'سهل'**
  String get puzzleDifficultyEasy;

  /// No description provided for @puzzleDifficultyMedium.
  ///
  /// In ar, this message translates to:
  /// **'متوسط'**
  String get puzzleDifficultyMedium;

  /// No description provided for @puzzleDifficultyHard.
  ///
  /// In ar, this message translates to:
  /// **'صعب'**
  String get puzzleDifficultyHard;

  /// No description provided for @puzzleTimesUsed.
  ///
  /// In ar, this message translates to:
  /// **'استُخدمت {count} مرة'**
  String puzzleTimesUsed(int count);

  /// No description provided for @puzzleDeleteTitle.
  ///
  /// In ar, this message translates to:
  /// **'حذف صورة اللغز؟'**
  String get puzzleDeleteTitle;

  /// No description provided for @puzzleDeleteBody.
  ///
  /// In ar, this message translates to:
  /// **'لن تظهر هذه الصورة في الجولات القادمة.'**
  String get puzzleDeleteBody;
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
      <String>['ar'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
