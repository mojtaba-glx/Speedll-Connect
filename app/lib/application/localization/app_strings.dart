import 'package:flutter/material.dart';
import '../../domain/connection/connection_phase.dart';

enum AppLanguage {
  fa,
  en,
  ru,
  zh;

  bool get isRtl => this == AppLanguage.fa;
  TextDirection get textDirection =>
      this == AppLanguage.fa ? TextDirection.rtl : TextDirection.ltr;

  Locale get locale => switch (this) {
        AppLanguage.fa => const Locale('fa'),
        AppLanguage.en => const Locale('en'),
        AppLanguage.ru => const Locale('ru'),
        AppLanguage.zh => const Locale('zh'),
      };

  String get code => name;

  static AppLanguage fromCode(String? code,
      {AppLanguage fallback = AppLanguage.fa}) {
    if (code == null) return fallback;
    final clean = code.trim().toLowerCase();
    if (clean.startsWith('en')) return AppLanguage.en;
    if (clean.startsWith('ru')) return AppLanguage.ru;
    if (clean.startsWith('zh')) return AppLanguage.zh;
    if (clean.startsWith('fa') || clean.startsWith('per')) {
      return AppLanguage.fa;
    }
    return fallback;
  }
}

/// Complete multilingual (Persian / English / Russian / Simplified Chinese)
/// string dictionary for Speedll Connect.
class AppStrings {
  const AppStrings(this.language);

  final AppLanguage language;
  bool get isFa => language == AppLanguage.fa;

  String tr({
    required String fa,
    required String en,
    required String ru,
    required String zh,
  }) =>
      switch (language) {
        AppLanguage.fa => fa,
        AppLanguage.en => en,
        AppLanguage.ru => ru,
        AppLanguage.zh => zh,
      };

  // Header & Connection Status
  String get securedConnectionHeader => tr(
        fa: 'اتصال امن',
        en: 'SECURED CONNECTION',
        ru: 'ЗАЩИЩЁННОЕ ПОДКЛЮЧЕНИЕ',
        zh: '安全加密连接',
      );
  String get connectionStatusTitle => tr(
        fa: 'وضعیت اتصال',
        en: 'Connection Status',
        ru: 'Статус подключения',
        zh: '连接状态',
      );

  String statusLabel(ConnectionPhase phase) {
    return switch (language) {
      AppLanguage.fa => switch (phase) {
          ConnectionPhase.connected => 'متصل شد',
          ConnectionPhase.connecting => 'در حال اتصال...',
          ConnectionPhase.preparing => 'در حال آماده‌سازی...',
          ConnectionPhase.reconnecting => 'تلاش مجدد اتصال...',
          ConnectionPhase.disconnecting => 'در حال قطع اتصال...',
          ConnectionPhase.failed => 'خطا در برقراری اتصال',
          ConnectionPhase.disconnected => 'قطع شده',
        },
      AppLanguage.en => switch (phase) {
          ConnectionPhase.connected => 'CONNECTED',
          ConnectionPhase.connecting => 'CONNECTING...',
          ConnectionPhase.preparing => 'PREPARING...',
          ConnectionPhase.reconnecting => 'RECONNECTING...',
          ConnectionPhase.disconnecting => 'DISCONNECTING...',
          ConnectionPhase.failed => 'CONNECTION FAILED',
          ConnectionPhase.disconnected => 'DISCONNECTED',
        },
      AppLanguage.ru => switch (phase) {
          ConnectionPhase.connected => 'ПОДКЛЮЧЕНО',
          ConnectionPhase.connecting => 'ПОДКЛЮЧЕНИЕ...',
          ConnectionPhase.preparing => 'ПОДГОТОВКА...',
          ConnectionPhase.reconnecting => 'ПЕРЕПОДКЛЮЧЕНИЕ...',
          ConnectionPhase.disconnecting => 'ОТКЛЮЧЕНИЕ...',
          ConnectionPhase.failed => 'ОШИБКА ПОДКЛЮЧЕНИЯ',
          ConnectionPhase.disconnected => 'ОТКЛЮЧЕНО',
        },
      AppLanguage.zh => switch (phase) {
          ConnectionPhase.connected => '已连接',
          ConnectionPhase.connecting => '正在连接...',
          ConnectionPhase.preparing => '正在准备...',
          ConnectionPhase.reconnecting => '正在重连...',
          ConnectionPhase.disconnecting => '正在断开...',
          ConnectionPhase.failed => '连接失败',
          ConnectionPhase.disconnected => '未连接',
        },
    };
  }

  // Ping & Location
  String get livePingLabel => tr(
        fa: 'پینگ لحظه‌ای',
        en: 'Live Ping',
        ru: 'Текущий пинг',
        zh: '实时延迟',
      );
  String pingMsValue(int? ms) {
    if (ms == null) return '— ms';
    if (ms < 0) {
      return tr(
        fa: 'بدون پاسخ',
        en: 'Timeout',
        ru: 'Тайм-аут',
        zh: '超时',
      );
    }
    return '$ms ms';
  }

  String get testingPing => tr(
        fa: 'در حال تست پینگ...',
        en: 'Testing ping...',
        ru: 'Проверка пинга...',
        zh: '正在测速...',
      );
  String get benchmarkingSpeedLabel => tr(
        fa: 'در حال تست سرعت دانلود و آپلود...',
        en: 'Testing real download & upload speed...',
        ru: 'Тест скорости загрузки и отдачи...',
        zh: '正在测试真实下载与上传速度...',
      );
  String get testAllPings => tr(
        fa: 'تست پینگ همه',
        en: 'Ping All',
        ru: 'Проверить все',
        zh: '全部测速',
      );
  String get testAllPingsSubtitle => tr(
        fa: 'تست موازی پینگ، آپلود و دانلود تمامی سرورهای ذخیره‌شده',
        en: 'Test latency, download & upload speed across all servers',
        ru: 'Тест задержки, загрузки и отдачи всех серверов',
        zh: '测试所有服务器的延迟、下载和上传速度',
      );
  String get sortByPing => tr(
        fa: 'مرتب‌سازی هوشمند',
        en: 'Sort by Speed',
        ru: 'Сортировка по скорости',
        zh: '按速度排序',
      );
  String get subscriptionInfoBadge => tr(
        fa: 'اطلاعات اشتراک',
        en: 'Subscription Info',
        ru: 'О подписке',
        zh: '订阅详情',
      );
  String get pingingAllCompletedToast => tr(
        fa: 'تست سرعت و پینگ سرورها انجام شد.',
        en: 'Speed & ping test completed for all configs.',
        ru: 'Тест скорости и пинга серверов завершён.',
        zh: '全部节点延迟与速度测试完成。',
      );
  String get tunnelCheckFailedBadge => tr(
        fa: 'عدم پاسخ تونل',
        en: 'No Tunnel',
        ru: 'Нет ответа',
        zh: '隧道无响应',
      );

  // Profiles & Smart Mode
  String get profilesTitle => tr(
        fa: 'پروفایل‌ها',
        en: 'Profiles',
        ru: 'Профили',
        zh: '节点配置',
      );
  String get myProfilesTitle => tr(
        fa: 'پروفایل‌های من',
        en: 'My Profiles',
        ru: 'Мои профили',
        zh: '我的节点',
      );
  String get viewConfigsLabel => tr(
        fa: 'مشاهده کانفیگ‌ها',
        en: 'View Configs',
        ru: 'Показать серверы',
        zh: '查看节点',
      );
  String get hideConfigsLabel => tr(
        fa: 'بستن کانفیگ‌ها',
        en: 'Hide Configs',
        ru: 'Скрыть серверы',
        zh: '收起节点',
      );
  String get selectAction => tr(
        fa: 'انتخاب',
        en: 'Select',
        ru: 'Выбрать',
        zh: '选择',
      );
  String get activeStatus => tr(
        fa: 'فعال',
        en: 'Active',
        ru: 'Активен',
        zh: '已启用',
      );
  String get deleteSubscriptionTitle => tr(
        fa: 'حذف اشتراک',
        en: 'Delete Subscription',
        ru: 'Удалить подписку',
        zh: '删除订阅',
      );
  String deleteSubscriptionPrompt(String name) => tr(
        fa: 'آیا از حذف اشتراک «$name» و تمامی کانفیگ‌های آن مطمئن هستید؟',
        en: 'Are you sure you want to delete "$name" and all its servers?',
        ru: 'Удалить подписку «$name» и все её серверы?',
        zh: '确定要删除订阅“$name”及其所有节点吗？',
      );
  String get confirmDelete => tr(
        fa: 'حذف قطعی',
        en: 'Delete',
        ru: 'Удалить',
        zh: '删除',
      );
  String get cancelAction => tr(
        fa: 'انصراف',
        en: 'Cancel',
        ru: 'Отмена',
        zh: '取消',
      );
  String get closeAction => tr(
        fa: 'بستن',
        en: 'Close',
        ru: 'Закрыть',
        zh: '关闭',
      );
  String get manualConfigsSectionTitle => tr(
        fa: 'کانفیگ‌های دستی / تکی',
        en: 'Manual Configs',
        ru: 'Ручные конфигурации',
        zh: '手动配置',
      );
  String get clearManualConfigsPrompt => tr(
        fa: 'آیا از حذف تمامی کانفیگ‌های دستی مطمئن هستید؟',
        en: 'Are you sure you want to delete all manual configs?',
        ru: 'Удалить все добавленные вручную конфигурации?',
        zh: '确定要删除所有手动添加的配置吗？',
      );
  String get allProfilesHeader => tr(
        fa: 'همه کانفیگ‌ها و پروفایل‌ها',
        en: 'All Profiles & Configs',
        ru: 'Все профили и серверы',
        zh: '全部订阅与节点',
      );
  String get smartModeTitle => tr(
        fa: 'حالت هوشمند (اتوماتیک)',
        en: 'Smart Mode (Auto Select)',
        ru: 'Умный выбор (Авто)',
        zh: '智能选线（自动）',
      );
  String get smartModeSubtitle => tr(
        fa: 'انتخاب خودکار بهترین سرور بر اساس سرعت دانلود، آپلود و پایداری',
        en: 'Auto-selects fastest server by download, upload & stability',
        ru: 'Автовыбор лучшего сервера по скорости загрузки, отдачи и стабильности',
        zh: '根据下载、上传速度与稳定性自动选择最快节点',
      );
  String get smartBadge => tr(
        fa: 'هوشمند',
        en: 'SMART',
        ru: 'УМНЫЙ',
        zh: '智能',
      );
  String get manualBadge => tr(
        fa: 'دستی',
        en: 'MANUAL',
        ru: 'РУЧНОЙ',
        zh: '手动',
      );
  String get selectProfilePrompt => tr(
        fa: 'انتخاب پروفایل',
        en: 'Select Profile',
        ru: 'Выбрать сервер',
        zh: '选择节点',
      );
  String get noProfilesYet => tr(
        fa: 'هنوز سروری اضافه نشده است',
        en: 'No server profiles added yet',
        ru: 'Серверы пока не добавлены',
        zh: '尚未添加任何服务器节点',
      );
  String get searchProfilesHint => tr(
        fa: 'جستجوی نام سرور، کشور یا پروتکل...',
        en: 'Search profile, country or protocol...',
        ru: 'Поиск по серверу, стране или протоколу...',
        zh: '搜索节点名称、国家或协议...',
      );
  String get switchedWhileConnectedToast => tr(
        fa: 'سرور در حین اتصال با موفقیت تعویض شد.',
        en: 'Active server switched seamlessly.',
        ru: 'Сервер успешно переключён.',
        zh: '已无缝切换至新节点。',
      );
  String serversCountLabel(int count) => tr(
        fa: '$count کانفیگ / سرور',
        en: '$count servers',
        ru: 'Серверов: $count',
        zh: '$count 个节点',
      );
  String get refreshLabel => tr(
        fa: 'بروزرسانی',
        en: 'Refresh',
        ru: 'Обновить',
        zh: '刷新',
      );
  String get noConnectableServersInSub => tr(
        fa: 'هیچ کانفیگ فعالی در این اشتراک وجود ندارد.',
        en: 'No connectable servers found.',
        ru: 'В этой подписке нет доступных серверов.',
        zh: '此订阅中暂无可用节点。',
      );

