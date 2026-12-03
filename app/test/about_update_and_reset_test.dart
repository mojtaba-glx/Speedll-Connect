import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speedll_connect_app/application/connection/connection_controller.dart';
import 'package:speedll_connect_app/application/localization/app_strings.dart';
import 'package:speedll_connect_app/application/localization/locale_controller.dart';
import 'package:speedll_connect_app/application/theme/theme_controller.dart';
import 'package:speedll_connect_app/domain/connection/connection_phase.dart';
import 'package:speedll_connect_app/domain/engine/android_vpn_engine_adapter.dart';
import 'package:speedll_connect_app/domain/engine/connection_engine.dart';
import 'package:speedll_connect_app/domain/links/app_link_service.dart';
import 'package:speedll_connect_app/domain/update/app_update_service.dart';
import 'package:speedll_connect_app/domain/version/app_version.dart';
import 'package:speedll_connect_app/presentation/home/widgets/about_app_page.dart';
import 'package:speedll_connect_app/presentation/home/widgets/settings_panel.dart';
import 'package:speedll_subscription/speedll_subscription.dart';

class _StubConnectionEngine extends AndroidVpnEngineAdapter {
  _StubConnectionEngine()
      : super(
            eventChannel:
                const EventChannel('app.speedll.connect/test_events'));

  final StreamController<ConnectionPhase> _controller =
      StreamController<ConnectionPhase>.broadcast();

  @override
  String get engineId => 'stub-engine';

  @override
  Stream<ConnectionPhase> get connectionPhases => _controller.stream;

  @override
  Future<void> connect(ServerProfile profile) async {
    _controller.add(ConnectionPhase.connected);
  }

  @override
  Future<void> disconnect() async {
    _controller.add(ConnectionPhase.disconnected);
  }

  @override
  Future<EngineCapabilityReport> inspectProfile(ServerProfile profile) async {
    return const EngineCapabilityReport(supported: true, reasons: []);
  }
}

class _FakeAppLinkService implements AppLinkService {
  final List<String> openedUrls = <String>[];

  @override
  Future<bool> openExternalUrl(String url) async {
    if (PlatformAppLinkService.parseSafeHttpsUri(url) == null) return false;
    openedUrls.add(url);
    return true;
  }
}

