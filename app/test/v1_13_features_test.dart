import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speedll_connect_app/application/connection/connection_controller.dart';
import 'package:speedll_connect_app/application/localization/app_strings.dart';
import 'package:speedll_connect_app/application/localization/locale_controller.dart';
import 'package:speedll_connect_app/data/storage/secure_profile_storage.dart';
import 'package:speedll_connect_app/domain/connection/connection_phase.dart';
import 'package:speedll_connect_app/domain/engine/connection_engine.dart';
import 'package:speedll_connect_app/main.dart';
import 'package:speedll_connect_app/presentation/home/widgets/import_subscription_dialog.dart';
import 'package:speedll_connect_app/presentation/home/widgets/select_server_dialog.dart';
import 'package:speedll_subscription/speedll_subscription.dart';

class _StubHttpClient implements SubscriptionHttpClient {
  _StubHttpClient(this._handler);
  final Future<SubscriptionHttpResponse> Function(Uri uri) _handler;

  @override
  Future<SubscriptionHttpResponse> get(
    Uri uri, {
    Duration timeout = const Duration(seconds: 15),
    int maxBytes = 2 * 1024 * 1024,
  }) =>
      _handler(uri);
}

class _TrackingConnectionEngine implements ConnectionEngine {
  final StreamController<ConnectionPhase> _controller =
      StreamController<ConnectionPhase>.broadcast();
  final List<String> connectedIds = <String>[];

  @override
  String get engineId => 'tracking-mock';

  @override
  Stream<ConnectionPhase> get connectionPhases => _controller.stream;

  @override
  Future<void> connect(ServerProfile profile) async {
    connectedIds.add(profile.id);
    _controller.add(ConnectionPhase.connected);
  }

  @override
  Future<void> disconnect() async {
    _controller.add(ConnectionPhase.disconnected);
  }

  @override
  Future<EngineCapabilityReport> inspectProfile(ServerProfile profile) async =>
      const EngineCapabilityReport(supported: true, reasons: <String>[]);
}

void main() {
  setUp(() {
    FlutterSecureStorage.clearFallbackStore();
  });

  test('Expired subscription refresh removes old configs, displays Trojan status node, and blocks connect', () async {
    const expiredTrojan =
        'trojan://1@status.hiddify-sellbot.ir:443?security=tls#🚫 📅 زمان اشتراک شما به پایان رسیده است | ⏳ نامحدود/0GB';
    final updater = SubscriptionUpdater(
      httpClient: _StubHttpClient((_) async {
        return SubscriptionHttpResponse(
          statusCode: 200,
          body: base64Encode(utf8.encode(expiredTrojan)),
          headers: const <String, String>{
            'subscription-userinfo':
                'upload=0; download=5325759447; total=10737418240; expire=1700000000',
          },
        );
      }),
    );

    final engine = _TrackingConnectionEngine();
    final container = ProviderContainer(
      overrides: [
        connectionEngineProvider.overrideWithValue(engine),
        subscriptionUpdaterProvider.overrideWithValue(updater),
      ],
    );
    addTearDown(container.dispose);

    const sub = SubscriptionSource(
      id: 'sub_exp',
      name: 'vpn-0581477',
      url: 'https://sub.speedll-sample.test/all.txt',
    );
    const oldServer1 = ServerProfile(
      id: 'old-de-1',
      displayName: '🇩🇪 Germany 1',
      protocol: 'vless',
      source: ProfileSource.subscription,
      serverAddress: '198.51.100.1',
      serverPort: 443,
      extraParams: <String, dynamic>{'subscriptionId': 'sub_exp'},
    );
    const oldServer2 = ServerProfile(
      id: 'old-nl-2',
      displayName: '🇳🇱 Netherlands 2',
      protocol: 'vless',
      source: ProfileSource.subscription,
      serverAddress: '198.51.100.2',
      serverPort: 443,
      extraParams: <String, dynamic>{'subscriptionId': 'sub_exp'},
    );

    await container.read(subscriptionsListProvider.notifier).addOrUpdateSubscription(sub);
    await container
        .read(profilesListProvider.notifier)
        .addProfiles(const <ServerProfile>[oldServer1, oldServer2]);
    await container.read(connectionControllerProvider.notifier).selectProfile(oldServer1);

    final refreshResult =
        await container.read(connectionControllerProvider.notifier).refreshSubscriptionsNow();
    expect(refreshResult.isSuccess, isTrue);
    expect(refreshResult.isStatusOnly, isTrue);

    final savedProfiles = container.read(profilesListProvider);
    expect(savedProfiles.length, equals(1));
    expect(savedProfiles.single.protocol, equals('trojan'));
    expect(savedProfiles.single.displayName, contains('به پایان رسیده است'));
    expect(container.read(connectionControllerProvider).activeProfile?.id,
        equals(savedProfiles.single.id));

    await container.read(connectionControllerProvider.notifier).toggleConnection();
    expect(engine.connectedIds, isEmpty);
    final connState = container.read(connectionControllerProvider);
    expect(connState.phase, equals(ConnectionPhase.failed));
    expect(connState.errorMessage, contains('به پایان رسیده'));
  });

  testWidgets('Tapping Home status/server card opens Configs tab cleanly', (tester) async {
    const storage = SecureProfileStorage();
    await storage.saveAppLanguageCode('fa');
    await storage.saveHasCompletedLanguageOnboarding(true);
    await storage.saveThemePresetName('royalPurple');

    const profile = ServerProfile(
      id: 'srv-1',
      displayName: '🇩🇪 Germany 1',
      protocol: 'vless',
      source: ProfileSource.subscription,
      serverAddress: '198.51.100.42',
      serverPort: 443,
      extraParams: <String, dynamic>{'subscriptionId': 'sub-home'},
    );
    await storage.saveProfiles(const <ServerProfile>[profile]);
    await storage.saveActiveProfileId(profile.id);
    await storage.saveSubscriptions(const <SubscriptionSource>[
      SubscriptionSource(
        id: 'sub-home',
        name: 'اشتراک تست',
        url: 'https://sub.speedll-sample.test/all.txt',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectionEngineProvider.overrideWithValue(_TrackingConnectionEngine()),
        ],
        child: const SpeedllConnectApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ProfilesBrowserPanel), findsNothing);
    final statusCard = find.byKey(const Key('home_status_configs_card'));
    expect(statusCard, findsOneWidget);

    await tester.tap(statusCard);
    await tester.pumpAndSettle();

    expect(find.byType(ProfilesBrowserPanel), findsOneWidget);
    expect(find.text('پروفایل‌های من'), findsOneWidget);
    expect(find.text('🇩🇪 Germany 1'), findsOneWidget);
  });

  testWidgets('ImportSubscriptionDialog localizes across en, ru, zh, fa and fits narrow width', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final container = ProviderContainer();
    try {
      for (final lang in <AppLanguage>[
        AppLanguage.en,
        AppLanguage.ru,
        AppLanguage.zh,
        AppLanguage.fa,
      ]) {
        await container.read(localeControllerProvider.notifier).setLanguage(lang);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: ImportSubscriptionDialog(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final strings = AppStrings(lang);
        expect(find.text(strings.addSubscriptionOrConfig), findsOneWidget);
        expect(find.text(strings.scanQrShortLabel), findsOneWidget);
        expect(find.text(strings.pasteFromClipboard), findsOneWidget);
        expect(find.text(strings.addServersAction), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    } finally {
      container.dispose();
    }
  });
}
