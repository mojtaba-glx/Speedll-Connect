import 'dart:convert';

import 'package:speedll_subscription/speedll_subscription.dart';
import 'package:test/test.dart';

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

void main() {
  test('Parses expired Hiddify/SellBot Trojan status node (with or without password)', () async {
    const parser = TrojanParser();
    const withPass =
        'trojan://status-token@status.hiddify-sellbot.ir:443?security=tls&type=tcp#🚫 📅 زمان اشتراک شما به پایان رسیده است | ⏳ نامحدود/0GB';
    const noPass =
        'trojan://status.hiddify-sellbot.ir:443?security=tls#🚫 📅 زمان اشتراک شما به پایان رسیده است | ⏳ نامحدود/0GB';

    final r1 = await parser.parse(withPass);
    expect(r1.isSuccess, isTrue);
    expect(r1.profiles.single.extraParams['isInfoNode'], isTrue);
    expect(SafeProxyUri.isExpiredStatusText(r1.profiles.single.displayName), isTrue);

    final r2 = await parser.parse(noPass);
    expect(r2.isSuccess, isTrue);
    expect(r2.profiles.single.extraParams['isInfoNode'], isTrue);
  });

  test('SubscriptionUpdater returns isSuccess & isStatusOnly when panel returns only expired Trojan node', () async {
    const expiredTrojan =
        'trojan://1@status.hiddify-sellbot.ir:443?security=tls#🚫 📅 زمان اشتراک شما به پایان رسیده است | ⏳ نامحدود/0GB';
    final pastEpoch =
        DateTime.now().toUtc().subtract(const Duration(days: 2)).millisecondsSinceEpoch ~/
            1000;

    final updater = SubscriptionUpdater(
      httpClient: _StubHttpClient((_) async {
        return SubscriptionHttpResponse(
          statusCode: 200,
          body: base64Encode(utf8.encode(expiredTrojan)),
          headers: <String, String>{
            'subscription-userinfo':
                'upload=1073741824; download=4252017623; total=10737418240; expire=$pastEpoch',
          },
        );
      }),
    );

    final result = await updater.fetchAndValidate('https://sub.speedll-sample.test/all.txt');
    expect(result.isSuccess, isTrue);
    expect(result.isStatusOnly, isTrue);
    expect(result.profiles.length, equals(1));
    expect(result.profiles.single.protocol, equals('trojan'));
    expect(result.profiles.single.extraParams['isInfoNode'], isTrue);
    expect(result.userInfo, isNotNull);
    expect(result.userInfo!.isExpired(), isTrue);
  });

  test('SubscriptionUserInfo marks exhausted quota as expired even without past expire date', () {
    final future = DateTime.now().toUtc().add(const Duration(days: 15));
    final exhausted = SubscriptionUserInfo(
      consumedBytes: 10 * 1024 * 1024 * 1024,
      totalBytes: 10 * 1024 * 1024 * 1024,
      expiresAt: future,
    );
    expect(exhausted.isExhausted, isTrue);
    expect(exhausted.isExpired(), isTrue);
  });
}