void main() {
  setUp(() {
    FlutterSecureStorage.clearFallbackStore();
  });

  test('PlatformAppLinkService only permits clean https URLs', () {
    expect(
      PlatformAppLinkService.parseSafeHttpsUri(
        'https://github.com/mojtaba-glx/Speedll-Connect',
      ),
      isNotNull,
    );
    expect(
      PlatformAppLinkService.parseSafeHttpsUri('http://github.com/test'),
      isNull,
    );
    expect(
      PlatformAppLinkService.parseSafeHttpsUri('javascript:alert(1)'),
      isNull,
    );
    expect(
      PlatformAppLinkService.parseSafeHttpsUri('file:///etc/passwd'),
      isNull,
    );
    expect(
      PlatformAppLinkService.parseSafeHttpsUri(
          'https://user:pass@github.com/a'),
      isNull,
    );
  });

  test('AppUpdateService detects newer GitHub release, up-to-date, and 404',
      () async {
    final newerService = AppUpdateService(
      httpGet: (_) async => (
        statusCode: 200,
        body: jsonEncode(<String, dynamic>{
          'tag_name': 'v1.12.0',
          'html_url':
              'https://github.com/mojtaba-glx/Speedll-Connect/releases/tag/v1.12.0',
          'body': 'Improved HyperOS mobile data recovery.',
          'draft': false,
          'prerelease': false,
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'Speedll-Connect-v1.12.0-arm64.apk',
              'browser_download_url':
                  'https://github.com/mojtaba-glx/Speedll-Connect/releases/download/v1.12.0/Speedll-Connect-arm64.apk',
            },
            <String, dynamic>{
              'name': 'Speedll-Connect-v1.12.0.apk',
              'browser_download_url':
                  'https://github.com/mojtaba-glx/Speedll-Connect/releases/download/v1.12.0/Speedll-Connect.apk',
            },
          ],
        }),
      ),
    );
    final updateResult = await newerService.checkForUpdates(
      currentVersion: '1.11.0',
    );
    expect(updateResult.status, equals(AppUpdateStatus.updateAvailable));
    expect(updateResult.latestVersion, equals('1.12.0'));
    expect(
      updateResult.downloadUrl,
      equals(
        'https://github.com/mojtaba-glx/Speedll-Connect/releases/download/v1.12.0/Speedll-Connect.apk',
      ),
    );
    expect(updateResult.releaseNotes, contains('HyperOS'));

    final sameService = AppUpdateService(
      httpGet: (_) async => (
        statusCode: 200,
        body: jsonEncode(<String, dynamic>{
          'tag_name': 'v1.11.0',
          'html_url': AppVersion.releasesUrl,
          'draft': false,
          'prerelease': false,
        }),
      ),
    );
    final upToDateResult = await sameService.checkForUpdates(
      currentVersion: '1.11.0',
    );
    expect(upToDateResult.status, equals(AppUpdateStatus.upToDate));

    final windowsService = AppUpdateService(
      preferWindowsAssets: true,
      httpGet: (_) async => (
        statusCode: 200,
        body: jsonEncode(<String, dynamic>{
          'tag_name': 'v1.12.0',
          'html_url':
              'https://github.com/mojtaba-glx/Speedll-Connect/releases/tag/v1.12.0',
          'draft': false,
          'prerelease': false,
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'Speedll-Connect-v1.12.0.apk',
              'browser_download_url':
                  'https://github.com/mojtaba-glx/Speedll-Connect/releases/download/v1.12.0/Speedll-Connect.apk',
            },
            <String, dynamic>{
              'name': 'Speedll-Connect-Windows-v1.12.0.zip',
              'browser_download_url':
                  'https://github.com/mojtaba-glx/Speedll-Connect/releases/download/v1.12.0/Speedll-Connect-Windows-v1.12.0.zip',
            },
            <String, dynamic>{
              'name': 'Speedll-Connect-Windows-v1.12.0.exe',
              'browser_download_url':
                  'https://github.com/mojtaba-glx/Speedll-Connect/releases/download/v1.12.0/Speedll-Connect-Windows-v1.12.0.exe',
            },
          ],
        }),
      ),
    );
    final windowsResult = await windowsService.checkForUpdates(
      currentVersion: '1.11.0',
    );
    expect(
      windowsResult.downloadUrl,
      endsWith('Speedll-Connect-Windows-v1.12.0.exe'),
    );

    final notFoundService = AppUpdateService(
      httpGet: (_) async => (statusCode: 404, body: '{"message":"Not Found"}'),
    );
    final noReleaseResult = await notFoundService.checkForUpdates();
    expect(noReleaseResult.status, equals(AppUpdateStatus.noPublishedRelease));
  });

  test('resetAllSettings restores defaults while preserving saved profiles',
      () async {
    final container = ProviderContainer(
      overrides: [
        connectionEngineProvider.overrideWithValue(_StubConnectionEngine()),
      ],
    );
    addTearDown(container.dispose);

    const sampleProfile = ServerProfile(
      id: 'srv-1',
      displayName: 'Germany Server',
      protocol: 'vless',
      source: ProfileSource.manual,
      serverAddress: '198.51.100.20',
      serverPort: 443,
      extraParams: {'uuid': '00000000-0000-0000-0000-000000000001'},
    );

    await container
        .read(profilesListProvider.notifier)
        .addProfiles(<ServerProfile>[sampleProfile]);
    await container
        .read(connectionControllerProvider.notifier)
        .setSmartMode(true);
    await container
        .read(connectionControllerProvider.notifier)
        .updateRoutingOptions(
          const SingboxRoutingOptions(
            region: RoutingRegion.global,
            bypassLan: false,
            bypassIranDomains: false,
            directDnsServer: '178.22.122.100',
            remoteDnsServer: '8.8.8.8',
            enableTrafficSniffing: true,
            enableMux: true,
            killSwitch: true,
            enableIpv6: false,
          ),
        );
    await container
        .read(themePresetProvider.notifier)
        .setPreset(SpeedllThemePreset.oceanBlue);
    await container
        .read(localeControllerProvider.notifier)
        .setLanguage(AppLanguage.en);

    await container
        .read(connectionControllerProvider.notifier)
        .resetAllSettings();
    await container.read(themePresetProvider.notifier).resetToDefault();
    await container.read(localeControllerProvider.notifier).resetToDefault();

    final connState = container.read(connectionControllerProvider);
    expect(connState.isSmartMode, isFalse);
    expect(connState.routingOptions.enableIpv6, isTrue);
    expect(connState.routingOptions.directDnsServer, equals('8.8.8.8'));
    expect(connState.routingOptions.enableMux, isFalse);
    expect(connState.routingOptions.killSwitch, isFalse);
    expect(connState.routingOptions.enableTrafficSniffing, isFalse);
    expect(connState.routingOptions.bypassLan, isTrue);
    expect(connState.routingOptions.bypassIranDomains, isTrue);
    expect(connState.routingOptions.remoteDnsServer, equals('1.1.1.1'));
    expect(
      container.read(themePresetProvider),
      equals(SpeedllThemePreset.royalPurple),
    );
    expect(container.read(profilesListProvider).length, equals(1));
  });

  testWidgets(
      'SettingsPanel opens About Us, App Update, Background guide, and resets settings',
      (tester) async {
    const vpnChannel = MethodChannel('app.speedll.connect/vpn');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      vpnChannel,
      (call) async {
        if (call.method == 'getPowerAndBackgroundStatus') {
          return <String, dynamic>{
            'ignoringBatteryOptimizations': false,
            'backgroundRestricted': true,
            'dataSaverRestricted': false,
          };
        }
        return true;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(vpnChannel, null);
    });

    final fakeLinks = _FakeAppLinkService();
    final fakeUpdater = AppUpdateService(
      httpGet: (_) async => (
        statusCode: 200,
        body: jsonEncode(<String, dynamic>{
          'tag_name': 'v1.14.0',
          'html_url': AppVersion.releasesUrl,
          'draft': false,
          'prerelease': false,
        }),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectionEngineProvider.overrideWithValue(_StubConnectionEngine()),
          appLinkServiceProvider.overrideWithValue(fakeLinks),
          appUpdateServiceProvider.overrideWithValue(fakeUpdater),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SettingsPanel(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Battery tile surfaces OS Background Restriction badge and Xiaomi/Samsung guide
    final bgBadge = find.text('محدودیت پس‌زمینه!');
    await tester.scrollUntilVisible(bgBadge, 250);
    expect(bgBadge, findsOneWidget);
    await tester.tap(bgBadge);
    await tester.pumpAndSettle();
    expect(find.text('بهینه‌سازی باتری و فعالیت پس‌زمینه'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    // Navigate to About Us ("درباره ما")
    final aboutTile = find.text('درباره ما');
    await tester.scrollUntilVisible(aboutTile, 250);
    await tester.tap(aboutTile);
    await tester.pumpAndSettle();

    expect(find.byType(AboutAppPage), findsOneWidget);
    expect(find.text(AppVersion.fullVersion), findsOneWidget);
    expect(find.text(AppVersion.coreEngineVersion), findsOneWidget);
    expect(find.text('شرایط استفاده از خدمات'), findsOneWidget);
    expect(find.text('سیاست حفظ حریم خصوصی'), findsOneWidget);
    expect(find.text('مجوزهای شخص ثالث'), findsOneWidget);
    expect(find.text('کد منبع (Source Code)'), findsOneWidget);
    expect(find.text('کانال تلگرام'), findsOneWidget);

    // Tap Source Code -> calls external https launcher
    final sourceTile = find.text('کد منبع (Source Code)');
    await tester.scrollUntilVisible(sourceTile, 200);
    await tester.tap(sourceTile);
    await tester.pumpAndSettle();
    expect(fakeLinks.openedUrls, contains(AppVersion.sourceCodeUrl));

    // Check Terms of Service dialog
    await tester.tap(find.text('شرایط استفاده از خدمات'));
    await tester.pumpAndSettle();
    expect(find.text('بستن'), findsOneWidget);
    await tester.tap(find.text('بستن'));
    await tester.pumpAndSettle();

    // Trigger App Update dialog from About Us
    final updateTile = find.text('به‌روزرسانی برنامه');
    await tester.scrollUntilVisible(updateTile, -200);
    await tester.tap(updateTile);
    await tester.pumpAndSettle();
    expect(find.text('نسخه جدید v1.14.0 منتشر شد'), findsOneWidget);
    await tester.tap(find.text('بستن'));
    await tester.pumpAndSettle();

    // Go back to SettingsPanel and verify Reset Settings button at bottom
    await tester.pageBack();
    await tester.pumpAndSettle();

    final resetTile = find.text('بازنشانی تنظیمات');
    await tester.scrollUntilVisible(resetTile, 250);
    await tester.tap(resetTile);
    await tester.pumpAndSettle();
    expect(find.text('بازنشانی تنظیمات به پیش‌فرض؟'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('بازنشانی'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('تمامی تنظیمات به حالت پیش‌فرض بازنشانی شد.'),
        findsOneWidget);
  });
}