  // Import & Subscription
  String get addSubscriptionOrConfig => tr(
        fa: 'افزودن اشتراک یا کانفیگ',
        en: 'Add Subscription or Config',
        ru: 'Добавить подписку или конфиг',
        zh: '添加订阅或节点配置',
      );
  String get scanQrWithCamera => tr(
        fa: 'اسکن بارکد QR با دوربین',
        en: 'Scan QR Code with Camera',
        ru: 'Сканировать QR-код камерой',
        zh: '使用相机扫描二维码',
      );
  String get refreshSubscriptionsTooltip => tr(
        fa: 'به‌روزرسانی اشتراک‌ها',
        en: 'Refresh Subscriptions',
        ru: 'Обновить подписки',
        zh: '更新订阅',
      );
  String get subscriptionsUpdatedToast => tr(
        fa: 'اشتراک‌ها با موفقیت به‌روزرسانی شدند.',
        en: 'Subscriptions updated successfully.',
        ru: 'Подписки успешно обновлены.',
        zh: '订阅更新成功。',
      );
  String get subscriptionsUpdateFailedToast => tr(
        fa: 'خطا در به‌روزرسانی اشتراک‌ها.',
        en: 'Failed to update subscriptions.',
        ru: 'Не удалось обновить подписки.',
        zh: '订阅更新失败。',
      );
  String get subscriptionLabel => tr(
        fa: 'اشتراک',
        en: 'Subscription',
        ru: 'Подписка',
        zh: '订阅',
      );

  // Subscription Usage Card
  String get subscriptionUsageActive => tr(
        fa: 'اشتراک فعال',
        en: 'Active Subscription',
        ru: 'Активная подписка',
        zh: '当前订阅',
      );
  String get subscriptionUsageUsed => tr(
        fa: 'حجم مصرف‌شده',
        en: 'Data Used',
        ru: 'Использовано',
        zh: '已用流量',
      );
  String get subscriptionUsageRemaining => tr(
        fa: 'حجم باقی‌مانده',
        en: 'Data Left',
        ru: 'Осталось',
        zh: '剩余流量',
      );
  String get subscriptionUsageDaysLeft => tr(
        fa: 'روز باقی‌مانده',
        en: 'Days Left',
        ru: 'Дней осталось',
        zh: '剩余天数',
      );
  String get subscriptionUsageExpiry => tr(
        fa: 'تاریخ انقضا',
        en: 'Expires',
        ru: 'Истекает',
        zh: '到期时间',
      );
  String get subscriptionUsageNoData => tr(
        fa: 'برای نمایش دقیق حجم و روز، اشتراک را به‌روزرسانی کنید.',
        en: 'Refresh the subscription to load usage and expiry details.',
        ru: 'Обновите подписку для отображения трафика и срока действия.',
        zh: '刷新订阅即可查看已用流量与到期信息。',
      );
  String get subscriptionUsageExpired => tr(
        fa: 'منقضی شده',
        en: 'Expired',
        ru: 'Истекла',
        zh: '已过期',
      );
  String get subscriptionUsageUnlimited => tr(
        fa: 'نامحدود',
        en: 'Unlimited',
        ru: 'Безлимит',
        zh: '无限制',
      );
  String get subscriptionUsageToday => tr(
        fa: 'امروز',
        en: 'Today',
        ru: 'Сегодня',
        zh: '今天',
      );

  // Bottom Navigation
  String get navHome => tr(
        fa: 'خانه',
        en: 'Home',
        ru: 'Главная',
        zh: '首页',
      );
  String get navProfiles => tr(
        fa: 'پروفایل‌ها',
        en: 'Profiles',
        ru: 'Профили',
        zh: '节点',
      );
  String get navStatistics => tr(
        fa: 'آمار',
        en: 'Statistics',
        ru: 'Статистика',
        zh: '统计',
      );
  String get navSettings => tr(
        fa: 'تنظیمات',
        en: 'Settings',
        ru: 'Настройки',
        zh: '设置',
      );

  // Statistics Screen
  String get statisticsHeader => tr(
        fa: 'آمار و وضعیت',
        en: 'STATISTICS',
        ru: 'СТАТИСТИКА',
        zh: '实时统计',
      );
  String get downloadLabel => tr(
        fa: 'دریافت (Download)',
        en: 'Download',
        ru: 'Загрузка (Download)',
        zh: '下载 (Download)',
      );
  String get uploadLabel => tr(
        fa: 'ارسال (Upload)',
        en: 'Upload',
        ru: 'Отдача (Upload)',
        zh: '上传 (Upload)',
      );
  String get downloadLegendLabel => tr(
        fa: 'دریافت',
        en: 'Download',
        ru: 'Загрузка',
        zh: '下载',
      );
  String get uploadLegendLabel => tr(
        fa: 'ارسال',
        en: 'Upload',
        ru: 'Отдача',
        zh: '上传',
      );
  String get connectionDetailsHeader => tr(
        fa: 'جزئیات اتصال',
        en: 'Connection Details',
        ru: 'Детали подключения',
        zh: '连接详情',
      );
  String get countryLabel => tr(
        fa: 'کشور و موقعیت',
        en: 'Country',
        ru: 'Страна',
        zh: '国家/地区',
      );
  String get protocolAndModeLabel => tr(
        fa: 'پروتکل و حالت',
        en: 'Protocol & Mode',
        ru: 'Протокол и режим',
        zh: '协议与模式',
      );
  String get routingModeLabel => tr(
        fa: 'حالت مسیریابی',
        en: 'Routing Mode',
        ru: 'Маршрутизация',
        zh: '路由模式',
      );
  String get routingIranBypassValue => tr(
        fa: 'مستقیم برای .ir و LAN',
        en: 'Bypass .ir & LAN',
        ru: 'Обход .ir и LAN',
        zh: '绕过 .ir 与局域网',
      );
  String get routingDomesticBypassValue => tr(
        fa: 'مستقیم برای دامنه‌های داخلی و LAN',
        en: 'Bypass domestic domains & LAN',
        ru: 'Обход локальных сайтов и LAN',
        zh: '直连国内域名与局域网',
      );
  String get routingGlobalValue => tr(
        fa: 'تونل کامل (Global)',
        en: 'Global Tunnel',
        ru: 'Глобальный туннель',
        zh: '全局代理',
      );
  String get sniffingOnBadge => tr(
        fa: 'اسنیف فعال',
        en: 'Sniffing On',
        ru: 'Сниффинг вкл.',
        zh: '流量嗅探开启',
      );
  String get sniffingCleanBadge => tr(
        fa: 'بدون تداخل اسنیف',
        en: 'Clean Sniffing',
        ru: 'Сниффинг выкл.',
        zh: '纯净无嗅探',
      );

