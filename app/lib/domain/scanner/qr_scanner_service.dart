import 'package:flutter/services.dart';

/// Localized labels forwarded to the native Android QR scanner overlay.
class QrScannerLabels {
  const QrScannerLabels({
    this.title,
    this.subtitle,
    this.cancel,
    this.permDenied,
    this.noCamera,
    this.openFailed,
    this.configFailed,
  });

  final String? title;
  final String? subtitle;
  final String? cancel;
  final String? permDenied;
  final String? noCamera;
  final String? openFailed;
  final String? configFailed;

  Map<String, String> toMap() => <String, String>{
        if (title != null) 'title': title!,
        if (subtitle != null) 'subtitle': subtitle!,
        if (cancel != null) 'cancel': cancel!,
        if (permDenied != null) 'permDenied': permDenied!,
        if (noCamera != null) 'noCamera': noCamera!,
        if (openFailed != null) 'openFailed': openFailed!,
        if (configFailed != null) 'configFailed': configFailed!,
      };
}

/// Platform-neutral contract for scanning QR code configurations via the device camera.
abstract interface class QrScannerService {
  /// Opens the native camera QR scanner and returns the scanned text, or `null` if cancelled.
  Future<String?> scanQrCode({QrScannerLabels? labels});
}

class AndroidQrScannerService implements QrScannerService {
  const AndroidQrScannerService({
    MethodChannel? methodChannel,
  }) : _methodChannel = methodChannel ??
            const MethodChannel('app.speedll.connect/qr_scanner');

  final MethodChannel _methodChannel;

  @override
  Future<String?> scanQrCode({QrScannerLabels? labels}) async {
    try {
      final args = labels?.toMap();
      final scanned = await _methodChannel.invokeMethod<String>(
        'scanQrCode',
        (args == null || args.isEmpty) ? null : args,
      );
      final trimmed = scanned?.trim();
      if (trimmed == null || trimmed.isEmpty) {
        return null;
      }
      return trimmed;
    } on PlatformException catch (e) {
      if (e.code == 'CANCELLED') {
        return null;
      }
      throw Exception(e.message ?? 'خطا در اسکن بارکد QR با دوربین.');
    } on MissingPluginException {
      throw Exception('اسکنر دوربین در این پلتفرم در دسترس نیست.');
    }
  }
}
