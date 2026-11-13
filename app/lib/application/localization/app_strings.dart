import 'package:flutter/material.dart';
import '../../domain/connection/connection_phase.dart';

enum AppLanguage {
  fa,
  en;

  bool get isRtl => this == AppLanguage.fa;
  TextDirection get textDirection =>
      this == AppLanguage.fa ? TextDirection.rtl : TextDirection.ltr;
  Locale get locale =>
      this == AppLanguage.fa ? const Locale('fa') : const Locale('en');

  String get code => this == AppLanguage.fa ? 'fa' : 'en';

  static AppLanguage fromCode(String? code,
      {AppLanguage fallback = AppLanguage.fa}) {
    if (code == null) return fallback;
    return code.trim().toLowerCase().startsWith('en')
        ? AppLanguage.en
        : (code.trim().toLowerCase().startsWith('fa')
            ? AppLanguage.fa
            : fallback);
  }
}

/// Complete bilingual (Persian / English) string dictionary for Speedll Connect.
class AppStrings {
  const AppStrings(this.language);

  final AppLanguage language;
  bool get isFa => language == AppLanguage.fa;

  // Header & Connection Status
  String get securedConnectionHeader =>
      isFa ? 'اتصال امن' : 'SECURED CONNECTION';
  String get connectionStatusTitle =>
      isFa ? 'وضعیت اتصال' : 'Connection Status';

  String statusLabel(ConnectionPhase phase) {
    if (isFa) {
      return switch (phase) {
        ConnectionPhase.connected => 'متصل شد',
        ConnectionPhase.connecting => 'در حال اتصال...',
        ConnectionPhase.preparing => 'در حال آماده‌سازی...',
        ConnectionPhase.reconnecting => 'تلاش مجدد اتصال...',
        ConnectionPhase.disconnecting => 'در حال قطع اتصال...',
        ConnectionPhase.failed => 'خطا در برقراری اتصال',
        ConnectionPhase.disconnected => 'قطع شده',
      };
    }
    return switch (phase) {
      ConnectionPhase.connected => 'CONNECTED',
      ConnectionPhase.connecting => 'CONNECTING...',
      ConnectionPhase.preparing => 'PREPARING...',
      ConnectionPhase.reconnecting => 'RECONNECTING...',
      ConnectionPhase.disconnecting => 'DISCONNECTING...',
      ConnectionPhase.failed => 'CONNECTION FAILED',
      ConnectionPhase.disconnected => 'DISCONNECTED',
    };
  }

  // Ping & Location
  String get livePingLabel => isFa ? 'پینگ لحظه‌ای' : 'Live Ping';
  String pingMsValue(int? ms) {
    if (ms == null) return isFa ? '— ms' : '— ms';
    if (ms < 0) return isFa ? 'بدون پاسخ' : 'Timeout';
    return '$ms ms';
  }

  String get testingPing => isFa ? 'در حال تست پینگ...' : 'Testing ping...';
  String get testAllPings => isFa ? 'تست پینگ همه' : 'Ping All';
  String get sortByPing => isFa ? 'مرتب‌سازی پینگ' : 'Sort by Ping';
  String get subscriptionInfoBadge =>
      isFa ? 'اطلاعات اشتراک' : 'Subscription Info';
  String get pingingAllCompletedToast => isFa
      ? 'تست پینگ تمامی کانفیگ‌ها انجام شد.'
      : 'Ping test completed for all configs.';

  // Profiles & Smart Mode (replacing "موقعیت سرور")
  String get profilesTitle => isFa ? 'پروفایل‌ها' : 'Profiles';
  String get myProfilesTitle => isFa ? 'پروفایل‌های من' : 'My Profiles';
  String get viewConfigsLabel => isFa ? 'مشاهده کانفیگ‌ها' : 'View Configs';
  String get hideConfigsLabel => isFa ? 'بستن کانفیگ‌ها' : 'Hide Configs';
  String get selectAction => isFa ? 'انتخاب' : 'Select';
  String get activeStatus => isFa ? 'فعال' : 'Active';
  String get deleteSubscriptionTitle =>
      isFa ? 'حذف اشتراک' : 'Delete Subscription';
  String deleteSubscriptionPrompt(String name) => isFa
      ? 'آیا از حذف اشتراک «$name» و تمامی کانفیگ‌های آن مطمئن هستید؟'
      : 'Are you sure you want to delete "$name" and all its servers?';
  String get confirmDelete => isFa ? 'حذف قطعی' : 'Delete';
  String get cancelAction => isFa ? 'انصراف' : 'Cancel';
  String get closeAction => isFa ? 'بستن' : 'Close';
  String get manualConfigsSectionTitle =>
      isFa ? 'کانفیگ‌های دستی / تکی' : 'Manual Configs';
  String get clearManualConfigsPrompt => isFa
      ? 'آیا از حذف تمامی کانفیگ‌های دستی مطمئن هستید؟'
      : 'Are you sure you want to delete all manual configs?';
  String get allProfilesHeader =>
      isFa ? 'همه کانفیگ‌ها و پروفایل‌ها' : 'All Profiles & Configs';
  String get smartModeTitle =>
      isFa ? 'حالت هوشمند (اتوماتیک)' : 'Smart Mode (Auto Select)';
  String get smartModeSubtitle => isFa
      ? 'انتخاب خودکار سریع‌ترین سرور بر اساس کمترین پینگ'
      : 'Automatically selects fastest server with lowest ping';
  String get smartBadge => isFa ? 'هوشمند' : 'SMART';
  String get manualBadge => isFa ? 'دستی' : 'MANUAL';
  String get selectProfilePrompt => isFa ? 'انتخاب پروفایل' : 'Select Profile';
  String get noProfilesYet =>
      isFa ? 'هنوز سروری اضافه نشده است' : 'No server profiles added yet';
  String get searchProfilesHint => isFa
      ? 'جستجوی نام سرور، کشور یا پروتکل...'
      : 'Search profile, country or protocol...';
  String get switchedWhileConnectedToast => isFa
      ? 'سرور در حین اتصال با موفقیت تعویض شد.'
      : 'Active server switched seamlessly.';