  // Settings Screen
  String get settingsHeader => tr(
        fa: 'تنظیمات',
        en: 'SETTINGS',
        ru: 'НАСТРОЙКИ',
        zh: '设置',
      );
  String get generalSectionTitle => tr(
        fa: 'ظاهر و زبان',
        en: 'Appearance & Language',
        ru: 'Внешний вид и язык',
        zh: '外观与语言',
      );
  String get appearanceSectionTitle => tr(
        fa: 'ظاهر و زبان',
        en: 'Appearance & Language',
        ru: 'Внешний вид и язык',
        zh: '外观与语言',
      );
  String get connectionSectionTitle => tr(
        fa: 'اتصال و سرورها',
        en: 'Connection & Servers',
        ru: 'Подключение и серверы',
        zh: '连接与服务器',
      );
  String get networkAndCoreSectionTitle => tr(
        fa: 'شبکه، هسته و پایداری',
        en: 'Network, Core & Stability',
        ru: 'Сеть, ядро и стабильность',
        zh: '网络、内核与稳定性',
      );
  String get systemVpnSettingsTitle => tr(
        fa: 'تنظیمات Always-on VPN سیستم اندروید',
        en: 'Android System VPN Settings',
        ru: 'Системные настройки VPN Android',
        zh: 'Android 系统 VPN 设置',
      );
  String get systemVpnSettingsSubtitle => tr(
        fa: 'فعال‌سازی Kill Switch در سطح سیستم‌عامل برای جلوگیری از هرگونه نشت',
        en: 'Enable OS-level Kill Switch to block non-VPN traffic completely',
        ru: 'Включите Kill Switch в системе для полной блокировки утечек',
        zh: '开启系统级始终开启 VPN 与阻断无 VPN 连接',
      );
  String get languageSettingTitle => tr(
        fa: 'زبان برنامه',
        en: 'App Language',
        ru: 'Язык приложения',
        zh: '应用语言',
      );
  String get languagePersian => 'فارسی (Persian)';
  String get languageEnglish => 'English (انگلیسی)';
  String get languageRussian => 'Русский';
  String get languageChinese => '简体中文';
  String get themeSettingTitle => tr(
        fa: 'تم و رنگ‌بندی برنامه',
        en: 'App Theme Palette',
        ru: 'Тема оформления',
        zh: '主题配色',
      );
  String get themeSettingSubtitle => tr(
        fa: 'انتخاب پوسته دلخواه (بنفش، دارک، فیروزه‌ای، سبز، آبی، لایت)',
        en: 'Choose theme (Purple, Dark, Cyan, Green, Blue, Light)',
        ru: 'Выберите цветовую тему оформления приложения',
        zh: '选择喜欢的外观主题（紫、暗黑、青、绿、蓝、浅色）',
      );
  String get smartSelectionSectionTitle => tr(
        fa: 'حالت اتصال و انتخاب سرور',
        en: 'Connection & Server Selection',
        ru: 'Режим подключения и выбора сервера',
        zh: '连接与选线模式',
      );
  String get enableSmartModeSetting => tr(
        fa: 'انتخاب هوشمند سرور (Smart Mode)',
        en: 'Smart Auto Server Selection',
        ru: 'Умный автовыбор сервера',
        zh: '智能自动选线',
      );
  String get routingSectionTitle => tr(
        fa: 'مسیریابی و قوانین منطقه',
        en: 'Routing & Region Rules',
        ru: 'Маршрутизация и регионы',
        zh: '路由与地区分流规则',
      );
  String get regionPresetTitle => tr(
        fa: 'منطقه و مسیریابی داخلی',
        en: 'Region & Domestic Routing',
        ru: 'Регион и локальный трафик',
        zh: '地区与国内分流模式',
      );
  String get regionAutoDetect => tr(
        fa: 'تشخیص خودکار',
        en: 'Auto Detect',
        ru: 'Автоопределение',
        zh: '自动识别',
      );
  String get regionIran => tr(
        fa: 'ایران',
        en: 'Iran',
        ru: 'Иран',
        zh: '伊朗',
      );
  String get regionChina => tr(
        fa: 'چین',
        en: 'China',
        ru: 'Китай',
        zh: '中国',
      );
  String get regionRussia => tr(
        fa: 'روسیه',
        en: 'Russia',
        ru: 'Россия',
        zh: '俄罗斯',
      );
  String get regionGlobal => tr(
        fa: 'جهانی',
        en: 'Global',
        ru: 'Глобальный',
        zh: '全球（全局）',
      );
  String get currentRegionLabel => tr(
        fa: 'منطقه فعال',
        en: 'Active Region',
        ru: 'Активный регион',
        zh: '当前地区',
      );
  String regionDetectedToast(String label) => tr(
        fa: 'منطقه $label تشخیص داده شد و قوانین مسیریابی اعمال شد.',
        en: '$label region detected and routing rules applied.',
        ru: 'Регион $label определён, правила маршрутизации применены.',
        zh: '已识别为$label地区并应用分流规则。',
      );
  String get bypassChinaDomainsTitle => tr(
        fa: 'عبور مستقیم سایت‌ها و سرویس‌های چین',
        en: 'Bypass Chinese Domestic Sites',
        ru: 'Прямой доступ к сайтам Китая',
        zh: '绕过中国大陆域名和 IP',
      );
  String get bypassChinaDomainsSubtitle => tr(
        fa: 'دسترسی مستقیم به دامنه‌ها و IPهای چین هنگام فعال بودن تونل',
        en: 'Route Chinese domains and IP ranges directly while connected',
        ru: 'Направлять китайские домены и IP напрямую без VPN',
        zh: '中国大陆网站与 IP 段直连，不走代理',
      );
  String get bypassRussiaDomainsTitle => tr(
        fa: 'عبور مستقیم سایت‌ها و سرویس‌های روسیه',
        en: 'Bypass Russian Domestic Sites',
        ru: 'Прямой доступ к сайтам России (.ru)',
        zh: '绕过俄罗斯本土域名和 IP',
      );
  String get bypassRussiaDomainsSubtitle => tr(
        fa: 'دسترسی مستقیم به دامنه‌ها و IPهای روسیه هنگام فعال بودن تونل',
        en: 'Route Russian domains and IP ranges directly while connected',
        ru: 'Направлять российские домены (.ru/.рф) и IP напрямую без VPN',
        zh: '俄罗斯域名和 IP 段直连，不走代理',
      );
  String get bypassDomesticGlobalTitle => tr(
        fa: 'مسیریابی داخلی غیرفعال است',
        en: 'Domestic Routing Disabled',
        ru: 'Локальный обход отключён',
        zh: '本地分流已关闭',
      );
  String get bypassDomesticGlobalSubtitle => tr(
        fa: 'برای فعال‌سازی، یکی از منطقه‌های ایران، چین یا روسیه را انتخاب کنید.',
        en: 'Select Iran, China, or Russia to enable domestic bypass.',
        ru: 'Выберите Иран, Китай или Россию для прямого доступа к местным сайтам.',
        zh: '选择伊朗、中国或俄罗斯以开启国内直连分流。',
      );
  String get presetIranSplit => tr(
        fa: 'ایران (.ir + LAN مستقیم)',
        en: 'Iran (.ir + LAN)',
        ru: 'Иран (.ir + LAN)',
        zh: '伊朗 (.ir + 局域网)',
      );
  String get presetGlobalTunnel => tr(
        fa: 'تونل کامل (Global)',
        en: 'Global Tunnel',
        ru: 'Глобальный туннель',
        zh: '全局代理',
      );
  String get presetLanOnly => tr(
        fa: 'فقط شبکه محلی (LAN)',
        en: 'LAN Only',
        ru: 'Только LAN',
        zh: '仅局域网直连',
      );
  String get bypassIranDomainsTitle => tr(
        fa: 'عبور مستقیم سایت‌ها و بانک‌های داخلی (.ir)',
        en: 'Bypass Domestic (.ir) Domains',
        ru: 'Прямой доступ к доменам .ir',
        zh: '绕过伊朗域名 (.ir)',
      );
  String get bypassIranDomainsSubtitle => tr(
        fa: 'باز شدن مستقیم سایت‌های .ir بدون نیاز به قطع VPN',
        en: 'Route .ir websites directly without disconnecting VPN',
        ru: 'Открывать сайты .ir напрямую без отключения VPN',
        zh: '.ir 网站直接连接，无需断开 VPN',
      );
  String get bypassLanTitle => tr(
        fa: 'عبور مستقیم شبکه محلی (LAN / Private IP)',
        en: 'Bypass Local Network (LAN)',
        ru: 'Прямой доступ к локальной сети (LAN)',
        zh: '绕过局域网 (LAN)',
      );
  String get bypassLanSubtitle => tr(
        fa: 'دسترسی مستقیم به مودم و دستگاه‌های شبکه خانگی',
        en: 'Allow direct access to local router and LAN devices',
        ru: 'Прямой доступ к роутеру и устройствам в домашней сети',
        zh: '允许直接访问路由器及局域网设备',
      );
  String get customDirectRulesTitle => tr(
        fa: 'دامنه‌ها و IPهای مستقیم سفارشی',
        en: 'Custom Direct Domains & IPs',
        ru: 'Свои домены и IP напрямую',
        zh: '自定义直连域名与 IP',
      );
  String rulesCountLabel(int count) => tr(
        fa: '$count قانون',
        en: '$count rules',
        ru: '$count прав.',
        zh: '$count 条规则',
      );
  String get directDomainsInputHint => tr(
        fa: 'دامنه‌های مستقیم (هر خط یک دامنه):',
        en: 'Direct domains (one per line):',
        ru: 'Домены напрямую (по одному в строке):',
        zh: '直连域名（每行一个）：',
      );
  String get directCidrsInputHint => tr(
        fa: 'آدرس‌های IP / CIDR مستقیم:',
        en: 'Direct IP / CIDRs:',
        ru: 'Прямые IP / CIDR (по одному в строке):',
        zh: '直连 IP / CIDR（每行一个）：',
      );
  String get dnsAndCoreSectionTitle => tr(
        fa: 'تنظیمات پیشرفته هسته و DNS',
        en: 'Advanced Core & DNS',
        ru: 'Расширенные настройки ядра и DNS',
        zh: '高级内核与 DNS 设置',
      );
  String get remoteDnsTitle => tr(
        fa: 'سرور DNS راه دور (Remote DNS)',
        en: 'Remote DNS Server',
        ru: 'Удалённый DNS (через VPN)',
        zh: '远程 DNS 服务器（代理）',
      );
  String get directDnsTitle => tr(
        fa: 'سرور DNS مستقیم (Direct DNS)',
        en: 'Direct DNS Server',
        ru: 'Прямой DNS (без VPN)',
        zh: '直连 DNS 服务器',
      );
  String get manualDnsTitle => tr(
        fa: 'DNS دستی',
        en: 'Manual DNS',
        ru: 'Ручной DNS',
        zh: '自定义 DNS',
      );
  String get manualDnsHint => tr(
        fa: 'آدرس IP سرور DNS را وارد کنید (مثال: 8.8.8.8)',
        en: 'Enter the DNS server IP address (e.g. 8.8.8.8)',
        ru: 'Введите IP или адрес DNS-сервера (напр.: 8.8.8.8)',
        zh: '输入 DNS 服务器地址（例如：8.8.8.8）',
      );
  String get manualDnsInvalid => tr(
        fa: 'آدرس DNS معتبر نیست؛ یک IP معتبر وارد کنید.',
        en: 'Invalid DNS address; enter a valid IP.',
        ru: 'Некорректный адрес DNS; введите правильный IP или URL.',
        zh: 'DNS 地址无效，请输入有效的 IP 或 DoH 地址。',
      );
  String get manualDnsSaved => tr(
        fa: 'سرور DNS دستی ذخیره شد.',
        en: 'Manual DNS server saved.',
        ru: 'Ручной DNS сохранён.',
        zh: '自定义 DNS 已保存。',
      );
  String get trafficSniffingTitle => tr(
        fa: 'تشخیص هوشمند ترافیک (Sniffing)',
        en: 'Traffic Sniffing',
        ru: 'Анализ трафика (Sniffing)',
        zh: '智能流量嗅探 (Sniffing)',
      );
  String get trafficSniffingSubtitle => tr(
        fa: 'تشخیص دامنه واقعی برای مسیریابی دقیق و جلوگیری از نشت DNS',
        en: 'Detects domain names from traffic for accurate routing',
        ru: 'Определяет реальные домены для точной маршрутизации',
        zh: '从连接流量识别域名以实现精准分流',
      );
  String get enableIpv6Title => tr(
        fa: 'پشتیبانی از IPv6',
        en: 'IPv6 Support',
        ru: 'Поддержка IPv6',
        zh: 'IPv6 支持',
      );
  String get enableIpv6Subtitle => tr(
        fa: 'اولویت IPv6 در اتصال، DNS و نمایش IP (پیش‌فرض روشن)',
        en: 'Prefer IPv6 for tunnel, DNS, and server IP display (on by default)',
        ru: 'Приоритет IPv6 для туннеля и DNS (включено по умолчанию)',
        zh: '在隧道与 DNS 中优先使用 IPv6（默认开启）',
      );
  String get desktopTunModeTitle => tr(
        fa: 'حالت TUN دسکتاپ',
        en: 'Desktop TUN Mode',
        ru: 'Режим TUN для ПК',
        zh: '桌面 TUN 模式',
      );
  String get desktopTunModeSubtitle => tr(
        fa: 'تونل کامل سیستم با wintun؛ نیازمند Administrator و اعمال در اتصال بعدی',
        en: 'System-wide wintun tunnel; requires Administrator and applies on next connect',
        ru: 'Системный туннель wintun; требует прав администратора и применяется при следующем подключении',
        zh: '使用 wintun 的系统级隧道；需要管理员权限，并在下次连接时生效',
      );
  String get desktopTunModeReconnectHint => tr(
        fa: 'حالت TUN ذخیره شد؛ برای اعمال، اتصال را قطع و دوباره وصل کنید.',
        en: 'TUN mode saved. Disconnect and reconnect to apply it.',
        ru: 'Режим TUN сохранён. Переподключитесь для применения.',
        zh: 'TUN 模式已保存。请断开并重新连接以应用。',
      );
  String get enableMuxTitle => tr(
        fa: 'تجمیع اتصالات (Multiplex / Mux)',
        en: 'Connection Multiplexing (Mux)',
        ru: 'Мультиплексирование (Mux)',
        zh: '多路复用 (Mux)',
      );
  String get enableMuxSubtitle => tr(
        fa: 'کاهش تاخیر دست‌دهی در اتصالات چندگانه',
        en: 'Reduces latency across concurrent streams',
        ru: 'Снижает задержку при множестве соединений',
        zh: '减少并发连接的握手延迟',
      );
  String get killSwitchTitle => tr(
        fa: 'قطع اضطراری ترافیک (Kill Switch)',
        en: 'Kill Switch',
        ru: 'Аварийное отключение (Kill Switch)',
        zh: '紧急断网开关 (Kill Switch)',
      );
  String get killSwitchSubtitle => tr(
        fa: 'در صورت قطع ناگهانی هسته، ترافیک تا قطع یا اتصال مجدد مسدود می‌ماند',
        en: 'Blocks traffic if the core crashes until you disconnect or reconnect',
        ru: 'Блокирует весь трафик при сбое ядра до переподключения',
        zh: '内核异常中断时阻止网络流量泄漏',
      );
  String get subscriptionsSectionTitle => tr(
        fa: 'مدیریت اشتراک‌ها و کانفیگ‌ها',
        en: 'Subscriptions & Profiles',
        ru: 'Управление подписками и профилями',
        zh: '订阅与配置管理',
      );
  String get savedSubscriptionsHeader => tr(
        fa: 'لینک‌های اشتراک ثبت‌شده',
        en: 'Saved Subscription Links',
        ru: 'Сохранённые подписки',
        zh: '已保存的订阅链接',
      );
  String get noSavedSubscriptions => tr(
        fa: 'هنوز لینک اشتراکی ثبت نشده است',
        en: 'No subscription links saved yet',
        ru: 'Ссылки на подписки ещё не добавлены',
        zh: '尚未保存订阅链接',
      );
  String get clearAllProfilesTitle => tr(
        fa: 'پاک‌سازی همه پروفایل‌ها',
        en: 'Clear All Profiles',
        ru: 'Очистить все профили',
        zh: '清空所有节点配置',
      );
  String get clearAllProfilesClearedToast => tr(
        fa: 'تمامی پروفایل‌ها پاک‌سازی شدند.',
        en: 'All profiles cleared.',
        ru: 'Все профили очищены.',
        zh: '已清空所有节点配置。',
      );
  String get copyDiagnosticsTitle => tr(
        fa: 'کپی گزارش وضعیت و عیب‌یابی (Sanitized)',
        en: 'Copy Diagnostic Status Report',
        ru: 'Копировать отчёт диагностики',
        zh: '复制诊断状态报告（已脱敏）',
      );
  String get diagnosticsCopiedToast => tr(
        fa: 'گزارش وضعیت در کلیپ‌بورد کپی شد.',
        en: 'Diagnostic status copied to clipboard.',
        ru: 'Отчёт диагностики скопирован в буфер.',
        zh: '诊断报告已复制到剪贴板。',
      );
  String get aboutSectionTitle => tr(
        fa: 'درباره برنامه و اطلاعات نسخه',
        en: 'About & Version Info',
        ru: 'О приложении и версии',
        zh: '关于应用与版本信息',
      );
  String get appVersionLabel => tr(
        fa: 'نسخه داخلی برنامه',
        en: 'App Version',
        ru: 'Версия приложения',
        zh: '应用版本',
      );
  String get coreEngineLabel => tr(
        fa: 'موتور هسته',
        en: 'Core Engine',
        ru: 'Движок ядра',
        zh: '核心引擎',
      );
  String get coreStatusFooter => tr(
        fa: 'هسته متصل: sing-box · آماده اتصال واقعی',
        en: 'Connected Core: sing-box · Ready for Real Tunnel',
        ru: 'Ядро: sing-box · Готово к работе',
        zh: '内置内核：sing-box · 随时可安全连接',
      );

