import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Abstracts launching external HTTPS URLs so UI widgets remain testable
/// without invoking native platform channels in unit tests.
abstract interface class AppLinkService {
  Future<bool> openExternalUrl(String url);
}

final appLinkServiceProvider = Provider<AppLinkService>((ref) {
  return const PlatformAppLinkService();
});

class PlatformAppLinkService implements AppLinkService {
  const PlatformAppLinkService({
    MethodChannel? channel,
  }) : _channel = channel ?? const MethodChannel('app.speedll.connect/share');

  final MethodChannel _channel;

  static Uri? parseSafeHttpsUri(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;
    if (uri.scheme.toLowerCase() != 'https') return null;
    if (uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
    return uri;
  }

  @override
  Future<bool> openExternalUrl(String url) async {
    final safeUri = parseSafeHttpsUri(url);
    if (safeUri == null) return false;
    final normalized = safeUri.toString();

    if (Platform.isAndroid) {
      try {
        final opened = await _channel.invokeMethod<bool>(
          'openExternalUrl',
          <String, dynamic>{'url': normalized},
        );
        return opened ?? false;
      } on MissingPluginException {
        return false;
      } on PlatformException {
        return false;
      }
    }

    try {
      if (Platform.isWindows) {
        final res = await Process.run('cmd', <String>['/c', 'start', '', normalized]);
        return res.exitCode == 0;
      }
      if (Platform.isMacOS) {
        final res = await Process.run('open', <String>[normalized]);
        return res.exitCode == 0;
      }
      if (Platform.isLinux) {
        final res = await Process.run('xdg-open', <String>[normalized]);
        return res.exitCode == 0;
      }
    } catch (_) {
      return false;
    }
    return false;
  }
}