  // Import & Subscription
  String get addSubscriptionOrConfig =>
      isFa ? 'افزودن اشتراک یا کانفیگ' : 'Add Subscription or Config';
  String get scanQrWithCamera =>
      isFa ? 'اسکن بارکد QR با دوربین' : 'Scan QR Code with Camera';
  String get refreshSubscriptionsTooltip =>
      isFa ? 'به‌روزرسانی اشتراک‌ها' : 'Refresh Subscriptions';
  String get subscriptionsUpdatedToast => isFa
      ? 'اشتراک‌ها با موفقیت به‌روزرسانی شدند.'
      : 'Subscriptions updated successfully.';
  String get subscriptionsUpdateFailedToast => isFa
      ? 'خطا در به‌روزرسانی اشتراک‌ها.'
      : 'Failed to update subscriptions.';
  String get subscriptionLabel => isFa ? 'اشتراک' : 'Subscription';

  // Subscription Usage Card
  String get subscriptionUsageActive =>
      isFa ? 'اشتراک فعال' : 'Active Subscription';
  String get subscriptionUsageUsed => isFa ? 'حجم مصرف‌شده' : 'Data Used';
  String get subscriptionUsageRemaining =>
      isFa ? 'حجم باقی‌مانده' : 'Data Left';
  String get subscriptionUsageDaysLeft => isFa ? 'روز باقی‌مانده' : 'Days Left';
  String get subscriptionUsageExpiry => isFa ? 'تاریخ انقضا' : 'Expires';
  String get subscriptionUsageNoData => isFa
      ? 'برای نمایش دقیق حجم و روز، اشتراک را به‌روزرسانی کنید.'
      : 'Refresh the subscription to load usage and expiry details.';
  String get subscriptionUsageExpired => isFa ? 'منقضی شده' : 'Expired';
  String get subscriptionUsageUnlimited => isFa ? 'نامحدود' : 'Unlimited';
  String get subscriptionUsageToday => isFa ? 'امروز' : 'Today';

  // Bottom Navigation
  String get navHome => isFa ? 'خانه' : 'Home';
  String get navProfiles => isFa ? 'پروفایل‌ها' : 'Profiles';
  String get navStatistics => isFa ? 'آمار' : 'Statistics';
  String get navSettings => isFa ? 'تنظیمات' : 'Settings';

  // Statistics Screen
  String get statisticsHeader => isFa ? 'آمار و وضعیت' : 'STATISTICS';
  String get downloadLabel => isFa ? 'دریافت (Download)' : 'Download';
  String get uploadLabel => isFa ? 'ارسال (Upload)' : 'Upload';
  String get connectionDetailsHeader =>
      isFa ? 'جزئیات اتصال' : 'Connection Details';
  String get countryLabel => isFa ? 'کشور و موقعیت' : 'Country';
  String get protocolAndModeLabel => isFa ? 'پروتکل و حالت' : 'Protocol & Mode';
  String get routingModeLabel => isFa ? 'حالت مسیریابی' : 'Routing Mode';
  String get routingIranBypassValue =>
      isFa ? 'مستقیم برای .ir و LAN' : 'Bypass .ir & LAN';
  String get routingDomesticBypassValue => isFa
      ? 'مستقیم برای دامنه‌های داخلی و LAN'
      : 'Bypass domestic domains & LAN';
  String get routingGlobalValue =>
      isFa ? 'تونل کامل (Global)' : 'Global Tunnel';