  // First-Launch Language Onboarding Dialog
  String get onboardingTitle => 'انتخاب زبان برنامه / Choose Language';
  String get onboardingSubtitle => tr(
        fa: 'زبان پیش‌فرض بر اساس زبان گوشی شما تشخیص داده شد. لطفاً زبان مورد نظر خود را تایید یا انتخاب کنید:',
        en: 'Default language was detected from your device. Please confirm or choose your preferred language:',
        ru: 'Язык определён по настройкам устройства. Подтвердите или выберите нужный язык:',
        zh: '已根据系统语言自动匹配。请确认或选择您偏好的应用语言：',
      );
  String get confirmAndContinue => tr(
        fa: 'تایید و ورود به برنامه',
        en: 'Confirm & Continue',
        ru: 'Подтвердить и продолжить',
        zh: '确认并进入应用',
      );
  String get detectedFromDeviceBadge => tr(
        fa: 'تشخیص از زبان گوشی',
        en: 'Detected from device',
        ru: 'Язык устройства',
        zh: '系统检测语言',
      );

  // First-Launch Theme Onboarding Dialog
  String get themeOnboardingTitle => tr(
        fa: 'انتخاب تم پیش‌فرض برنامه',
        en: 'Choose Default Theme',
        ru: 'Выберите тему оформления',
        zh: '选择默认应用主题',
      );
  String get themeOnboardingSubtitle => tr(
        fa: 'تم و رنگ‌بندی پیش‌فرض برنامه را انتخاب کنید (هر زمان از بخش تنظیمات قابل تغییر است):',
        en: 'Choose your default app theme palette (you can change it anytime in Settings):',
        ru: 'Выберите цветовую палитру (можно изменить в настройках в любое время):',
        zh: '请选择默认主题配色（之后可随时在设置中更换）：',
      );

