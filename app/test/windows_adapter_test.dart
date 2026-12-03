import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:speedll_connect_app/domain/engine/windows_vpn_engine_adapter.dart';
import 'package:speedll_subscription/speedll_subscription.dart';

ServerProfile _vlessProfile() {
  return const ServerProfile(
    id: 'windows-test',
    displayName: 'Windows Test',
    protocol: 'vless',
    source: ProfileSource.manual,
    serverAddress: '198.51.100.20',
    serverPort: 443,
    extraParams: <String, dynamic>{
      'uuid': '00000000-0000-0000-0000-000000000001',
      'security': 'tls',
      'sni': 'example.test',
    },
  );
}

void main() {
  test('desktop TUN config uses sing-box 1.14 address field', () {
    final adapter = WindowsVpnEngineAdapter(useTunAdapter: true);
    final config = adapter.buildDesktopConfig(_vlessProfile());
    final inbounds = config['inbounds'] as List<dynamic>;
    final tun = inbounds.cast<Map<String, dynamic>>().firstWhere(
          (inbound) => inbound['type'] == 'tun',
        );

    expect(tun.containsKey('inet4_address'), isFalse);
    expect(tun.containsKey('inet6_address'), isFalse);
    expect(tun['address'], isA<List<dynamic>>());
    expect(
      (tun['address'] as List<dynamic>).cast<String>(),
      containsAll(<String>['172.19.0.1/30', 'fdfe:dcba:9876::1/126']),
    );
  });

  test('desktop mixed inbound no longer emits deprecated sniff fields', () {
    final adapter = WindowsVpnEngineAdapter();
    final config = adapter.buildDesktopConfig(_vlessProfile());
    final inbounds = config['inbounds'] as List<dynamic>;
    final mixed = inbounds.cast<Map<String, dynamic>>().firstWhere(
          (inbound) => inbound['type'] == 'mixed',
        );

    expect(mixed.containsKey('sniff'), isFalse);
    expect(mixed.containsKey('sniff_override_destination'), isFalse);
  });

  test('desktop adapter rejects XHTTP transport with a clear code', () async {
    final adapter = WindowsVpnEngineAdapter();
    const profile = ServerProfile(
      id: 'windows-xhttp',
      displayName: 'Windows XHTTP',
      protocol: 'vless',
      source: ProfileSource.manual,
      serverAddress: '198.51.100.21',
      serverPort: 443,
      extraParams: <String, dynamic>{
        'uuid': '00000000-0000-0000-0000-000000000021',
        'type': 'xhttp',
      },
    );

    final capability = await adapter.inspectProfile(profile);
    expect(capability.supported, isFalse);
    expect(capability.reasons.join(' '), contains('ERR-XHTTP-UNSUPPORTED'));
  });

  test('verifyTunnelViaProxy succeeds when the proxy reaches a 204 target',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final subscription = server.listen((request) async {
      request.response.statusCode = HttpStatus.noContent;
      await request.response.close();
    });
    addTearDown(() async {
      await subscription.cancel();
      await server.close(force: true);
    });

    await WindowsVpnEngineAdapter.verifyTunnelViaProxy(
      proxyAddress: '127.0.0.1:${server.port}',
      targetUrl: 'http://example.test/generate_204',
    );
  });

  test('verifyTunnelViaProxy rejects a non-204 proxy response', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final subscription = server.listen((request) async {
      request.response.statusCode = HttpStatus.internalServerError;
      await request.response.close();
    });
    addTearDown(() async {
      await subscription.cancel();
      await server.close(force: true);
    });

    await expectLater(
      WindowsVpnEngineAdapter.verifyTunnelViaProxy(
        proxyAddress: '127.0.0.1:${server.port}',
        targetUrl: 'http://example.test/generate_204',
      ),
      throwsA(isA<HttpException>()),
    );
  });
}