  // Settings Screen ()
  String get settingsHeader => isFa ? 'تنظیمات' : 'SETTINGS';
  String get generalSectionTitle =>
      isFa ? 'ظاهر و زبان' : 'Appearance & Language';
  String get appearanceSectionTitle =>
      isFa ? 'ظاهر و زبان' : 'Appearance & Language';
  String get connectionSectionTitle =>
      isFa ? 'اتصال و سرورها' : 'Connection & Servers';
  String get networkAndCoreSectionTitle =>
      isFa ? 'شبکه، هسته و پایداری' : 'Network, Core & Stability';
  String get systemVpnSettingsTitle =>
      isFa ? 'تنظیمات Always-on VPN سیستم اندروید' : 'Android System VPN Settings';
  String get systemVpnSettingsSubtitle => isFa
      ? 'فعال‌سازی Kill Switch در سطح سیستم‌عامل برای جلوگیری از هرگونه نشت'
      : 'Enable OS-level Kill Switch to block non-VPN traffic completely';
  String get languageSettingTitle => isFa ? 'زبان برنامه' : 'App Language';
  String get languagePersian => 'فارسی (Persian)';
  String get languageEnglish => 'English (انگلیسی)';
  String get themeSettingTitle =>
      isFa ? 'تم و رنگ‌بندی برنامه' : 'App Theme Palette';
  String get themeSettingSubtitle => isFa
      ? 'انتخاب پوسته دلخواه (بنفش، دارک، فیروزه‌ای، سبز، آبی، لایت)'
      : 'Choose theme (Purple, Dark, Cyan, Green, Blue, Light)';
  String get smartSelectionSectionTitle =>
      isFa ? 'حالت اتصال و انتخاب سرور' : 'Connection & Server Selection';
  String get enableSmartModeSetting =>
      isFa ? 'انتخاب هوشمند سرور (Smart Mode)' : 'Smart Auto Server Selection';
  String get routingSectionTitle =>
      isFa ? 'مسیریابی و قوانین منطقه' : 'Routing & Region Rules';
  String get regionPresetTitle =>
      isFa ? 'منطقه و مسیریابی داخلی' : 'Region & Domestic Routing';
  String get regionAutoDetect => isFa ? 'تشخیص خودکار' : 'Auto Detect';
  String get regionIran => isFa ? 'ایران' : 'Iran';
  String get regionChina => isFa ? 'چین' : 'China';
  String get regionRussia => isFa ? 'روسیه' : 'Russia';
  String get regionGlobal => isFa ? 'جهانی' : 'Global';
  String get currentRegionLabel => isFa ? 'منطقه فعال' : 'Active Region';
  String regionDetectedToast(String label) => isFa
      ? 'منطقه $label تشخیص داده شد و قوانین مسیریابی اعمال شد.'
      : '$label region detected and routing rules applied.';
  String get bypassChinaDomainsTitle => isFa
      ? 'عبور مستقیم سایت‌ها و سرویس‌های چین'
      : 'Bypass Chinese Domestic Sites';
  String get bypassChinaDomainsSubtitle => isFa
      ? 'دسترسی مستقیم به دامنه‌ها و IPهای چین هنگام فعال بودن تونل'
      : 'Route Chinese domains and IP ranges directly while connected';
  String get bypassRussiaDomainsTitle => isFa
      ? 'عبور مستقیم سایت‌ها و سرویس‌های روسیه'
      : 'Bypass Russian Domestic Sites';
  String get bypassRussiaDomainsSubtitle => isFa
      ? 'دسترسی مستقیم به دامنه‌ها و IPهای روسیه هنگام فعال بودن تونل'
      : 'Route Russian domains and IP ranges directly while connected';
  String get bypassDomesticGlobalTitle =>
      isFa ? 'مسیریابی داخلی غیرفعال است' : 'Domestic Routing Disabled';
  String get bypassDomesticGlobalSubtitle => isFa
      ? 'برای فعال‌سازی، یکی از منطقه‌های ایران، چین یا روسیه را انتخاب کنید.'
      : 'Select Iran, China, or Russia to enable domestic bypass.';
  String get presetIranSplit =>
      isFa ? 'ایران (.ir + LAN مستقیم)' : 'Iran (.ir + LAN)';
  String get presetGlobalTunnel =>
      isFa ? 'تونل کامل (Global)' : 'Global Tunnel';
  String get presetLanOnly => isFa ? 'فقط شبکه محلی (LAN)' : 'LAN Only';
  String get bypassIranDomainsTitle => isFa
      ? 'عبور مستقیم سایت‌ها و بانک‌های داخلی (.ir)'
      : 'Bypass Domestic (.ir) Domains';
  String get bypassIranDomainsSubtitle => isFa
      ? 'باز شدن مستقیم سایت‌های .ir بدون نیاز به قطع VPN'
      : 'Route .ir websites directly without disconnecting VPN';
  String get bypassLanTitle => isFa
      ? 'عبور مستقیم شبکه محلی (LAN / Private IP)'
      : 'Bypass Local Network (LAN)';
  String get bypassLanSubtitle => isFa
      ? 'دسترسی مستقیم به مودم و دستگاه‌های شبکه خانگی'
      : 'Allow direct access to local router and LAN devices';
  String get customDirectRulesTitle =>
      isFa ? 'دامنه‌ها و IPهای مستقیم سفارشی' : 'Custom Direct Domains & IPs';
  String get dnsAndCoreSectionTitle =>
      isFa ? 'تنظیمات پیشرفته هسته و DNS' : 'Advanced Core & DNS';
  String get remoteDnsTitle =>
      isFa ? 'سرور DNS راه دور (Remote DNS)' : 'Remote DNS Server';
  String get directDnsTitle =>
      isFa ? 'سرور DNS مستقیم (Direct DNS)' : 'Direct DNS Server';
  String get manualDnsTitle => isFa ? 'DNS دستی' : 'Manual DNS';
  String get manualDnsHint => isFa
      ? 'آدرس IP سرور DNS را وارد کنید (مثال: 178.22.122.100)'
      : 'Enter the DNS server IP address (e.g. 178.22.122.100)';
  String get manualDnsInvalid => isFa
      ? 'آدرس DNS معتبر نیست؛ یک IP معتبر وارد کنید.'
      : 'Invalid DNS address; enter a valid IP.';
  String get manualDnsSaved =>
      isFa ? 'سرور DNS دستی ذخیره شد.' : 'Manual DNS server saved.';
  String get trafficSniffingTitle =>
      isFa ? 'تشخیص هوشمند ترافیک (Sniffing)' : 'Traffic Sniffing';
  String get trafficSniffingSubtitle => isFa
      ? 'تشخیص دامنه واقعی برای مسیریابی دقیق و جلوگیری از نشت DNS'
      : 'Detects domain names from traffic for accurate routing';
  String get enableIpv6Title =>
      isFa ? 'پشتیبانی از IPv6' : 'IPv6 Support';
  String get enableIpv6Subtitle => isFa
      ? 'اولویت IPv6 در اتصال، DNS و نمایش IP (پیش‌فرض خاموش)'
      : 'Prefer IPv6 for tunnel, DNS, and server IP display (off by default)';
  String get enableMuxTitle => isFa
      ? 'تجمیع اتصالات (Multiplex / Mux)'
      : 'Connection Multiplexing (Mux)';
  String get enableMuxSubtitle => isFa
      ? 'کاهش تاخیر دست‌دهی در اتصالات چندگانه'
      : 'Reduces latency across concurrent streams';
  String get killSwitchTitle =>
      isFa ? 'قطع اضطراری ترافیک (Kill Switch)' : 'Kill Switch';
  String get killSwitchSubtitle => isFa
      ? 'در صورت قطع ناگهانی هسته، ترافیک تا قطع یا اتصال مجدد مسدود می‌ماند'
      : 'Blocks traffic if the core crashes until you disconnect or reconnect';
  String get subscriptionsSectionTitle =>
      isFa ? 'مدیریت اشتراک‌ها و کانفیگ‌ها' : 'Subscriptions & Profiles';
  String get savedSubscriptionsHeader =>
      isFa ? 'لینک‌های اشتراک ثبت‌شده' : 'Saved Subscription Links';
  String get noSavedSubscriptions => isFa
      ? 'هنوز لینک اشتراکی ثبت نشده است'
      : 'No subscription links saved yet';
  String get clearAllProfilesTitle =>
      isFa ? 'پاک‌سازی همه پروفایل‌ها' : 'Clear All Profiles';
  String get clearAllProfilesClearedToast =>
      isFa ? 'تمامی پروفایل‌ها پاک‌سازی شدند.' : 'All profiles cleared.';
  String get copyDiagnosticsTitle => isFa
      ? 'کپی گزارش وضعیت و عیب‌یابی (Sanitized)'
      : 'Copy Diagnostic Status Report';
  String get diagnosticsCopiedToast => isFa
      ? 'گزارش وضعیت در کلیپ‌بورد کپی شد.'
      : 'Diagnostic status copied to clipboard.';
  String get aboutSectionTitle =>
      isFa ? 'درباره برنامه و اطلاعات نسخه' : 'About & Version Info';
  String get appVersionLabel => isFa ? 'نسخه داخلی برنامه' : 'App Version';
  String get coreEngineLabel => isFa ? 'موتور هسته' : 'Core Engine';
  String get coreStatusFooter => isFa
      ? 'هسته متصل: sing-box · آماده اتصال واقعی'
      : 'Connected Core: sing-box · Ready for Real Tunnel';