  // Copy, QR & Share Actions
  String get copyConfigTooltip => tr(
        fa: 'کپی لینک کانفیگ',
        en: 'Copy Config Link',
        ru: 'Копировать конфиг',
        zh: '复制节点链接',
      );
  String get copySubscriptionTooltip => tr(
        fa: 'کپی لینک اشتراک',
        en: 'Copy Subscription Link',
        ru: 'Копировать ссылку подписки',
        zh: '复制订阅链接',
      );
  String get shareQrTooltip => tr(
        fa: 'بارکد QR و اشتراک‌گذاری',
        en: 'QR Code & Share',
        ru: 'QR-код и поделиться',
        zh: '二维码与分享',
      );
  String get configCopiedToast => tr(
        fa: 'لینک کانفیگ در کلیپ‌بورد کپی شد.',
        en: 'Config link copied.',
        ru: 'Ссылка конфига скопирована.',
        zh: '节点配置链接已复制。',
      );
  String get subscriptionLinkCopiedToast => tr(
        fa: 'لینک اشتراک در کلیپ‌بورد کپی شد.',
        en: 'Subscription link copied.',
        ru: 'Ссылка подписки скопирована.',
        zh: '订阅链接已复制。',
      );
  String get configExportUnavailableToast => tr(
        fa: 'امکان ساخت لینک اشتراک برای این کانفیگ وجود ندارد.',
        en: 'Cannot export share link for this config.',
        ru: 'Не удалось экспортировать ссылку для этого конфига.',
        zh: '无法导出此配置的分享链接。',
      );
  String get qrShareSubscriptionTitle => tr(
        fa: 'اشتراک‌گذاری لینک اشتراک',
        en: 'Share Subscription Link',
        ru: 'Поделиться подпиской',
        zh: '分享订阅链接',
      );
  String get qrShareConfigTitle => tr(
        fa: 'اشتراک‌گذاری کانفیگ',
        en: 'Share Server Config',
        ru: 'Поделиться сервером',
        zh: '分享节点配置',
      );
  String get copyLinkAction => tr(
        fa: 'کپی لینک',
        en: 'Copy Link',
        ru: 'Копировать',
        zh: '复制链接',
      );
  String get shareLinkAction => tr(
        fa: 'اشتراک‌گذاری',
        en: 'Share',
        ru: 'Поделиться',
        zh: '分享',
      );
  String get qrUnavailableFallback => tr(
        fa: 'پیش‌نمایش بارکد روی این پلتفرم در دسترس نیست؛ از دکمه کپی استفاده کنید.',
        en: 'QR preview is unavailable on this platform; please use Copy Link.',
        ru: 'QR-код недоступен на этой платформе; используйте копирование.',
        zh: '当前平台暂不支持二维码预览，请使用复制链接。',
      );

  // Enhanced Statistics & Battery Settings
  String get sessionTotalPrefix => tr(
        fa: 'مجموع',
        en: 'Total',
        ru: 'Всего',
        zh: '总计',
      );
  String get connectedDurationTitle => tr(
        fa: 'ساعت و مدت اتصال',
        en: 'Session Time',
        ru: 'Время сессии',
        zh: '连接时长',
      );
  String get noActiveTrafficHint => tr(
        fa: 'برای ثبت سرعت لحظه‌ای و نمودار زمانی متصل شوید',
        en: 'Connect to record live throughput & session timeline',
        ru: 'Подключитесь для записи графика скорости и времени сессии',
        zh: '连接后即可记录实时速率与流量图表',
      );
  String get batteryOptimizationTitle => tr(
        fa: 'بهینه‌سازی باتری اندروید',
        en: 'Android Battery Optimization',
        ru: 'Оптимизация батареи Android',
        zh: 'Android 电池优化',
      );
  String get batteryOptimizationSubtitle => tr(
        fa: 'برای جلوگیری از قطع شدن در خواب، روی «بدون محدودیت» تنظیم کنید',
        en: 'Set to Unrestricted to prevent Doze disconnections',
        ru: 'Установите «Без ограничений» для стабильной работы в фоне',
        zh: '请设为“无限制”以防锁屏或休眠后断流',
      );
  String get batteryUnrestrictedBadge => tr(
        fa: 'بدون محدودیت',
        en: 'Unrestricted',
        ru: 'Без ограничений',
        zh: '无限制',
      );
  String get batteryRestrictedBadge => tr(
        fa: 'محدودشده',
        en: 'Restricted',
        ru: 'Ограничено',
        zh: '受限制',
      );
  String get batteryBgRestrictedBadge => tr(
        fa: 'محدودیت پس‌زمینه!',
        en: 'Bg Restricted!',
        ru: 'Фон ограничен!',
        zh: '后台受限！',
      );
  String get batteryDataSaverBadge => tr(
        fa: 'محدودیت دیتا!',
        en: 'Data Restricted!',
        ru: 'Экономия трафика!',
        zh: '流量受限！',
      );
  String get powerGuideTitle => tr(
        fa: 'بهینه‌سازی باتری و فعالیت پس‌زمینه',
        en: 'Battery & Background Settings',
        ru: 'Батарея и работа в фоне',
        zh: '电池优化与后台权限',
      );
  String powerGuideBody({
    required bool ignoringBattery,
    required bool backgroundRestricted,
    required bool dataSaverRestricted,
  }) {
    if (language == AppLanguage.fa) {
      final statusLines = <String>[
        '• معافیت بهینه‌سازی باتری: ${ignoringBattery ? "فعال (بدون محدودیت)" : "غیرفعال (ممکن است در خواب متوقف شود)"}',
        '• محدودیت فعالیت پس‌زمینه اندروید: ${backgroundRestricted ? "فعال! (علت قطع ارتباط در خواب موبایل)" : "آزاد"}',
        '• محدودیت دیتای پس‌زمینه (Data Saver): ${dataSaverRestricted ? "فعال! (دیتای موبایل در پس‌زمینه مسدود می‌شود)" : "آزاد"}',
      ].join('\n');
      return '$statusLines\n\nبرای جلوگیری از قطع شدن اینترنت در زمان قفل صفحه روی گوشی‌های شیائومی (MIUI / HyperOS) و سامسونگ:\n۱. در تنظیمات باتری برنامه، گزینه «بدون محدودیت / No restrictions» را انتخاب کنید.\n۲. در تنظیمات برنامه (App Info)، دسترسی «داده پس‌زمینه / Allow background data usage» را روشن نگه دارید.\n\nنکته: برنامه هنگام بیدار شدن صفحه و باز کردن قفل، سوکت‌های خواب‌رفته را به‌صورت خودکار بازیابی می‌کند.';
    }
    if (language == AppLanguage.ru) {
      final statusLines = <String>[
        '• Исключение из экономии батареи: ${ignoringBattery ? "Включено (Без ограничений)" : "Выключено (может засыпать)"}',
        '• Ограничение фоновой работы: ${backgroundRestricted ? "ОГРАНИЧЕНО (рвёт сокеты при выключении экрана)" : "Разрешено"}',
        '• Фоновый трафик (Data Saver): ${dataSaverRestricted ? "ЗАБЛОКИРОВАНО (влияет на мобильную сеть в фоне)" : "Разрешено"}',
      ].join('\n');
      return '$statusLines\n\nЧтобы избежать зависания после блокировки экрана на Xiaomi (MIUI/HyperOS) и Samsung (OneUI):\n1. В настройках батареи выберите «Без ограничений».\n2. В разделе «О приложении» → «Трафик» включите передачу данных в фоне.\n\nПримечание: приложение также автоматически обновляет сокеты при пробуждении экрана.';
    }
    if (language == AppLanguage.zh) {
      final statusLines = <String>[
        '• 电池优化豁免：${ignoringBattery ? "已开启（无限制）" : "未开启（休眠时可能断开）"}',
        '• 系统后台限制：${backgroundRestricted ? "已限制！（熄屏后可能导致移动网络断流）" : "已允许"}',
        '• 后台流量限制 (Data Saver)：${dataSaverRestricted ? "已限制！（后台移动数据被阻止）" : "已允许"}',
      ].join('\n');
      return '$statusLines\n\n为防止小米 (MIUI/HyperOS) 和三星 (OneUI) 熄屏后网络停滞：\n1. 将本应用电池策略设为“无限制”。\n2. 在应用信息 -> 移动数据中开启“允许后台使用数据”。\n\n提示：屏幕唤醒或解锁时，应用也会自动重建休眠套接字。';
    }
    final statusLines = <String>[
      '• Battery Optimization Exemption: ${ignoringBattery ? "Unrestricted" : "Optimized (may sleep)"}',
      '• OS Background Restriction: ${backgroundRestricted ? "RESTRICTED (kills mobile sockets on screen off)" : "Allowed"}',
      '• Background Data Saver: ${dataSaverRestricted ? "ENABLED (blocks background cellular sockets)" : "Allowed"}',
    ].join('\n');
    return '$statusLines\n\nTo prevent stalled traffic after screen-off on Xiaomi (MIUI/HyperOS) & Samsung (OneUI):\n1. Set App Battery Usage to "Unrestricted / No restrictions".\n2. In App Info -> Mobile Data, enable "Allow background data usage".\n\nNote: Speedll Connect also automatically resets stale sleep sockets when the screen wakes or unlocks.';
  }

  String get openBatterySettingsButton => tr(
        fa: 'تنظیمات باتری اندروید',
        en: 'Battery Optimization Settings',
        ru: 'Настройки батареи',
        zh: '打开电池优化设置',
      );
  String get openAppSettingsButton => tr(
        fa: 'تنظیمات برنامه (شیائومی / سامسونگ)',
        en: 'App Info (Xiaomi / Samsung)',
        ru: 'О приложении (Xiaomi / Samsung)',
        zh: '应用信息（小米 / 三星）',
      );
  String get openDataSaverButton => tr(
        fa: 'آزادسازی دیتای پس‌زمینه',
        en: 'Allow Background Data',
        ru: 'Разрешить фоновый трафик',
        zh: '允许后台移动数据',
      );

