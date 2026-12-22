// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appName => 'Nabby';

  @override
  String get cancel => 'إلغاء';

  @override
  String get ok => 'حسناً';

  @override
  String get homeSearchHint => 'ابحث أو أدخل user@host';

  @override
  String get newHost => 'خادم جديد';

  @override
  String get noHosts => 'أضف خادمك الأول';

  @override
  String get noHostsHelp =>
      'أضف اتصال SSH لفتح الطرفية أو تصفح الملفات عبر SFTP.';

  @override
  String get androidShell => 'صدفة Android';

  @override
  String get ubuntuLabel => 'أوبونتو';

  @override
  String get noFavorites => 'ضع نجمة على خادم ليظهر هنا.';

  @override
  String get noRecent => 'ستظهر هنا الخوادم التي تتصل بها.';

  @override
  String get favorites => 'المفضلة';

  @override
  String get recent => 'الأخيرة';

  @override
  String get ungrouped => 'بدون مجموعة';

  @override
  String openTabs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تبويب مفتوح',
      many: '$count تبويباً مفتوحاً',
      few: '$count تبويبات مفتوحة',
      two: 'تبويبان مفتوحان',
      one: 'تبويب واحد مفتوح',
      zero: 'لا توجد تبويبات مفتوحة',
    );
    return '$_temp0';
  }

  @override
  String connectedCount(int count) {
    return '$count متصل';
  }

  @override
  String get connect => 'اتصال';

  @override
  String get openSftp => 'فتح SFTP';

  @override
  String get edit => 'تعديل';

  @override
  String get addFavorite => 'إضافة إلى المفضلة';

  @override
  String get removeFavorite => 'إزالة من المفضلة';

  @override
  String get duplicate => 'نسخ';

  @override
  String get delete => 'حذف';

  @override
  String get lockedTitle => 'Nabby مقفل';

  @override
  String get lockedSubtitle => 'افتح القفل ببصمتك أو وجهك أو رمز الجهاز.';

  @override
  String get unlock => 'فتح القفل';

  @override
  String get language => 'اللغة';

  @override
  String get languageSystem => 'لغة النظام';

  @override
  String get security => 'الأمان';

  @override
  String get appLock => 'قفل التطبيق';

  @override
  String get appLockSubtitle =>
      'اطلب البصمة أو الوجه أو رمز الجهاز عند فتح Nabby';

  @override
  String get appLockUnsupported =>
      'اضبط قفل الشاشة على هذا الجهاز لاستخدام قفل التطبيق';

  @override
  String get sftpFiles => 'ملفات SFTP';

  @override
  String get paste => 'لصق';

  @override
  String get copySelection => 'نسخ المحدد';

  @override
  String get selectText => 'تحديد النص';

  @override
  String get selectAll => 'تحديد الكل';

  @override
  String get showKeyboard => 'إظهار لوحة المفاتيح';

  @override
  String get biggerFont => 'تكبير الخط';

  @override
  String get smallerFont => 'تصغير الخط';

  @override
  String get toggleExtraKeys => 'إظهار/إخفاء المفاتيح الإضافية';

  @override
  String get addPortForward => 'إضافة تمرير منفذ';

  @override
  String get clear => 'مسح';

  @override
  String get reconnect => 'إعادة الاتصال';

  @override
  String get duplicateTab => 'تكرار التبويب';

  @override
  String get closeTab => 'إغلاق التبويب';

  @override
  String get save => 'حفظ';

  @override
  String get close => 'إغلاق';

  @override
  String get done => 'تم';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get rename => 'إعادة تسمية';

  @override
  String get replace => 'استبدال';

  @override
  String get import => 'استيراد';

  @override
  String get export => 'تصدير';

  @override
  String get restore => 'استعادة';

  @override
  String get create => 'إنشاء';

  @override
  String get apply => 'تطبيق';

  @override
  String get remove => 'إزالة';

  @override
  String get forget => 'نسيان';

  @override
  String get go => 'انتقال';

  @override
  String get upload => 'رفع';

  @override
  String get discard => 'تجاهل';

  @override
  String get settings => 'الإعدادات';

  @override
  String get terminal => 'الطرفية';

  @override
  String get connection => 'الاتصال';

  @override
  String get authentication => 'المصادقة';

  @override
  String get password => 'كلمة المرور';

  @override
  String get passphrase => 'عبارة المرور';

  @override
  String get name => 'الاسم';

  @override
  String get host => 'الخادم';

  @override
  String get port => 'المنفذ';

  @override
  String get username => 'اسم المستخدم';

  @override
  String get dark => 'داكن';

  @override
  String get light => 'فاتح';

  @override
  String get system => 'النظام';

  @override
  String get all => 'الكل';

  @override
  String get none => 'بلا';

  @override
  String get remember => 'تذكر';

  @override
  String get sshKeys => 'مفاتيح SSH';

  @override
  String get quickConnect => 'اتصال سريع';

  @override
  String get localTerminal => 'الطرفية المحلية';

  @override
  String get linuxEnv => 'بيئة Linux';

  @override
  String get invalidAddress => 'عنوان غير صالح. استخدم user@host:port';

  @override
  String quickConnectFailed(String error) {
    return 'فشل الاتصال السريع: $error';
  }

  @override
  String noHostsMatch(String query) {
    return 'لا توجد خوادم تطابق \"$query\"';
  }

  @override
  String viaHost(String name) {
    return 'عبر $name';
  }

  @override
  String forwardCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تمرير',
      many: '$count تمريرة',
      few: '$count تمريرات',
      two: 'تمريرتان',
      one: 'تمريرة واحدة',
      zero: 'لا تمريرات',
    );
    return '$_temp0';
  }

  @override
  String get deleteHostTitle => 'حذف الخادم';

  @override
  String deleteHostConfirm(String name) {
    return 'حذف \"$name\"؟';
  }

  @override
  String hostCopyName(String name) {
    return '$name (نسخة)';
  }

  @override
  String get newTab => 'تبويب جديد';

  @override
  String get hosts => 'الخوادم';

  @override
  String get appearance => 'المظهر';

  @override
  String get terminalColorScheme => 'نظام ألوان الطرفية';

  @override
  String schemesAvailable(int count) {
    return '$count متاح';
  }

  @override
  String get fontSize => 'حجم الخط';

  @override
  String get font => 'الخط';

  @override
  String get systemMonospace => 'أحادي المسافة من النظام';

  @override
  String get cursor => 'المؤشر';

  @override
  String get cursorBlock => 'مربع';

  @override
  String get cursorUnderline => 'خط سفلي';

  @override
  String get cursorBar => 'عصا';

  @override
  String get linuxEnvSubtitle => 'Ubuntu مدمجة · تثبيت / فتح / إزالة';

  @override
  String get extraKeysBar => 'شريط المفاتيح الإضافية';

  @override
  String get extraKeysBarSubtitle => 'ESC, TAB, CTRL, ALT, الأسهم, مفاتيح F';

  @override
  String get keepScreenOn => 'إبقاء الشاشة مضاءة في الطرفية';

  @override
  String get vibrateOnBell => 'اهتزاز عند الجرس';

  @override
  String get warnOnMultilinePaste => 'تنبيه عند لصق عدة أسطر';

  @override
  String get confirmCloseTabs => 'تأكيد قبل إغلاق التبويبات المتصلة';

  @override
  String get scrollbackLines => 'أسطر السجل السابقة';

  @override
  String get stayConnectedInBackground => 'البقاء متصلاً في الخلفية';

  @override
  String get stayConnectedInBackgroundSubtitle =>
      'يعرض إشعاراً أثناء فتح الجلسات ليبقي Android عليها نشطة';

  @override
  String get knownHosts => 'الخوادم المعروفة';

  @override
  String savedHostKeys(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مفتاح خادم محفوظ',
      many: '$count مفتاح خادم محفوظاً',
      few: '$count مفاتيح خادم محفوظة',
      two: 'مفتاحا خادم محفوظان',
      one: 'مفتاح خادم واحد محفوظ',
      zero: 'لا توجد مفاتيح خادم محفوظة',
    );
    return '$_temp0';
  }

  @override
  String get data => 'البيانات';

  @override
  String get importFromTabby => 'استيراد من Tabby';

  @override
  String get importFromTabbySubtitle =>
      'اختر config.yaml من Tabby على الحاسوب (~/.config/tabby/config.yaml)';

  @override
  String get exportBackup => 'تصدير نسخة احتياطية';

  @override
  String get exportBackupSubtitle =>
      'الخوادم والخوادم المعروفة والإعدادات؛ المفاتيح الخاصة اختيارية (مشفرة)';

  @override
  String get restoreBackup => 'استعادة نسخة احتياطية';

  @override
  String get about => 'حول';

  @override
  String get aboutDescription =>
      'عميل SSH و SFTP لنظام Android، مستوحى من Tabby (tabby.sh).';

  @override
  String get checkForUpdates => 'التحقق من التحديثات';

  @override
  String get openSourceLicenses => 'تراخيص المصادر المفتوحة';

  @override
  String get noSshProfilesFound => 'لم يتم العثور على أي خادم SSH في هذا الملف';

  @override
  String importedProfiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم استيراد $count خادم SSH من Tabby.',
      many: 'تم استيراد $count خادم SSH من Tabby.',
      few: 'تم استيراد $count خوادم SSH من Tabby.',
      two: 'تم استيراد خادمَي SSH من Tabby.',
      one: 'تم استيراد خادم SSH واحد من Tabby.',
    );
    return '$_temp0';
  }

  @override
  String get passwordsAndKeysAgain =>
      'يجب إضافة كلمات المرور والمفاتيح مرة أخرى.';

  @override
  String importFailed(String error) {
    return 'فشل الاستيراد: $error';
  }

  @override
  String backupSavedWithKeys(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم حفظ النسخة الاحتياطية مع $count مفتاح مشفر',
      many: 'تم حفظ النسخة الاحتياطية مع $count مفتاحاً مشفراً',
      few: 'تم حفظ النسخة الاحتياطية مع $count مفاتيح مشفرة',
      two: 'تم حفظ النسخة الاحتياطية مع مفتاحين مشفرين',
      one: 'تم حفظ النسخة الاحتياطية مع مفتاح واحد مشفر',
    );
    return '$_temp0';
  }

  @override
  String get backupSaved =>
      'تم حفظ النسخة الاحتياطية (بدون كلمات المرور والمفاتيح)';

  @override
  String exportFailed(String error) {
    return 'فشل التصدير: $error';
  }

  @override
  String get exportBackupTitle => 'تصدير نسخة احتياطية';

  @override
  String get exportBackupHelp =>
      'يتم تصدير الخوادم والخوادم المعروفة والإعدادات. لا يتم تصدير كلمات المرور المحفوظة أبداً.';

  @override
  String get includePrivateKeys => 'تضمين المفاتيح الخاصة';

  @override
  String get includePrivateKeysSubtitle => 'مشفرة بعبارة مرور تختارها';

  @override
  String get backupPassphraseMin =>
      'عبارة مرور النسخة الاحتياطية (8 أحرف على الأقل)';

  @override
  String get repeatPassphrase => 'تكرار عبارة المرور';

  @override
  String get passphraseWarning =>
      'أي شخص يملك عبارة المرور هذه يمكنه استخدام مفاتيحك. لا يمكن استعادتها.';

  @override
  String get backupPassphrase => 'عبارة مرور النسخة الاحتياطية';

  @override
  String get wrongPassphrase => 'عبارة مرور خاطئة أو نسخة مفاتيح تالفة';

  @override
  String get hostKeyConflictsTitle => 'تعارض مفاتيح الخادم';

  @override
  String hostKeyConflictsMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count مفتاح خادم في النسخة الاحتياطية يختلف عن المحفوظ. استبداله؟',
      many:
          '$count مفتاح خادم في النسخة الاحتياطية يختلف عن المحفوظة. استبدالها؟',
      few:
          '$count مفاتيح خادم في النسخة الاحتياطية تختلف عن المحفوظة. استبدالها؟',
      two: 'مفتاحا خادم في النسخة الاحتياطية يختلفان عن المحفوظين. استبدالهما؟',
      one: 'مفتاح خادم واحد في النسخة الاحتياطية يختلف عن المحفوظ. استبداله؟',
    );
    return '$_temp0';
  }

  @override
  String keysRestored(int count) {
    return 'المفاتيح المستعادة: $count';
  }

  @override
  String keysAlreadyPresent(int count) {
    return 'المفاتيح الموجودة مسبقاً: $count';
  }

  @override
  String addedCount(int count) {
    return 'المضاف: $count';
  }

  @override
  String updatedCount(int count) {
    return 'المحدّث: $count';
  }

  @override
  String skippedDuplicateCount(int count) {
    return 'المتخطى (مكرر): $count';
  }

  @override
  String needKeyCount(int count) {
    return 'بحاجة إلى مفتاح: $count';
  }

  @override
  String hostKeysReplacedCount(int count) {
    return 'مفاتيح الخادم المستبدلة: $count';
  }

  @override
  String restoreDone(String summary) {
    return 'اكتملت الاستعادة: $summary';
  }

  @override
  String get nothingNew => 'لا شيء جديد';

  @override
  String restoreFailed(String error) {
    return 'فشلت الاستعادة: $error';
  }

  @override
  String get noSavedHostKeys => 'لا توجد مفاتيح خادم محفوظة';

  @override
  String get forgetHostKeyTitle => 'نسيان مفتاح الخادم';

  @override
  String forgetAllHostKeysConfirm(String host) {
    return 'نسيان كل المفاتيح المحفوظة لـ $host؟ سيُطلب منك التحقق منها في المرة القادمة.';
  }

  @override
  String forgetHostKeyConfirm(String type, String host) {
    return 'نسيان مفتاح $type لـ $host؟';
  }

  @override
  String forgetKey(String type) {
    return 'نسيان $type';
  }

  @override
  String get forgetAll => 'نسيان الكل';

  @override
  String get editHost => 'تعديل الخادم';

  @override
  String get nameOptional => 'الاسم (اختياري)';

  @override
  String get required => 'مطلوب';

  @override
  String get groupOptional => 'المجموعة (اختياري)';

  @override
  String get authAuto => 'تلقائي';

  @override
  String get authPassword => 'كلمة المرور';

  @override
  String get authKey => 'مفتاح';

  @override
  String get authInteractive => 'تفاعلي';

  @override
  String get savedPasswordHint =>
      'محفوظة بأمان. اتركها فارغة للإبقاء، أو اكتب لاستبدالها.';

  @override
  String get passwordHint =>
      'اختيارية. تُحفظ في Android Keystore. تُطلب عند الاتصال إذا كانت فارغة.';

  @override
  String get forgetSavedPassword => 'نسيان كلمة المرور المحفوظة';

  @override
  String get showPassword => 'إظهار كلمة المرور';

  @override
  String get hidePassword => 'إخفاء كلمة المرور';

  @override
  String get privateKey => 'المفتاح الخاص';

  @override
  String get selectKeyForKeyAuth => 'اختر مفتاحاً لمصادقة المفتاح';

  @override
  String get manageKeys => 'إدارة المفاتيح';

  @override
  String get jumpHostForwarding => 'خادم العبور والتمرير';

  @override
  String get jumpHost => 'خادم العبور (ProxyJump)';

  @override
  String get noneDirect => 'بلا (مباشر)';

  @override
  String get startupCommands => 'أوامر بدء التشغيل';

  @override
  String get startupCommandsHelp =>
      'تُرسل بعد تسجيل الدخول، أمر واحد في كل سطر';

  @override
  String get colorScheme => 'نظام الألوان';

  @override
  String get useGlobalDefault => 'استخدام الافتراضي العام';

  @override
  String get accentColor => 'لون التمييز';

  @override
  String get tagColor => 'لون الوسم';

  @override
  String get advanced => 'متقدم';

  @override
  String get keepalive => 'الإبقاء على الاتصال (ثانية، 0=إيقاف)';

  @override
  String get timeout => 'المهلة (ثانية)';

  @override
  String get portForward => 'تمرير المنفذ';

  @override
  String get forwardLocal => 'محلي';

  @override
  String get forwardRemote => 'بعيد';

  @override
  String get forwardSocks => 'SOCKS';

  @override
  String get forwardLocalHelp => 'الاستماع على هذا الهاتف والاتصال من الخادم.';

  @override
  String get forwardRemoteHelp => 'الاستماع على الخادم والاتصال من هذا الهاتف.';

  @override
  String get forwardDynamicHelp => 'وسيط SOCKS5 على هذا الهاتف عبر الخادم.';

  @override
  String get bindAddress => 'عنوان الربط';

  @override
  String get targetHost => 'الخادم الهدف';

  @override
  String get description => 'الوصف';

  @override
  String get removePortForward => 'إزالة تمرير المنفذ';

  @override
  String get generateKey => 'إنشاء مفتاح Ed25519 جديد';

  @override
  String get importFromFile => 'استيراد من ملف';

  @override
  String get pastePrivateKey => 'لصق المفتاح الخاص';

  @override
  String get keyName => 'اسم المفتاح';

  @override
  String get passphraseOptional => 'عبارة المرور (اختياري)';

  @override
  String get passphraseHelp =>
      'اتركها فارغة لعدم استخدام عبارة مرور. لا تُحفظ - ستُطلب منك عند الاتصال.';

  @override
  String get keyGeneratedHelp =>
      'تم إنشاء المفتاح. انسخ المفتاح العام إلى ~/.ssh/authorized_keys على خادمك.';

  @override
  String couldNotGenerateKey(String error) {
    return 'تعذر إنشاء المفتاح: $error';
  }

  @override
  String get keyPassphrase => 'عبارة مرور المفتاح';

  @override
  String get keyEncryptedHelp =>
      'هذا المفتاح مشفر. حدد \"تذكر\" لحفظ عبارة المرور بأمان.';

  @override
  String keyAlreadyImported(String name) {
    return 'المفتاح مستورد مسبقاً باسم \"$name\"';
  }

  @override
  String keyImported(String name) {
    return 'تم استيراد المفتاح \"$name\"';
  }

  @override
  String get couldNotImportKey =>
      'تعذر استيراد المفتاح: عبارة مرور خاطئة أو تنسيق غير مدعوم';

  @override
  String couldNotImportKeyError(String error) {
    return 'تعذر استيراد المفتاح: $error';
  }

  @override
  String get addKey => 'إضافة مفتاح';

  @override
  String get noKeysHelp =>
      'لا توجد مفاتيح بعد.\nأنشئ مفتاحاً جديداً أو استورد مفتاحاً موجوداً.\nتُحفظ المفاتيح الخاصة في Android Keystore.';

  @override
  String usedByHosts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'يستخدمه $count خادم',
      many: 'يستخدمه $count خادماً',
      few: 'تستخدمه $count خوادم',
      two: 'يستخدمه خادمان',
      one: 'يستخدمه خادم واحد',
      zero: 'غير مستخدم',
    );
    return '$_temp0';
  }

  @override
  String get publicKeyCopied => 'تم نسخ المفتاح العام';

  @override
  String get renameKey => 'إعادة تسمية المفتاح';

  @override
  String get deleteKeyTitle => 'حذف المفتاح';

  @override
  String deleteKeyConfirm(String name) {
    return 'حذف \"$name\"؟ ستفقد الخوادم التي تستخدمه مصادقة المفتاح.';
  }

  @override
  String get copyPublicKey => 'نسخ المفتاح العام';

  @override
  String get sharePublicKey => 'مشاركة المفتاح العام';

  @override
  String get removeUbuntu => 'إزالة Ubuntu';

  @override
  String get removeUbuntuTitle => 'إزالة Ubuntu؟';

  @override
  String get removeUbuntuMessage =>
      'سيؤدي هذا إلى حذف نظام Ubuntu المدمج من \$HOME/linux. لن تتأثر خوادم SSH ومفاتيحها.';

  @override
  String removeFailed(String error) {
    return 'فشلت الإزالة: $error';
  }

  @override
  String get ubuntuEmbedded => 'Ubuntu · مدمجة';

  @override
  String get linuxEnvDescription =>
      'شغّل Ubuntu داخل Nabby عبر بيئة proot خاصة (بنفس فكرة Termux `proot-distro login ubuntu`). تُحفظ الملفات تحت \$HOME/linux. تبقى جلسات SSH منفصلة.';

  @override
  String get openLinuxEnv => 'فتح بيئة Linux';

  @override
  String get installing => 'جارٍ التثبيت…';

  @override
  String get installUbuntu => 'تثبيت Ubuntu';

  @override
  String get linuxEnvInstallHelp =>
      'يأتي proot مع التطبيق. التثبيت الأول ينزّل نظام Ubuntu فقط إلى \$HOME/linux (حوالي 200–400 ميغابايت). تستأنف التنزيلات المخزنة مؤقتاً وتُبقي علاماتها. لا يتأثر SSH.';

  @override
  String get tips => 'نصائح';

  @override
  String get tipLocalTerminal =>
      'استخدم الطرفية المحلية لصدفة Android سريعة بدون Ubuntu.';

  @override
  String get tipLinuxEnvPersists =>
      'تحتفظ بيئة Linux بالحزم والملفات بعد إغلاق التبويب.';

  @override
  String get tipAptPackages =>
      'تحتاج حزم apt؟ افتح بيئة Linux ثم نفّذ apt update && apt install …';

  @override
  String get requirements => 'المتطلبات';

  @override
  String get ubuntuReady => 'Ubuntu جاهزة';

  @override
  String get setupFailed => 'فشل الإعداد';

  @override
  String get checking => 'جارٍ التحقق…';

  @override
  String get notInstalled => 'غير مثبتة';

  @override
  String get linuxEnvReadySubtitle =>
      'محفوظة في \$HOME/linux · اضغط فتح لتسجيل proot-distro login ubuntu';

  @override
  String get linuxEnvInstallSubtitle =>
      'ثبّت مرة واحدة (قابل للاستئناف). لا يتغير SSH أبداً.';

  @override
  String colorSchemesTitle(int count) {
    return 'أنظمة الألوان ($count)';
  }

  @override
  String get searchSchemes => 'البحث في الأنظمة';

  @override
  String get followAppScheme => 'اتبع نظام ألوان الطرفية للتطبيق';

  @override
  String get pasteMultipleLinesTitle => 'لصق عدة أسطر؟';

  @override
  String pasteMultipleLinesMessage(int count) {
    return 'أنت على وشك لصق $count أسطر. قد تُنفَّذ كأوامر.';
  }

  @override
  String get nothingSelected => 'لم يتم تحديد شيء. اضغط مطولاً لتحديد النص.';

  @override
  String get copied => 'تم النسخ';

  @override
  String disconnectFrom(String name) {
    return 'قطع الاتصال عن $name؟';
  }

  @override
  String get openNewTab => 'فتح تبويب جديد';

  @override
  String get androidShellSubtitle => 'صدفة Android · بأسلوب Termux';

  @override
  String get linuxEnvTabSubtitle => 'Ubuntu · تسجيل دخول proot-distro';

  @override
  String duplicateTabNamed(String name) {
    return 'تكرار \"$name\"';
  }

  @override
  String get noOpenSessions => 'لا توجد جلسات مفتوحة';

  @override
  String get dragToSelect => 'اسحب للتحديد';

  @override
  String cannotListPath(String path) {
    return 'تم الاتصال، لكن تعذر سرد $path';
  }

  @override
  String get connectionLost => 'انقطع الاتصال';

  @override
  String connectionLostWithError(String error) {
    return 'انقطع الاتصال: $error';
  }

  @override
  String cannotOpenPath(String path, String error) {
    return 'تعذر فتح $path: $error';
  }

  @override
  String savedTo(String path) {
    return 'تم الحفظ في $path';
  }

  @override
  String largeFileWarning(String size) {
    return 'ملف كبير ($size): يُحمَّل في الذاكرة للحفظ';
  }

  @override
  String savedFile(String name) {
    return 'تم حفظ $name';
  }

  @override
  String downloadFailed(String error) {
    return 'فشل التنزيل: $error';
  }

  @override
  String failedWithError(String error) {
    return 'فشل: $error';
  }

  @override
  String get cannotEditUnknownSize => 'تعذر التعديل: حجم الملف غير معروف';

  @override
  String get fileTooLargeToEdit =>
      'الملف كبير جداً للتعديل هنا (الحد 2 ميغابايت)';

  @override
  String cannotOpenFile(String error) {
    return 'تعذر فتح الملف: $error';
  }

  @override
  String get notTextFileBinary => 'ليس ملفاً نصياً (يحتوي بيانات ثنائية)';

  @override
  String get notTextFileUtf8 => 'ليس ملفاً نصياً (UTF-8 غير صالح)';

  @override
  String get overwriteTitle => 'استبدال';

  @override
  String fileExistsReplace(String name) {
    return '\"$name\" موجود مسبقاً. استبداله؟';
  }

  @override
  String uploadFailed(String name, String error) {
    return 'فشل رفع $name: $error';
  }

  @override
  String get newFolder => 'مجلد جديد';

  @override
  String get newFile => 'ملف جديد';

  @override
  String get permissionsOctal => 'الأذونات (ثماني)';

  @override
  String get invalidMode => 'نمط غير صالح';

  @override
  String folderTooDeep(String path) {
    return 'المجلد متداخل أعمق من المسموح: $path';
  }

  @override
  String cannotListWithError(String path, String error) {
    return 'تعذر سرد $path: $error';
  }

  @override
  String cannotDeleteWithError(String path, String error) {
    return 'تعذر حذف $path: $error';
  }

  @override
  String get kindLink => 'رابط';

  @override
  String get kindFolder => 'مجلد';

  @override
  String get kindFile => 'ملف';

  @override
  String deleteFolderConfirm(String name) {
    return 'حذف المجلد \"$name\" وكل ما بداخله؟';
  }

  @override
  String deleteFileConfirm(String kind, String name) {
    return 'حذف $kind \"$name\"؟';
  }

  @override
  String get someItemsNotDeleted => 'تعذر حذف بعض العناصر';

  @override
  String get downloadToNabby => 'تنزيل إلى Download/Nabby';

  @override
  String get openWithShare => 'فتح بواسطة / مشاركة';

  @override
  String get renameMove => 'إعادة تسمية / نقل';

  @override
  String get permissions => 'الأذونات';

  @override
  String get copyPath => 'نسخ المسار';

  @override
  String get pathCopied => 'تم نسخ المسار';

  @override
  String get upOneFolder => 'إلى المجلد الأعلى';

  @override
  String get closeSftp => 'إغلاق SFTP';

  @override
  String get home => 'الرئيسية';

  @override
  String get goToPath => 'الانتقال إلى مسار';

  @override
  String get emptyFolder => 'هذا المجلد فارغ';

  @override
  String get showHiddenFiles => 'إظهار الملفات المخفية';

  @override
  String get sortByName => 'الترتيب بالاسم';

  @override
  String get sortBySize => 'الترتيب بالحجم';

  @override
  String get sortByDate => 'الترتيب بالتاريخ';

  @override
  String get copyCurrentPath => 'نسخ المسار الحالي';

  @override
  String get discardChangesTitle => 'تجاهل التغييرات؟';

  @override
  String get discardChangesMessage => 'لديك تغييرات غير محفوظة.';

  @override
  String get saved => 'تم الحفظ';

  @override
  String saveFailed(String error) {
    return 'فشل الحفظ: $error';
  }

  @override
  String get hostKeyChangedTitle => 'تغيّر مفتاح الخادم!';

  @override
  String get unknownHostKeyTitle => 'مفتاح خادم غير معروف';

  @override
  String get hostKeyChangedWarning =>
      'يختلف مفتاح الخادم عن المفتاح المحفوظ سابقاً. قد يكون شخص ما يعترض اتصالك (هجوم وسيط)، أو أُعيد تثبيت الخادم. تابع فقط إذا كنت تعرف سبب التغيير.';

  @override
  String hostLabel(String host) {
    return 'الخادم: $host';
  }

  @override
  String keyTypeLabel(String type) {
    return 'نوع المفتاح: $type';
  }

  @override
  String get fingerprintLabel => 'البصمة:';

  @override
  String get previouslySavedLabel => 'المحفوظ سابقاً:';

  @override
  String get acceptOnce => 'قبول مرة واحدة';

  @override
  String get acceptAndSave => 'قبول وحفظ';

  @override
  String get reject => 'رفض';

  @override
  String get passwordMustNotBeEmpty => 'يجب ألا تكون كلمة المرور فارغة';

  @override
  String get passwordsDoNotMatch => 'كلمتا المرور غير متطابقتين';

  @override
  String get changePasswordTitle => 'تغيير كلمة المرور';

  @override
  String get currentPassword => 'كلمة المرور الحالية';

  @override
  String get newPassword => 'كلمة المرور الجديدة';

  @override
  String get confirmNewPassword => 'تأكيد كلمة المرور الجديدة';

  @override
  String get change => 'تغيير';

  @override
  String get confirmItIsYou => 'أكّد أنك أنت';
}