  // First-Launch Language Onboarding Dialog
  String get onboardingTitle => 'انتخاب زبان برنامه / Choose Language';
  String get onboardingSubtitle => isFa
      ? 'زبان پیش‌فرض بر اساس زبان گوشی شما تشخیص داده شد. لطفاً زبان مورد نظر خود را تایید یا انتخاب کنید:'
      : 'Default language was detected from your device. Please confirm or choose your preferred language:';
  String get confirmAndContinue =>
      isFa ? 'تایید و ورود به برنامه' : 'Confirm & Continue';
  String get detectedFromDeviceBadge =>
      isFa ? 'تشخیص از زبان گوشی' : 'Detected from device';

  // First-Launch Theme Onboarding Dialog
  String get themeOnboardingTitle =>
      isFa ? 'انتخاب تم پیش‌فرض برنامه' : 'Choose Default Theme';
  String get themeOnboardingSubtitle => isFa
      ? 'تم و رنگ‌بندی پیش‌فرض برنامه را انتخاب کنید (هر زمان از بخش تنظیمات قابل تغییر است):'
      : 'Choose your default app theme palette (you can change it anytime in Settings):';

  // Copy, QR & Share Actions
  String get copyConfigTooltip => isFa ? 'کپی لینک کانفیگ' : 'Copy Config Link';
  String get copySubscriptionTooltip =>
      isFa ? 'کپی لینک اشتراک' : 'Copy Subscription Link';
  String get shareQrTooltip =>
      isFa ? 'بارکد QR و اشتراک‌گذاری' : 'QR Code & Share';
  String get configCopiedToast =>
      isFa ? 'لینک کانفیگ در کلیپ‌بورد کپی شد.' : 'Config link copied.';
  String get subscriptionLinkCopiedToast => isFa
      ? 'لینک اشتراک در کلیپ‌بورد کپی شد.'
      : 'Subscription link copied.';
  String get configExportUnavailableToast => isFa
      ? 'امکان ساخت لینک اشتراک برای این کانفیگ وجود ندارد.'
      : 'Cannot export share link for this config.';
  String get qrShareSubscriptionTitle =>
      isFa ? 'اشتراک‌گذاری لینک اشتراک' : 'Share Subscription Link';
  String get qrShareConfigTitle =>
      isFa ? 'اشتراک‌گذاری کانفیگ' : 'Share Server Config';
  String get copyLinkAction => isFa ? 'کپی لینک' : 'Copy Link';
  String get shareLinkAction => isFa ? 'اشتراک‌گذاری' : 'Share';
  String get qrUnavailableFallback => isFa
      ? 'پیش‌نمایش بارکد روی این پلتفرم در دسترس نیست؛ از دکمه کپی استفاده کنید.'
      : 'QR preview is unavailable on this platform; please use Copy Link.';