  // About Us, Updates, Legal & Reset Settings
  String get aboutUsTitle => tr(
        fa: 'درباره ما',
        en: 'About Us',
        ru: 'О нас',
        zh: '关于我们',
      );
  String get aboutUsSubtitle => tr(
        fa: 'نسخه برنامه و هسته، شرایط استفاده، حریم خصوصی، مجوزها، کد منبع و تلگرام',
        en: 'App & core version, Terms, Privacy, Licenses, Source & Telegram',
        ru: 'Версия, Условия, Конфиденциальность, Лицензии, Код и Telegram',
        zh: '版本信息、服务条款、隐私政策、开源许可、源码与电报群',
      );
  String get appUpdateTitle => tr(
        fa: 'به‌روزرسانی برنامه',
        en: 'App Update',
        ru: 'Обновление приложения',
        zh: '检查更新',
      );
  String get appUpdateSubtitle => tr(
        fa: 'بررسی انتشار نسخه جدید از گیت‌هاب',
        en: 'Check official GitHub Releases for new versions',
        ru: 'Проверить новые релизы на GitHub',
        zh: '从 GitHub Releases 检查新版本',
      );
  String get checkingUpdatesLabel => tr(
        fa: 'در حال بررسی نسخه جدید...',
        en: 'Checking for updates...',
        ru: 'Проверка обновлений...',
        zh: '正在检查更新...',
      );
  String updateAvailableTitle(String version) => tr(
        fa: 'نسخه جدید $version منتشر شد',
        en: 'Update $version Available',
        ru: 'Доступно обновление $version',
        zh: '发现新版本 $version',
      );
  String updateAvailableBody(String current, String latest) => tr(
        fa: 'نسخه فعلی شما: $current\nجدیدترین نسخه رسمی: $latest',
        en: 'Installed version: $current\nLatest official release: $latest',
        ru: 'Текущая версия: $current\nПоследний релиз: $latest',
        zh: '当前安装版本：$current\n最新正式版本：$latest',
      );
  String get upToDateTitle => tr(
        fa: 'برنامه به‌روز است',
        en: 'You Are Up to Date',
        ru: 'Установлена последняя версия',
        zh: '已是最新版本',
      );
  String upToDateBody(String version) => tr(
        fa: 'شما هم‌اکنون از آخرین نسخه رسمی ($version) استفاده می‌کنید.',
        en: 'You are currently running the latest official release ($version).',
        ru: 'Вы используете актуальную версию ($version).',
        zh: '您当前使用的已是最新正式版（$version）。',
      );
  String get noPublishedReleaseTitle => tr(
        fa: 'انتشار عمومی جدیدی ثبت نشده است',
        en: 'No Published Release Yet',
        ru: 'Публичных релизов пока нет',
        zh: '暂未发布公开版本',
      );
  String get noPublishedReleaseBody => tr(
        fa: 'هنوز فایل نصب جدیدی در بخش Releases مخزن منتشر نشده است. می‌توانید صفحه انتشارها را در مرورگر بررسی کنید.',
        en: 'No public release package was found on GitHub Releases yet. You can open the Releases page directly.',
        ru: 'На GitHub Releases пока нет сборок. Вы можете открыть страницу релизов в браузере.',
        zh: 'GitHub Releases 页面暂未上传安装包，您可直接打开页面查看。',
      );
  String get updateCheckFailedTitle => tr(
        fa: 'خطا در بررسی به‌روزرسانی',
        en: 'Update Check Failed',
        ru: 'Ошибка проверки обновлений',
        zh: '检查更新失败',
      );
  String get updateCheckFailedBody => tr(
        fa: 'امکان دریافت اطلاعات نسخه از گیت‌هاب وجود نداشت. اتصال اینترنت را بررسی کنید یا صفحه انتشارها را باز کنید.',
        en: 'Could not reach GitHub Releases. Please verify your internet connection or open the Releases page.',
        ru: 'Не удалось связаться с GitHub Releases. Проверьте интернет или откройте страницу релизов.',
        zh: '无法连接 GitHub Releases，请检查网络或直接访问发布页面。',
      );
  String get downloadUpdateButton => tr(
        fa: 'دریافت از گیت‌هاب',
        en: 'Download from GitHub',
        ru: 'Скачать с GitHub',
        zh: '前往 GitHub 下载',
      );
  String get openReleasesButton => tr(
        fa: 'صفحه انتشارها (GitHub)',
        en: 'Open Releases Page',
        ru: 'Страница релизов',
        zh: '打开发布页面 (GitHub)',
      );
  String get recheckUpdatesButton => tr(
        fa: 'بررسی مجدد',
        en: 'Check Again',
        ru: 'Проверить снова',
        zh: '重新检查',
      );
  String get appTagline => tr(
        fa: 'کلاینت مدرن و متمرکز بر حریم خصوصی مبتنی بر هسته sing-box',
        en: 'Modern, privacy-focused VPN client powered by sing-box',
        ru: 'Современный VPN-клиент с фокусом на приватность на базе sing-box',
        zh: '基于 sing-box 内核的现代隐私优先 VPN 客户端',
      );
  String get versionAndUpdateSection => tr(
        fa: 'نسخه و به‌روزرسانی',
        en: 'Version & Updates',
        ru: 'Версия и обновления',
        zh: '版本与更新',
      );
  String get legalAndPrivacySection => tr(
        fa: 'قوانین، حریم خصوصی و مجوزها',
        en: 'Legal, Privacy & Licenses',
        ru: 'Правовая информация и лицензии',
        zh: '法律条款、隐私与许可',
      );
  String get sourceAndCommunitySection => tr(
        fa: 'کد منبع و راه‌های ارتباطی',
        en: 'Source Code & Community',
        ru: 'Исходный код и сообщество',
        zh: '源代码与社区',
      );
  String get termsOfServiceTitle => tr(
        fa: 'شرایط استفاده از خدمات',
        en: 'Terms of Service',
        ru: 'Условия использования',
        zh: '服务条款',
      );
  String get termsOfServiceBody => tr(
        fa: '۱. Speedll Connect صرفاً یک کلاینت نرم‌افزاری مدیریت اتصال شبکه است و هیچ سرور یا اشتراک پیش‌فرضی از طرف سازنده ارائه نمی‌شود.\n\n۲. مسئولیت تهیه، اعتبار و انطباق استفاده از کانفیگ‌ها و لینک‌های اشتراک واردشده با قوانین جاری بر عهده کاربر است.\n\n۳. نرم‌افزار «همان‌گونه که هست» (As-Is) و بدون تضمین پایداری سرورهای شخص ثالث ارائه می‌شود؛ با این حال تیم توسعه متعهد به بهبود مداوم امنیت و کیفیت برنامه است.\n\n۴. حقوق مالکیت معنوی هسته‌ها و کتابخانه‌های متن‌باز متعلق به نویسندگان اصلی آن‌هاست.',
        en: '1. Speedll Connect is strictly a client-side tunnel manager and does not bundle, operate, or sell any default VPN servers or subscriptions.\n\n2. Users are solely responsible for the configuration links and subscriptions they import and for lawful use under applicable regulations.\n\n3. This software is provided "as-is" without warranty regarding third-party server uptime or availability.\n\n4. All upstream open-source engines and libraries remain the property of their respective authors and licenses.',
        ru: '1. Speedll Connect является исключительно клиентским приложением и не предоставляет встроенных VPN-серверов или подписок.\n\n2. Пользователи несут полную ответственность за импортируемые конфигурации и соблюдение применимого законодательства.\n\n3. Программное обеспечение предоставляется «как есть» (As-Is) без гарантий работы сторонних серверов.\n\n4. Права на используемые библиотеки с открытым исходным кодом принадлежат их авторам.',
        zh: '1. Speedll Connect 仅作为客户端网络管理工具，不提供、不运营也不捆绑任何预设服务器或订阅。\n\n2. 用户对其导入的订阅链接与配置来源及合规使用负全部责任。\n\n3. 本软件按“原样”(As-Is) 提供，不对第三方服务器的稳定性或可用性做任何担保。\n\n4. 所有集成的开源内核及第三方库均归其原作者与各自开源协议所有。',
      );
  String get privacyPolicyTitle => tr(
        fa: 'سیاست حفظ حریم خصوصی',
        en: 'Privacy Policy',
        ru: 'Политика конфиденциальности',
        zh: '隐私政策',
      );
  String get privacyPolicyBody => tr(
        fa: '• بدون ردیابی و تبلیغات: Speedll Connect هیچ‌گونه SDK تبلیغاتی، ردیاب رفتاری یا ابزار آنالیتیکس ندارد.\n\n• ذخیره‌سازی کاملاً محلی و رمزنگاری‌شده: پروفایل‌ها، کلیدها و تنظیمات شما صرفاً روی دستگاه خودتان و در حافظه امن Android Keystore نگهداری می‌شوند (پشتیبان‌گیری ابری غیرفعال است).\n\n• ارتباطات شبکه: اتصال شبکه فقط زمانی برقرار می‌شود که به سرور انتخابی خود متصل شوید، اشتراک‌هایتان را به‌روز کنید، پینگ بگیرید یا خودتان دکمه «به‌روزرسانی برنامه» (ارتباط با api.github.com) را لمس کنید.\n\n• گزارش عیب‌یابی: هنگام کپی گزارش وضعیت، تمام رمزها، UUIDها و توکن‌های حساس به‌صورت خودکار حذف می‌شوند.',
        en: '• Zero Telemetry & Zero Ads: Speedll Connect includes no advertising SDKs, analytics trackers, or telemetry.\n\n• Encrypted Local-Only Storage: Server profiles, secrets, and settings remain strictly on your device using Android Keystore encrypted storage (cloud backup disabled).\n\n• Network Activity: Network requests occur solely when you connect to your chosen servers, refresh your subscription URLs, test ping, or manually check for updates via api.github.com.\n\n• Redacted Diagnostics: Diagnostic reports automatically scrub passwords, UUIDs, and tokens.',
        ru: '• Без рекламы и телеметрии: приложение не содержит рекламных SDK, трекеров и систем аналитики.\n\n• Локальное шифрование: профили, ключи и настройки хранятся только на вашем устройстве в защищённом хранилище Android Keystore (облачные бэкапы отключены).\n\n• Сетевая активность: запросы выполняются только при подключении к выбранным серверам, обновлении подписок, тесте скорости или проверке обновлений (api.github.com).\n\n• Очистка отчётов: при копировании диагностики все пароли, UUID и токены автоматически удаляются.',
        zh: '• 零追踪、无广告：Speedll Connect 不包含任何广告 SDK、行为追踪或第三方统计分析。\n\n• 本地加密存储：节点、密钥及配置仅保存在本地 Android Keystore 安全存储中（已禁用云备份）。\n\n• 网络请求透明：仅在连接所选节点、更新订阅、测速或您手动检查更新（访问 api.github.com）时发起网络请求。\n\n• 诊断报告脱敏：导出状态报告时会自动清除密码、UUID 与敏感令牌。',
      );
  String get thirdPartyLicensesTitle => tr(
        fa: 'مجوزهای شخص ثالث',
        en: 'Third-Party Licenses',
        ru: 'Лицензии стороннего ПО',
        zh: '第三方开源许可',
      );
  String get thirdPartyLicensesSummary => tr(
        fa: 'Speedll Connect از پروژه‌ها و کتابخانه‌های متن‌باز زیر استفاده می‌کند:\n\n• sing-box / libbox (v1.14.4) — GNU GPL v3.0+\n• Flutter & Dart SDK — BSD 3-Clause License\n• flutter_riverpod — MIT License\n• ZXing Core (QR Encoder) — Apache License 2.0\n• flutter_secure_storage — BSD 3-Clause License\n\nوضعیت مجوز پروژه نهایی Speedll Connect نیز پیش از توزیع عمومی مطابق فایل LICENSE-PENDING.md و قوانین هسته upstream بررسی می‌شود.',
        en: 'Speedll Connect builds upon the following open-source components:\n\n• sing-box / libbox (v1.14.4) — GNU GPL v3.0+\n• Flutter & Dart SDK — BSD 3-Clause License\n• flutter_riverpod — MIT License\n• ZXing Core (QR Encoder) — Apache License 2.0\n• flutter_secure_storage — BSD 3-Clause License\n\nNotice: Final Speedll Connect project licensing terms remain subject to upstream engine compliance as noted in LICENSE-PENDING.md.',
        ru: 'Speedll Connect использует следующие компоненты с открытым исходным кодом:\n\n• sing-box / libbox (v1.14.4) — GNU GPL v3.0+\n• Flutter & Dart SDK — BSD 3-Clause License\n• flutter_riverpod — MIT License\n• ZXing Core (QR Encoder) — Apache License 2.0\n• flutter_secure_storage — BSD 3-Clause License\n\nПримечание: итоговая лицензия проекта согласуется с требованиями ядра upstream (см. LICENSE-PENDING.md).',
        zh: 'Speedll Connect 基于以下开源组件构建：\n\n• sing-box / libbox (v1.14.4) — GNU GPL v3.0+\n• Flutter & Dart SDK — BSD 3-Clause License\n• flutter_riverpod — MIT License\n• ZXing Core (QR Encoder) — Apache License 2.0\n• flutter_secure_storage — BSD 3-Clause License\n\n注：应用最终许可条款将遵循上游内核合规要求（详见 LICENSE-PENDING.md）。',
      );
  String get viewAllPackageLicensesButton => tr(
        fa: 'مشاهده کامل مجوزهای کتابخانه‌ها',
        en: 'View Full Library Licenses',
        ru: 'Показать все лицензии библиотек',
        zh: '查看完整第三方库许可',
      );
  String get sourceCodeTitle => tr(
        fa: 'کد منبع (Source Code)',
        en: 'Source Code',
        ru: 'Исходный код',
        zh: '源代码 (Source Code)',
      );
  String get sourceCodeSubtitle => 'github.com/mojtaba-glx/Speedll-Connect';
  String get sourceCodeCopiedToast => tr(
        fa: 'نشانی مخزن کد منبع کپی شد.',
        en: 'Source repository URL copied.',
        ru: 'Ссылка на репозиторий скопирована.',
        zh: '仓库地址已复制。',
      );
  String get telegramChannelTitle => tr(
        fa: 'کانال تلگرام',
        en: 'Telegram Channel',
        ru: 'Telegram-канал',
        zh: 'Telegram 频道',
      );
  String get telegramComingSoonBadge => tr(
        fa: 'به‌زودی',
        en: 'Soon',
        ru: 'Скоро',
        zh: '即将推出',
      );
  String get telegramSubtitleConfigured => tr(
        fa: 'عضویت در کانال رسمی برای اطلاعیه‌ها و نسخه‌های جدید',
        en: 'Join the official channel for announcements & releases',
        ru: 'Присоединяйтесь к официальному каналу для новостей и релизов',
        zh: '加入官方频道获取公告与新版本通知',
      );
  String get telegramSubtitlePending => tr(
        fa: 'نشانی کانال رسمی در این نسخه هنوز ثبت نشده است',
        en: 'Official channel handle pending in this build',
        ru: 'Адрес канала пока не указан в этой сборке',
        zh: '当前版本暂未配置官方频道链接',
      );
  String get telegramNotConfiguredBody => tr(
        fa: 'نشانی کانال رسمی تلگرام هنوز برای این نسخه ثبت نشده است. برای دریافت اطلاعیه‌ها و نسخه‌های جدید می‌توانید بخش Releases مخزن گیت‌هاب را دنبال کنید.',
        en: 'No official Telegram channel URL has been configured for this build yet. You can follow GitHub Releases for official updates.',
        ru: 'Ссылка на официальный Telegram-канал пока не добавлена. Следите за обновлениями в разделе Releases на GitHub.',
        zh: '此版本尚未配置官方 Telegram 频道。您可前往 GitHub Releases 获取最新动态。',
      );
  String get linkOpenFailedToast => tr(
        fa: 'مرورگر یافت نشد؛ آدرس در کلیپ‌بورد کپی شد.',
        en: 'Could not open browser; link copied instead.',
        ru: 'Не удалось открыть браузер; ссылка скопирована.',
        zh: '未能打开浏览器，链接已复制到剪贴板。',
      );

