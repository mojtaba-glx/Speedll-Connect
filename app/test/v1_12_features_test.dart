import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speedll_connect_app/application/connection/connection_controller.dart';
import 'package:speedll_connect_app/application/localization/app_strings.dart';
import 'package:speedll_connect_app/application/localization/locale_controller.dart';
import 'package:speedll_connect_app/application/theme/theme_controller.dart';
import 'package:speedll_connect_app/data/storage/secure_profile_storage.dart';
import 'package:speedll_connect_app/domain/format/traffic_formatter.dart';
import 'package:speedll_connect_app/domain/ping/ping_service.dart';
import 'package:speedll_connect_app/domain/ping/smart_speed_service.dart';
import 'package:speedll_connect_app/domain/profiles/country_flag_resolver.dart';
import 'package:speedll_connect_app/presentation/home/widgets/language_onboarding_dialog.dart';
import 'package:speedll_connect_app/presentation/home/widgets/select_server_dialog.dart';
import 'package:speedll_connect_app/presentation/home/widgets/settings_panel.dart';
import 'package:speedll_subscription/speedll_subscription.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.clearFallbackStore();
  });

  ServerProfile makeVless(String id, String name, String host) {
    return ServerProfile(
      id: id,
      displayName: name,
      protocol: 'vless',
      source: ProfileSource.subscription,
      serverAddress: host,
      serverPort: 443,
      extraParams: const <String, dynamic>{
        'subscriptionId': 'sub_smart',
        'uuid': '11111111-1111-1111-1111-111111111111',
      },
    );
  }

  test('SmartSpeedService prefers real Download/Upload server over low-TCP dead or throttled server and caches results', () async {
    final pDeadLowPing = makeVless('srv-dead', '🇮🇷 Relay 1', '198.51.100.10');
    final pSlowLowPing = makeVless('srv-slow', '🇹🇷 Slow 2', '198.51.100.20');
    final pFastBalanced = makeVless('srv-fast', '🇩🇪 Fast 3', '198.51.100.30');

    final pingService = PingService(
      customProber: (profile) async {
        return switch (profile.id) {
          'srv-dead' => 25, // lowest TCP ping, dead tunnel
          'srv-slow' => 70, // throttled server
          'srv-fast' => 140, // higher TCP ping, fastest real throughput
          _ => -1,
        };
      },
    );

    var nativeCalls = 0;
    final smartService = SmartSpeedService(
      pingService: pingService,
      enableInFlutterTest: true,
      nativeBenchmarker: (configJson, candidateIds, {maxFinalists = 5}) async {
        nativeCalls++;
        final decoded = jsonDecode(configJson) as Map<String, dynamic>;
        expect(decoded['outbounds'], isA<List<dynamic>>());
        expect(candidateIds, containsAll(<String>['srv-dead', 'srv-slow', 'srv-fast']));

        return <Map<String, dynamic>>[
          <String, dynamic>{
            'profileId': 'srv-dead',
            'reachable': false,
            'ttfbMs': -1,
            'jitterMs': -1,
            'downloadMbps': -1.0,
            'uploadMbps': -1.0,
          },
          <String, dynamic>{
            'profileId': 'srv-slow',
            'reachable': true,
            'ttfbMs': 140,
            'jitterMs': 45,
            'downloadMbps': 0.5,
            'uploadMbps': 0.3,
          },
          <String, dynamic>{
            'profileId': 'srv-fast',
            'reachable': true,
            'ttfbMs': 210,
            'jitterMs': 18,
            'downloadMbps': 24.5,
            'uploadMbps': 9.8,
          },
        ];
      },
    );

    final firstEval = await smartService.selectBestProfile(
      <ServerProfile>[pDeadLowPing, pSlowLowPing, pFastBalanced],
    );
    expect(nativeCalls, equals(1));
    expect(firstEval.usedRealThroughput, isTrue);
    expect(firstEval.bestProfile?.id, equals('srv-fast'));
    expect(firstEval.benchmarks['srv-dead']?.score, equals(-1.0));
    expect(
      firstEval.benchmarks['srv-fast']!.score,
      greaterThan(firstEval.benchmarks['srv-slow']!.score),
    );

    // Second call within cache window must reuse cached Stage-3 results.
    final cachedEval = await smartService.selectBestProfile(
      <ServerProfile>[pDeadLowPing, pSlowLowPing, pFastBalanced],
    );
    expect(nativeCalls, equals(1));
    expect(cachedEval.bestProfile?.id, equals('srv-fast'));

    // forceRefresh triggers a fresh benchmark run.
    await smartService.selectBestProfile(
      <ServerProfile>[pDeadLowPing, pSlowLowPing, pFastBalanced],
      forceRefresh: true,
    );
    expect(nativeCalls, equals(2));
  });

  test('ConnectionController Smart Mode picks throughput winner and exposes serverBenchmarks', () async {
    final pLowPingSlow = makeVless('srv-a', '🇫🇮 Finland A', '198.51.100.11');
    final pHighSpeed = makeVless('srv-b', '🇳🇱 Netherlands B', '198.51.100.22');

    final pingService = PingService(
      customProber: (p) async => p.id == 'srv-a' ? 60 : 165,
    );
    final smartService = SmartSpeedService(
      pingService: pingService,
      enableInFlutterTest: true,
      nativeBenchmarker: (configJson, candidateIds, {maxFinalists = 5}) async =>
          <Map<String, dynamic>>[
        <String, dynamic>{
          'profileId': 'srv-a',
          'reachable': true,
          'ttfbMs': 95,
          'jitterMs': 60,
          'downloadMbps': 1.1,
          'uploadMbps': 0.4,
        },
        <String, dynamic>{
          'profileId': 'srv-b',
          'reachable': true,
          'ttfbMs': 195,
          'jitterMs': 12,
          'downloadMbps': 31.2,
          'uploadMbps': 12.6,
        },
      ],
    );

    final container = ProviderContainer(
      overrides: [
        pingServiceProvider.overrideWithValue(pingService),
        smartSpeedServiceProvider.overrideWithValue(smartService),
      ],
    );
    addTearDown(container.dispose);

    await container
        .read(profilesListProvider.notifier)
        .addProfiles(<ServerProfile>[pLowPingSlow, pHighSpeed]);
    await container
        .read(connectionControllerProvider.notifier)
        .selectProfile(pLowPingSlow);

    await container
        .read(connectionControllerProvider.notifier)
        .setSmartMode(true);

    final state = container.read(connectionControllerProvider);
    expect(state.isSmartMode, isTrue);
    expect(state.activeProfile?.id, equals('srv-b'));
    expect(state.serverBenchmarks['srv-b']?.downloadMbps, closeTo(31.2, 0.01));
    expect(state.serverBenchmarks['srv-b']?.uploadMbps, closeTo(12.6, 0.01));
  });

  test('SecureProfileStorage migrates v3 defaults (178.22.122.100 -> 8.8.8.8, IPv6 ON) while honoring manual overrides', () async {
    const rawStorage = FlutterSecureStorage();
    const profileStorage = SecureProfileStorage(secureStorage: rawStorage);

    // Fresh install defaults
    final fresh = await profileStorage.loadRoutingOptions();
    expect(fresh.directDnsServer, equals('8.8.8.8'));
    expect(fresh.enableIpv6, isTrue);

    // Simulate legacy v3 install using old Iranian default DNS & IPv6 OFF
    await rawStorage.write(
      key: 'speedll_routing_options_v1',
      value: jsonEncode(<String, dynamic>{
        'region': 'iran',
        'bypassLan': true,
        'bypassIranDomains': true,
        'directDnsServer': '178.22.122.100',
        'remoteDnsServer': '1.1.1.1',
        'enableTrafficSniffing': false,
        'enableMux': false,
        'killSwitch': false,
        'enableIpv6': false,
        'dnsDefaultsVersion': 3,
      }),
    );

    final migrated = await profileStorage.loadRoutingOptions();
    expect(migrated.directDnsServer, equals('8.8.8.8'));
    expect(migrated.enableIpv6, isTrue);

    // Explicit opt-out saved at v4 must persist cleanly
    await profileStorage.saveRoutingOptions(
      migrated.copyWith(enableIpv6: false, directDnsServer: '1.0.0.1'),
    );
    final persistedOptOut = await profileStorage.loadRoutingOptions();
    expect(persistedOptOut.enableIpv6, isFalse);
    expect(persistedOptOut.directDnsServer, equals('1.0.0.1'));

    // Simulate v3 user who had already set a custom Direct DNS ('1.0.0.1')
    await rawStorage.write(
      key: 'speedll_routing_options_v1',
      value: jsonEncode(<String, dynamic>{
        'directDnsServer': '1.0.0.1',
        'enableIpv6': false,
        'dnsDefaultsVersion': 3,
      }),
    );
    final migratedCustomDns = await profileStorage.loadRoutingOptions();
    expect(migratedCustomDns.directDnsServer, equals('1.0.0.1'));
    expect(migratedCustomDns.enableIpv6, isTrue);
  });

  test('Russian & Simplified Chinese localizations cover strings, themes, countries, and formatters', () {
    expect(AppLanguage.fromCode('ru_RU'), equals(AppLanguage.ru));
    expect(AppLanguage.fromCode('zh-CN'), equals(AppLanguage.zh));
    expect(AppLanguage.ru.textDirection, equals(TextDirection.ltr));
    expect(AppLanguage.zh.textDirection, equals(TextDirection.ltr));

    const ru = AppStrings(AppLanguage.ru);
    const zh = AppStrings(AppLanguage.zh);
    expect(ru.smartModeTitle, isNotEmpty);
    expect(ru.smartModeTitle, isNot(equals(const AppStrings(AppLanguage.en).smartModeTitle)));
    expect(zh.smartModeTitle, isNotEmpty);
    expect(zh.smartModeTitle, isNot(equals(const AppStrings(AppLanguage.en).smartModeTitle)));
    expect(ru.enableIpv6Title, isNotEmpty);
    expect(zh.enableIpv6Title, isNotEmpty);

    expect(
      SpeedllThemePreset.royalPurple.label(false, language: AppLanguage.ru),
      isNot(equals('Royal Purple')),
    );
    expect(
      SpeedllThemePreset.royalPurple.label(false, language: AppLanguage.zh),
      isNot(equals('Royal Purple')),
    );

    final deProfile = makeVless('de-1', '🇩🇪 Germany 1', 'de.example.com');
    final resolvedDe = CountryFlagResolver.resolve(deProfile);
    expect(resolvedDe.localizedNameFor(AppLanguage.ru), equals('Германия'));
    expect(resolvedDe.localizedNameFor(AppLanguage.zh), equals('德国'));

    expect(
      TrafficFormatter.formatConnectedHoursLabel(
        const Duration(hours: 2, minutes: 15),
        isPersian: false,
        language: AppLanguage.ru,
      ),
      contains('ч'),
    );
    expect(
      TrafficFormatter.formatConnectedHoursLabel(
        const Duration(hours: 2, minutes: 15),
        isPersian: false,
        language: AppLanguage.zh,
      ),
      contains('小时'),
    );
  });

  testWidgets('LanguageOnboardingDialog fits narrow viewport cleanly with ru & zh cards and updates locale', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final container = ProviderContainer();

    try {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: LanguageOnboardingDialog(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('فارسی (Persian)'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('Русский'), findsOneWidget);
      expect(find.text('简体中文'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Русский'));
      await tester.tap(find.text('Русский'));
      await tester.pump();
      final confirmBtn = find.descendant(
        of: find.byType(LanguageOnboardingDialog),
        matching: find.byType(FilledButton),
      );
      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      expect(
        container.read(localeControllerProvider).language,
        equals(AppLanguage.ru),
      );
    } finally {
      container.dispose();
    }
  });

  testWidgets('SettingsPanel renders cleanly in Russian & Simplified Chinese and SelectServerDialog shows throughput badges', (tester) async {
    final pBenchmarked = makeVless('srv-bench', '🇩🇪 Berlin Pro', '198.51.100.55');

    final pingService = PingService(customProber: (_) async => 85);
    final smartService = SmartSpeedService(
      pingService: pingService,
      enableInFlutterTest: true,
      nativeBenchmarker: (_, __, {maxFinalists = 5}) async =>
          <Map<String, dynamic>>[
        <String, dynamic>{
          'profileId': 'srv-bench',
          'reachable': true,
          'ttfbMs': 160,
          'jitterMs': 14,
          'downloadMbps': 18.4,
          'uploadMbps': 7.2,
        },
      ],
    );

    final container = ProviderContainer(
      overrides: [
        pingServiceProvider.overrideWithValue(pingService),
        smartSpeedServiceProvider.overrideWithValue(smartService),
      ],
    );

    try {
      await container
          .read(subscriptionsListProvider.notifier)
          .addOrUpdateSubscription(
            const SubscriptionSource(
              id: 'sub_smart',
              name: 'Smart Sub',
              url: 'https://panel.example.com/sub/smart',
            ),
          );
      await container
          .read(profilesListProvider.notifier)
          .addProfiles(<ServerProfile>[pBenchmarked]);
      await container
          .read(connectionControllerProvider.notifier)
          .selectProfile(pBenchmarked);
      await container
          .read(connectionControllerProvider.notifier)
          .setSmartMode(true);

      // Check SelectServerDialog renders throughput badge cleanly
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: SelectServerDialog(initialSubscriptionId: 'sub_smart'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('18.4'), findsOneWidget);
      expect(find.textContaining('7.2'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch to Simplified Chinese and render SettingsPanel
      await container
          .read(localeControllerProvider.notifier)
          .setLanguage(AppLanguage.zh);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: SettingsPanel(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      const zhStrings = AppStrings(AppLanguage.zh);
      expect(find.text(zhStrings.settingsHeader), findsOneWidget);
      expect(find.textContaining('8.8.8.8'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      container.dispose();
    }
  });
}