  // Enhanced Statistics & Battery Settings
  String get sessionTotalPrefix => isFa ? 'مجموع' : 'Total';
  String get connectedDurationTitle =>
      isFa ? 'ساعت و مدت اتصال' : 'Session Time';
  String get noActiveTrafficHint => isFa
      ? 'برای ثبت سرعت لحظه‌ای و نمودار زمانی متصل شوید'
      : 'Connect to record live throughput & session timeline';
  String get batteryOptimizationTitle =>
      isFa ? 'بهینه‌سازی باتری اندروید' : 'Android Battery Optimization';
  String get batteryOptimizationSubtitle => isFa
      ? 'برای جلوگیری از قطع شدن در خواب، روی «بدون محدودیت» تنظیم کنید'
      : 'Set to Unrestricted to prevent Doze disconnections';
  String get batteryUnrestrictedBadge =>
      isFa ? 'بدون محدودیت' : 'Unrestricted';
  String get batteryRestrictedBadge => isFa ? 'محدودشده' : 'Restricted';
  String get batteryBgRestrictedBadge =>
      isFa ? 'محدودیت پس‌زمینه!' : 'Bg Restricted!';
  String get batteryDataSaverBadge =>
      isFa ? 'محدودیت دیتا!' : 'Data Restricted!';
  String get powerGuideTitle => isFa
      ? 'بهینه‌سازی باتری و فعالیت پس‌زمینه'
      : 'Battery & Background Settings';
  String powerGuideBody({
    required bool ignoringBattery,
    required bool backgroundRestricted,
    required bool dataSaverRestricted,
  }) {
    if (isFa) {
      final statusLines = <String>[
        '• معافیت بهینه‌سازی باتری: ${ignoringBattery ? "فعال (بدون محدودیت)" : "غیرفعال (ممکن است در خواب متوقف شود)"}',
        '• محدودیت فعالیت پس‌زمینه اندروید: ${backgroundRestricted ? "فعال! (علت قطع ارتباط در خواب موبایل)" : "آزاد"}',
        '• محدودیت دیتای پس‌زمینه (Data Saver): ${dataSaverRestricted ? "فعال! (دیتای موبایل در پس‌زمینه مسدود می‌شود)" : "آزاد"}',
      ].join('\n');
      return '$statusLines\n\nبرای جلوگیری از قطع شدن اینترنت در زمان قفل صفحه روی گوشی‌های شیائومی (MIUI / HyperOS) و سامسونگ:\n۱. در تنظیمات باتری برنامه، گزینه «بدون محدودیت / No restrictions» را انتخاب کنید.\n۲. در تنظیمات برنامه (App Info)، دسترسی «داده پس‌زمینه / Allow background data usage» را روشن نگه دارید.\n\nنکته: برنامه هنگام بیدار شدن صفحه و باز کردن قفل، سوکت‌های خواب‌رفته را به‌صورت خودکار بازیابی می‌کند.';
    }
    final statusLines = <String>[
      '• Battery Optimization Exemption: ${ignoringBattery ? "Unrestricted" : "Optimized (may sleep)"}',
      '• OS Background Restriction: ${backgroundRestricted ? "RESTRICTED (kills mobile sockets on screen off)" : "Allowed"}',
      '• Background Data Saver: ${dataSaverRestricted ? "ENABLED (blocks background cellular sockets)" : "Allowed"}',
    ].join('\n');
    return '$statusLines\n\nTo prevent stalled traffic after screen-off on Xiaomi (MIUI/HyperOS) & Samsung (OneUI):\n1. Set App Battery Usage to "Unrestricted / No restrictions".\n2. In App Info -> Mobile Data, enable "Allow background data usage".\n\nNote: Speedll Connect also automatically resets stale sleep sockets when the screen wakes or unlocks.';
  }