  String get resetSettingsSectionTitle => tr(
        fa: 'بازنشانی',
        en: 'Reset',
        ru: 'Сброс',
        zh: '重置',
      );
  String get resetSettingsTitle => tr(
        fa: 'بازنشانی تنظیمات',
        en: 'Reset Settings',
        ru: 'Сбросить настройки',
        zh: '重置设置',
      );
  String get resetSettingsSubtitle => tr(
        fa: 'بازگردانی مسیریابی، DNS، تم، زبان و حالت هوشمند به پیش‌فرض (سرورها حفظ می‌شوند)',
        en: 'Restore routing, DNS, theme, language & smart mode to defaults (servers kept)',
        ru: 'Сброс маршрутизации, DNS, темы, языка и умного режима (серверы сохранятся)',
        zh: '将分流、DNS、主题、语言和智能模式恢复默认（保留已保存的服务器）',
      );
  String get resetSettingsConfirmTitle => tr(
        fa: 'بازنشانی تنظیمات به پیش‌فرض؟',
        en: 'Reset All Settings?',
        ru: 'Сбросить все настройки?',
        zh: '确认重置所有设置？',
      );
  String get resetSettingsConfirmBody => tr(
        fa: 'تمامی تنظیمات مسیریابی، DNS، IPv6، Sniffing، Mux، Kill Switch، تم و زبان به حالت پیش‌فرض بازمی‌گردد. سرورها و لینک‌های اشتراک شما حذف نمی‌شوند.',
        en: 'All routing, DNS, IPv6, Sniffing, Mux, Kill Switch, theme, and language options will return to defaults. Your saved servers and subscriptions will stay intact.',
        ru: 'Все параметры маршрутизации, DNS, IPv6, Sniffing, Mux, Kill Switch, тема и язык вернутся к исходным. Ваши серверы и подписки останутся нетронутыми.',
        zh: '所有路由、DNS、IPv6、嗅探、Mux、Kill Switch、主题与语言都将恢复出厂默认值。您保存的服务器和订阅不会丢失。',
      );
  String get resetSettingsConfirmAction => tr(
        fa: 'بازنشانی',
        en: 'Reset',
        ru: 'Сбросить',
        zh: '确认重置',
      );
  String get resetSettingsDoneToast => tr(
        fa: 'تمامی تنظیمات به حالت پیش‌فرض بازنشانی شد.',
        en: 'All settings restored to defaults.',
        ru: 'Все настройки сброшены по умолчанию.',
        zh: '已将所有设置恢复为默认。',
      );