  String get openBatterySettingsButton =>
      isFa ? 'تنظیمات باتری اندروید' : 'Battery Optimization Settings';
  String get openAppSettingsButton => isFa
      ? 'تنظیمات برنامه (شیائومی / سامسونگ)'
      : 'App Info (Xiaomi / Samsung)';
  String get openDataSaverButton =>
      isFa ? 'آزادسازی دیتای پس‌زمینه' : 'Allow Background Data';

  // About Us, Updates, Legal & Reset Settings
  String get aboutUsTitle => isFa ? 'درباره ما' : 'About Us';
  String get aboutUsSubtitle => isFa
      ? 'نسخه برنامه و هسته، شرایط استفاده، حریم خصوصی، مجوزها، کد منبع و تلگرام'
      : 'App & core version, Terms, Privacy, Licenses, Source & Telegram';
  String get appUpdateTitle => isFa ? 'به‌روزرسانی برنامه' : 'App Update';
  String get appUpdateSubtitle => isFa
      ? 'بررسی انتشار نسخه جدید از گیت‌هاب'
      : 'Check official GitHub Releases for new versions';
  String get checkingUpdatesLabel =>
      isFa ? 'در حال بررسی نسخه جدید...' : 'Checking for updates...';
  String updateAvailableTitle(String version) => isFa
      ? 'نسخه جدید $version منتشر شد'
      : 'Update $version Available';
  String updateAvailableBody(String current, String latest) => isFa
      ? 'نسخه فعلی شما: $current\nجدیدترین نسخه رسمی: $latest'
      : 'Installed version: $current\nLatest official release: $latest';
  String get upToDateTitle => isFa ? 'برنامه به‌روز است' : 'You Are Up to Date';
  String upToDateBody(String version) => isFa
      ? 'شما هم‌اکنون از آخرین نسخه رسمی ($version) استفاده می‌کنید.'
      : 'You are currently running the latest official release ($version).';
  String get noPublishedReleaseTitle =>
      isFa ? 'انتشار عمومی جدیدی ثبت نشده است' : 'No Published Release Yet';
  String get noPublishedReleaseBody => isFa
      ? 'هنوز فایل نصب جدیدی در بخش Releases مخزن منتشر نشده است. می‌توانید صفحه انتشارها را در مرورگر بررسی کنید.'
      : 'No public release package was found on GitHub Releases yet. You can open the Releases page directly.';
  String get updateCheckFailedTitle =>
      isFa ? 'خطا در بررسی به‌روزرسانی' : 'Update Check Failed';
  String get updateCheckFailedBody => isFa
      ? 'امکان دریافت اطلاعات نسخه از گیت‌هاب وجود نداشت. اتصال اینترنت را بررسی کنید یا صفحه انتشارها را باز کنید.'
      : 'Could not reach GitHub Releases. Please verify your internet connection or open the Releases page.';
  String get downloadUpdateButton =>
      isFa ? 'دریافت از گیت‌هاب' : 'Download from GitHub';
  String get openReleasesButton =>
      isFa ? 'صفحه انتشارها (GitHub)' : 'Open Releases Page';
  String get recheckUpdatesButton => isFa ? 'بررسی مجدد' : 'Check Again';
  String get appTagline => isFa
      ? 'کلاینت مدرن و متمرکز بر حریم خصوصی مبتنی بر هسته sing-box'
      : 'Modern, privacy-focused VPN client powered by sing-box';
  String get versionAndUpdateSection =>
      isFa ? 'نسخه و به‌روزرسانی' : 'Version & Updates';
  String get legalAndPrivacySection =>
      isFa ? 'قوانین، حریم خصوصی و مجوزها' : 'Legal, Privacy & Licenses';
  String get sourceAndCommunitySection =>
      isFa ? 'کد منبع و راه‌های ارتباطی' : 'Source Code & Community';
  String get termsOfServiceTitle =>
      isFa ? 'شرایط استفاده از خدمات' : 'Terms of Service';
  String get termsOfServiceBody => isFa
      ? '۱. Speedll Connect صرفاً یک کلاینت نرم‌افزاری مدیریت اتصال شبکه است و هیچ سرور یا اشتراک پیش‌فرضی از طرف سازنده ارائه نمی‌شود.\n\n۲. مسئولیت تهیه، اعتبار و انطباق استفاده از کانفیگ‌ها و لینک‌های اشتراک واردشده با قوانین جاری بر عهده کاربر است.\n\n۳. نرم‌افزار «همان‌گونه که هست» (As-Is) و بدون تضمین پایداری سرورهای شخص ثالث ارائه می‌شود؛ با این حال تیم توسعه متعهد به بهبود مداوم امنیت و کیفیت برنامه است.\n\n۴. حقوق مالکیت معنوی هسته‌ها و کتابخانه‌های متن‌باز متعلق به نویسندگان اصلی آن‌هاست.'
      : '1. Speedll Connect is strictly a client-side tunnel manager and does not bundle, operate, or sell any default VPN servers or subscriptions.\n\n2. Users are solely responsible for the configuration links and subscriptions they import and for lawful use under applicable regulations.\n\n3. This software is provided "as-is" without warranty regarding third-party server uptime or availability.\n\n4. All upstream open-source engines and libraries remain the property of their respective authors and licenses.';
  String get privacyPolicyTitle =>
      isFa ? 'سیاست حفظ حریم خصوصی' : 'Privacy Policy';
  String get privacyPolicyBody => isFa
      ? '• بدون ردیابی و تبلیغات: Speedll Connect هیچ‌گونه SDK تبلیغاتی، ردیاب رفتاری یا ابزار آنالیتیکس ندارد.\n\n• ذخیره‌سازی کاملاً محلی و رمزنگاری‌شده: پروفایل‌ها، کلیدها و تنظیمات شما صرفاً روی دستگاه خودتان و در حافظه امن Android Keystore نگهداری می‌شوند (پشتیبان‌گیری ابری غیرفعال است).\n\n• ارتباطات شبکه: اتصال شبکه فقط زمانی برقرار می‌شود که به سرور انتخابی خود متصل شوید، اشتراک‌هایتان را به‌روز کنید، پینگ بگیرید یا خودتان دکمه «به‌روزرسانی برنامه» (ارتباط با api.github.com) را لمس کنید.\n\n• گزارش عیب‌یابی: هنگام کپی گزارش وضعیت، تمام رمزها، UUIDها و توکن‌های حساس به‌صورت خودکار حذف می‌شوند.'
      : '• Zero Telemetry & Zero Ads: Speedll Connect includes no advertising SDKs, analytics trackers, or telemetry.\n\n• Encrypted Local-Only Storage: Server profiles, secrets, and settings remain strictly on your device using Android Keystore encrypted storage (cloud backup disabled).\n\n• Network Activity: Network requests occur solely when you connect to your chosen servers, refresh your subscription URLs, test ping, or manually check for updates via api.github.com.\n\n• Redacted Diagnostics: Diagnostic reports automatically scrub passwords, UUIDs, and tokens.';
  String get thirdPartyLicensesTitle =>
      isFa ? 'مجوزهای شخص ثالث' : 'Third-Party Licenses';
  String get thirdPartyLicensesSummary => isFa
      ? 'Speedll Connect از پروژه‌ها و کتابخانه‌های متن‌باز زیر استفاده می‌کند:\n\n• sing-box / libbox (v1.14.4) — GNU GPL v3.0+\n• Flutter & Dart SDK — BSD 3-Clause License\n• flutter_riverpod — MIT License\n• ZXing Core (QR Encoder) — Apache License 2.0\n• flutter_secure_storage — BSD 3-Clause License\n\nوضعیت مجوز پروژه نهایی Speedll Connect نیز پیش از توزیع عمومی مطابق فایل LICENSE-PENDING.md و قوانین هسته upstream بررسی می‌شود.'
      : 'Speedll Connect builds upon the following open-source components:\n\n• sing-box / libbox (v1.14.4) — GNU GPL v3.0+\n• Flutter & Dart SDK — BSD 3-Clause License\n• flutter_riverpod — MIT License\n• ZXing Core (QR Encoder) — Apache License 2.0\n• flutter_secure_storage — BSD 3-Clause License\n\nNotice: Final Speedll Connect project licensing terms remain subject to upstream engine compliance as noted in LICENSE-PENDING.md.';
  String get viewAllPackageLicensesButton =>
      isFa ? 'مشاهده کامل مجوزهای کتابخانه‌ها' : 'View Full Library Licenses';
  String get sourceCodeTitle => isFa ? 'کد منبع (Source Code)' : 'Source Code';
  String get sourceCodeSubtitle => 'github.com/mojtaba-glx/Speedll-Connect';
  String get sourceCodeCopiedToast => isFa
      ? 'نشانی مخزن کد منبع کپی شد.'
      : 'Source repository URL copied.';
  String get telegramChannelTitle =>
      isFa ? 'کانال تلگرام' : 'Telegram Channel';
  String get telegramComingSoonBadge => isFa ? 'به‌زودی' : 'Soon';
  String get telegramSubtitleConfigured => isFa
      ? 'عضویت در کانال رسمی برای اطلاعیه‌ها و نسخه‌های جدید'
      : 'Join the official channel for announcements & releases';
  String get telegramSubtitlePending => isFa
      ? 'نشانی کانال رسمی در این نسخه هنوز ثبت نشده است'
      : 'Official channel handle pending in this build';
  String get telegramNotConfiguredBody => isFa
      ? 'نشانی کانال رسمی تلگرام هنوز برای این نسخه ثبت نشده است. برای دریافت اطلاعیه‌ها و نسخه‌های جدید می‌توانید بخش Releases مخزن گیت‌هاب را دنبال کنید.'
      : 'No official Telegram channel URL has been configured for this build yet. You can follow GitHub Releases for official updates.';
  String get linkOpenFailedToast => isFa
      ? 'مرورگر یافت نشد؛ آدرس در کلیپ‌بورد کپی شد.'
      : 'Could not open browser; link copied instead.';

  String get resetSettingsSectionTitle => isFa ? 'بازنشانی' : 'Reset';
  String get resetSettingsTitle =>
      isFa ? 'بازنشانی تنظیمات' : 'Reset Settings';
  String get resetSettingsSubtitle => isFa
      ? 'بازگردانی مسیریابی، DNS، تم، زبان و حالت هوشمند به پیش‌فرض (سرورها حفظ می‌شوند)'
      : 'Restore routing, DNS, theme, language & smart mode to defaults (servers kept)';
  String get resetSettingsConfirmTitle =>
      isFa ? 'بازنشانی تنظیمات به پیش‌فرض؟' : 'Reset All Settings?';
  String get resetSettingsConfirmBody => isFa
      ? 'تمامی تنظیمات مسیریابی، DNS، IPv6، Sniffing، Mux، Kill Switch، تم و زبان به حالت پیش‌فرض بازمی‌گردد. سرورها و لینک‌های اشتراک شما حذف نمی‌شوند.'
      : 'All routing, DNS, IPv6, Sniffing, Mux, Kill Switch, theme, and language options will return to defaults. Your saved servers and subscriptions will stay intact.';
  String get resetSettingsConfirmAction => isFa ? 'بازنشانی' : 'Reset';
  String get resetSettingsDoneToast => isFa
      ? 'تمامی تنظیمات به حالت پیش‌فرض بازنشانی شد.'
      : 'All settings restored to defaults.';