  // Android Quick Settings Tile
  String get quickSettingsTileTitle => tr(
        fa: 'کاشی نوار وضعیت سریع (Quick Settings)',
        en: 'Quick Settings Notification Tile',
        ru: 'Плитка быстрых настроек',
        zh: '通知栏快捷开关磁贴',
      );
  String get quickSettingsTileSubtitle => tr(
        fa: 'افزودن دکمه اتصال/قطع مستقیم به منوی بالای گوشی (کنار وای‌فای و دیتا)',
        en: 'Add one-tap VPN toggle to Android Quick Settings next to Wi-Fi & Data',
        ru: 'Добавить кнопку быстрого включения VPN в шторку уведомлений',
        zh: '在手机下拉控制中心添加一键开关 VPN 磁贴',
      );
  String get quickSettingsTileAddedToast => tr(
        fa: 'دکمه سریع Speedll Connect به نوار بالای گوشی اضافه شد.',
        en: 'Speedll Connect tile added to Quick Settings.',
        ru: 'Плитка Speedll Connect добавлена в шторку.',
        zh: 'Speedll Connect 已添加到快捷开关。',
      );
  String get quickSettingsTileAlreadyAddedToast => tr(
        fa: 'این دکمه هم‌اکنون در نوار تنظیمات سریع گوشی شما فعال است.',
        en: 'Quick Settings tile is already active in your shade.',
        ru: 'Плитка уже добавлена в панель быстрых настроек.',
        zh: '快捷开关磁贴已在控制中心启用。',
      );
  String get quickSettingsTileDeniedToast => tr(
        fa: 'افزودن کاشی تایید نشد؛ می‌توانید دستی از ویرایش نوار بالا اضافه کنید.',
        en: 'Tile request dismissed; you can add it manually from Quick Settings edit.',
        ru: 'Запрос отклонён; вы можете добавить плитку вручную в шторке.',
        zh: '未添加磁贴，您可下拉通知栏点击编辑手动添加。',
      );
  String get quickSettingsTileManualGuideTitle => tr(
        fa: 'افزودن به نوار وضعیت سریع',
        en: 'Add to Quick Settings',
        ru: 'Добавить в быстрые настройки',
        zh: '添加到快捷开关',
      );
  String get quickSettingsTileManualGuideBody => tr(
        fa: 'برای افزودن دکمه Speedll Connect:\n۱. نوار بالای صفحه گوشی را دو بار به پایین بکشید.\n۲. روی آیکون «ویرایش» (مداد یا مربع ویرایش) بزنید.\n۳. کاشی «Speedll Connect» را به ردیف آیکون‌های بالا بکشید.\n\nبا یک لمس اتصال برقرار/قطع می‌شود و با نگه داشتن آن برنامه باز می‌گردد.',
        en: 'To add Speedll Connect to your Quick Settings:\n1. Swipe down twice from the top of your screen.\n2. Tap Edit (pencil icon).\n3. Drag "Speedll Connect" into your active tiles.\n\nTap to toggle VPN; press & hold to open the app.',
        ru: 'Чтобы добавить плитку Speedll Connect:\n1. Дважды проведите пальцем вниз от верхнего края экрана.\n2. Нажмите значок редактирования (карандаш).\n3. Перетащите плитку «Speedll Connect» на активную панель.\n\nНажмите для подключения/отключения, удерживайте для открытия приложения.',
        zh: '手动添加 Speedll Connect 快捷开关：\n1. 从屏幕顶部下拉两次打开快捷面板。\n2. 点击“编辑”（铅笔图标）。\n3. 将 “Speedll Connect” 拖入上方快捷开关栏。\n\n轻触可一键开关 VPN，长按可打开应用。',
      );
  String get quickSettingsGotItButton => tr(
        fa: 'متوجه شدم',
        en: 'Got it',
        ru: 'Понятно',
        zh: '知道了',
      );

  // Import Dialog & QR Scanner
  String get importDialogSubtitle => tr(
        fa: 'لینک اشتراک (HTTPS)، بارکد QR، فایل JSON/Clash یا لینک کانفیگ را وارد کنید:',
        en: 'Paste a subscription link (HTTPS), QR code, JSON/Clash, or config URI:',
        ru: 'Вставьте ссылку подписки (HTTPS), QR-код, JSON/Clash или URI конфига:',
        zh: '请输入订阅链接 (HTTPS)、二维码、JSON/Clash 或节点配置链接：',
      );
  String get importNameHint => tr(
        fa: 'نام اشتراک (اختیاری — مثلاً VIP)',
        en: 'Subscription name (optional — e.g. VIP)',
        ru: 'Название подписки (необязательно)',
        zh: '订阅名称（可选，如 VIP）',
      );
  String get pasteFromClipboard => tr(
        fa: 'جای‌گذاری',
        en: 'Paste',
        ru: 'Вставить',
        zh: '粘贴',
      );
  String get scanQrShortLabel => tr(
        fa: 'اسکن QR',
        en: 'Scan QR',
        ru: 'Скан QR',
        zh: '扫码导入',
      );
  String get importInputHint => tr(
        fa: 'https://.../all.txt  یا  vless://...  یا  vmess://...',
        en: 'https://.../all.txt  or  vless://...  or  vmess://...',
        ru: 'https://.../all.txt  или  vless://...  или  vmess://...',
        zh: 'https://.../all.txt 或 vless://... 或 vmess://...',
      );
  String get addServersAction => tr(
        fa: 'افزودن سرورها',
        en: 'Add Servers',
        ru: 'Добавить серверы',
        zh: '添加节点',
      );
  String get importEmptyInputError => tr(
        fa: 'لطفاً لینک کانفیگ، آدرس اشتراک یا بارکد QR را وارد کنید.',
        en: 'Please enter a config link, subscription URL, or scan a QR code.',
        ru: 'Введите ссылку на конфиг, URL подписки или отсканируйте QR-код.',
        zh: '请输入配置链接、订阅地址或扫描二维码。',
      );
  String get importInvalidFormatError => tr(
        fa: 'قالب لینک یا محتوا نامعتبر است.',
        en: 'Invalid link or configuration format.',
        ru: 'Неверный формат ссылки или конфигурации.',
        zh: '无效的链接或配置格式。',
      );
  String get importFetchFailedError => tr(
        fa: 'خطا در دریافت یا اعتبارسنجی لینک اشتراک.',
        en: 'Failed to fetch or validate subscription URL.',
        ru: 'Не удалось загрузить или проверить ссылку подписки.',
        zh: '获取或验证订阅链接失败。',
      );
  String get importStatusOnlyInfoError => tr(
        fa: 'این محتوا فقط شامل ردیف اطلاعات وضعیت است و کانفیگ قابل اتصال ندارد.',
        en: 'This payload only contains a status notice with no connectable servers.',
        ru: 'Содержит только строку статуса без доступных серверов.',
        zh: '该内容仅包含状态提示，没有可连接的节点。',
      );
  String importSavedAndConnectingToast(int count) => tr(
        fa: 'تعداد $count سرور ذخیره شد؛ اتصال به سرور جدید آغاز گردید.',
        en: 'Saved $count server(s); connecting to the new server…',
        ru: 'Сохранено серверов: $count. Подключение…',
        zh: '已保存 $count 个节点，正在连接…',
      );
  String get importStatusOnlySavedToast => tr(
        fa: 'اشتراک ذخیره شد، اما در حال حاضر فقط ردیف وضعیت (منقضی/نامعتبر) دارد.',
        en: 'Subscription saved, but it currently reports an expired/status notice only.',
        ru: 'Подписка сохранена, но сейчас содержит только статус (истекла/нет серверов).',
        zh: '订阅已保存，但当前仅返回状态提示（已过期或无可用节点）。',
      );

  // Expired & Status Nodes
  String get expiredBadge => tr(
        fa: 'منقضی شده',
        en: 'Expired',
        ru: 'Истекла',
        zh: '已过期',
      );
  String get statusNodeBadge => tr(
        fa: 'اطلاعات اشتراک',
        en: 'Status',
        ru: 'Статус',
        zh: '状态信息',
      );
  String get subscriptionUpdatedExpiredToast => tr(
        fa: 'به‌روزرسانی انجام شد: اشتراک منقضی شده یا سرور فعالی ندارد.',
        en: 'Updated: subscription has expired or has no active servers.',
        ru: 'Обновлено: подписка истекла или не содержит активных серверов.',
        zh: '已更新：订阅已过期或暂无可用节点。',
      );
  String get subscriptionExpiredConnectError => tr(
        fa: 'اشتراک شما به پایان رسیده است. لطفاً اشتراک را تمدید و به‌روزرسانی کنید.',
        en: 'Your subscription has expired. Please renew and refresh it.',
        ru: 'Срок действия вашей подписки истёк. Продлите и обновите её.',
        zh: '您的订阅已过期，请续费后刷新订阅。',
      );
  String get infoNodeNotConnectableError => tr(
        fa: 'این ردیف فقط اطلاعات وضعیت اشتراک است و قابل اتصال نیست.',
        en: 'This entry is a subscription status notice and cannot be connected.',
        ru: 'Эта строка является уведомлением о статусе подписки и не для подключения.',
        zh: '此条目仅为订阅状态提示，无法连接。',
      );

  // Native QR Scanner Overlay
  String get qrScannerTitle => tr(
        fa: 'اسکن بارکد QR کانفیگ یا اشتراک',
        en: 'Scan Config or Subscription QR',
        ru: 'Сканировать QR-код конфига или подписки',
        zh: '扫描节点或订阅二维码',
      );
  String get qrScannerSubtitle => tr(
        fa: 'بارکد QR را داخل کادر آبی قرار دهید',
        en: 'Align the QR code inside the blue frame',
        ru: 'Поместите QR-код внутрь синей рамки',
        zh: '将二维码置于蓝色取景框内',
      );
  String get qrScannerCancel => tr(
        fa: 'انصراف و بازگشت',
        en: 'Cancel & Back',
        ru: 'Отмена',
        zh: '取消返回',
      );
  String get qrPermissionDeniedError => tr(
        fa: 'مجوز دسترسی به دوربین برای اسکن QR داده نشد.',
        en: 'Camera permission is required to scan QR codes.',
        ru: 'Для сканирования QR-кода требуется разрешение камеры.',
        zh: '需要相机权限才能扫描二维码。',
      );
  String get qrNoCameraError => tr(
        fa: 'دوربین فعالی روی دستگاه یافت نشد.',
        en: 'No active camera found on this device.',
        ru: 'На устройстве не найдена активная камера.',
        zh: '未检测到可用相机。',
      );
  String get qrOpenCameraFailedError => tr(
        fa: 'خطا در باز کردن دوربین گوشی.',
        en: 'Failed to open device camera.',
        ru: 'Не удалось открыть камеру устройства.',
        zh: '打开设备相机失败。',
      );
  String get qrConfigPreviewError => tr(
        fa: 'تنظیم تصویر دوربین ناموفق بود.',
        en: 'Failed to configure camera preview.',
        ru: 'Не удалось настроить предпросмотр камеры.',
        zh: '配置相机预览失败。',
      );
}