  // Android Quick Settings Tile
  String get quickSettingsTileTitle => isFa
      ? 'کاشی نوار وضعیت سریع (Quick Settings)'
      : 'Quick Settings Notification Tile';
  String get quickSettingsTileSubtitle => isFa
      ? 'افزودن دکمه اتصال/قطع مستقیم به منوی بالای گوشی (کنار وای‌فای و دیتا)'
      : 'Add one-tap VPN toggle to Android Quick Settings next to Wi-Fi & Data';
  String get quickSettingsTileAddedToast => isFa
      ? 'دکمه سریع Speedll Connect به نوار بالای گوشی اضافه شد.'
      : 'Speedll Connect tile added to Quick Settings.';
  String get quickSettingsTileAlreadyAddedToast => isFa
      ? 'این دکمه هم‌اکنون در نوار تنظیمات سریع گوشی شما فعال است.'
      : 'Quick Settings tile is already active in your shade.';
  String get quickSettingsTileDeniedToast => isFa
      ? 'افزودن کاشی تایید نشد؛ می‌توانید دستی از ویرایش نوار بالا اضافه کنید.'
      : 'Tile request dismissed; you can add it manually from Quick Settings edit.';
  String get quickSettingsTileManualGuideTitle =>
      isFa ? 'افزودن به نوار وضعیت سریع' : 'Add to Quick Settings';
  String get quickSettingsTileManualGuideBody => isFa
      ? 'برای افزودن دکمه Speedll Connect:\n۱. نوار بالای صفحه گوشی را دو بار به پایین بکشید.\n۲. روی آیکون «ویرایش» (مداد یا مربع ویرایش) بزنید.\n۳. کاشی «Speedll Connect» را به ردیف آیکون‌های بالا بکشید.\n\nبا یک لمس اتصال برقرار/قطع می‌شود و با نگه داشتن آن برنامه باز می‌گردد.'
      : 'To add Speedll Connect to your Quick Settings:\n1. Swipe down twice from the top of your screen.\n2. Tap Edit (pencil icon).\n3. Drag "Speedll Connect" into your active tiles.\n\nTap to toggle VPN; press & hold to open the app.';
  String get quickSettingsGotItButton => isFa ? 'متوجه شدم' : 'Got it';
}
