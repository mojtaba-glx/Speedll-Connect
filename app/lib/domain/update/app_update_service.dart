import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../links/app_link_service.dart';
import '../version/app_version.dart';

enum AppUpdateStatus {
  updateAvailable,
  upToDate,
  noPublishedRelease,
  error,
}

@immutable
class AppUpdateResult {
  const AppUpdateResult({
    required this.status,
    required this.currentVersion,
    this.latestVersion,
    this.releaseUrl,
    this.downloadUrl,
    this.releaseNotes,
    this.publishedAt,
    this.errorDetail,
  });

  final AppUpdateStatus status;
  final String currentVersion;
  final String? latestVersion;
  final String? releaseUrl;
  final String? downloadUrl;
  final String? releaseNotes;
  final DateTime? publishedAt;
  final String? errorDetail;

  bool get hasUpdate => status == AppUpdateStatus.updateAvailable;
}

typedef UpdateHttpFetcher = Future<({int statusCode, String body})> Function(
  Uri uri,
);

final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  return const AppUpdateService();
});

/// Checks official GitHub Releases for newer signed Speedll Connect versions.
class AppUpdateService {
  const AppUpdateService({
    UpdateHttpFetcher? httpGet,
    bool? preferWindowsAssets,
  })  : _httpGet = httpGet,
        _preferWindowsAssets = preferWindowsAssets;

  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/mojtaba-glx/Speedll-Connect/releases/latest';

  final UpdateHttpFetcher? _httpGet;
  final bool? _preferWindowsAssets;

  /// Normalizes strings like `v1.11.0-beta+19` into integer semantic components.
  static List<int> parseVersionParts(String raw) {
    var clean = raw.trim();
    if (clean.startsWith('v') || clean.startsWith('V')) {
      clean = clean.substring(1);
    }
    final plusIndex = clean.indexOf('+');
    if (plusIndex >= 0) {
      clean = clean.substring(0, plusIndex);
    }
    final dashIndex = clean.indexOf('-');
    if (dashIndex >= 0) {
      clean = clean.substring(0, dashIndex);
    }
    if (clean.isEmpty) return const <int>[0, 0, 0];
    return clean.split('.').map((part) {
      final digits = RegExp(r'^\d+').firstMatch(part.trim())?.group(0);
      return int.tryParse(digits ?? '0') ?? 0;
    }).toList();
  }

  /// Returns `> 0` when [candidate] is newer than [current], `0` if equal, `< 0` if older.
  static int compareVersions(String candidate, String current) {
    final a = parseVersionParts(candidate);
    final b = parseVersionParts(current);
    final maxLen = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < maxLen; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av != bv) return av.compareTo(bv);
    }
    return 0;
  }

  Future<AppUpdateResult> checkForUpdates({
    String currentVersion = AppVersion.versionName,
  }) async {
    try {
      final uri = Uri.parse(latestReleaseApiUrl);
      final fetcher = _httpGet ?? _defaultHttpGet;
      final response = await fetcher(uri);

      if (response.statusCode == 404) {
        return AppUpdateResult(
          status: AppUpdateStatus.noPublishedRelease,
          currentVersion: currentVersion,
          releaseUrl: AppVersion.releasesUrl,
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return AppUpdateResult(
          status: AppUpdateStatus.error,
          currentVersion: currentVersion,
          releaseUrl: AppVersion.releasesUrl,
          errorDetail: 'HTTP ${response.statusCode}',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return AppUpdateResult(
          status: AppUpdateStatus.error,
          currentVersion: currentVersion,
          releaseUrl: AppVersion.releasesUrl,
          errorDetail: 'invalid_payload',
        );
      }

      final isDraft = decoded['draft'] == true;
      final isPrerelease = decoded['prerelease'] == true;
      final tagName = (decoded['tag_name'] as String? ?? '').trim();
      if (isDraft || isPrerelease || tagName.isEmpty) {
        return AppUpdateResult(
          status: AppUpdateStatus.noPublishedRelease,
          currentVersion: currentVersion,
          releaseUrl: AppVersion.releasesUrl,
        );
      }

      final safeHtmlUrl = PlatformAppLinkService.parseSafeHttpsUri(
            decoded['html_url'] as String? ?? '',
          )?.toString() ??
          AppVersion.releasesUrl;
      final preferWindows = _preferWindowsAssets ?? Platform.isWindows;
      final downloadUrl = _pickSafeDownloadUrl(
            decoded['assets'],
            preferWindows: preferWindows,
          ) ??
          safeHtmlUrl;
      final notes = (decoded['body'] as String?)?.trim();
      final publishedAt = DateTime.tryParse(
        (decoded['published_at'] as String? ?? '').trim(),
      );

      final isNewer = compareVersions(tagName, currentVersion) > 0;
      return AppUpdateResult(
        status: isNewer
            ? AppUpdateStatus.updateAvailable
            : AppUpdateStatus.upToDate,
        currentVersion: currentVersion,
        latestVersion: tagName.replaceFirst(RegExp(r'^[vV]'), ''),
        releaseUrl: safeHtmlUrl,
        downloadUrl: downloadUrl,
        releaseNotes: (notes != null && notes.isNotEmpty) ? notes : null,
        publishedAt: publishedAt,
      );
    } on TimeoutException {
      return AppUpdateResult(
        status: AppUpdateStatus.error,
        currentVersion: currentVersion,
        releaseUrl: AppVersion.releasesUrl,
        errorDetail: 'timeout',
      );
    } catch (e) {
      return AppUpdateResult(
        status: AppUpdateStatus.error,
        currentVersion: currentVersion,
        releaseUrl: AppVersion.releasesUrl,
        errorDetail: e.runtimeType.toString(),
      );
    }
  }

  static String? _pickSafeDownloadUrl(
    dynamic rawAssets, {
    required bool preferWindows,
  }) {
    if (rawAssets is! List) return null;
    String? windowsExe;
    String? windowsZip;
    String? fallbackZip;
    String? universalApk;
    String? firstApk;
    for (final item in rawAssets) {
      if (item is! Map) continue;
      final name = (item['name'] as String? ?? '').trim().toLowerCase();
      final url = (item['browser_download_url'] as String? ?? '').trim();
      final uri = PlatformAppLinkService.parseSafeHttpsUri(url);
      if (uri == null) continue;
      final host = uri.host.toLowerCase();
      if (host != 'github.com' && !host.endsWith('.githubusercontent.com')) {
        continue;
      }
      if (preferWindows) {
        if (name.endsWith('.exe')) {
          windowsExe ??= uri.toString();
        } else if (name.endsWith('.zip')) {
          if (name.contains('windows') || name.contains('win')) {
            windowsZip ??= uri.toString();
          } else {
            fallbackZip ??= uri.toString();
          }
        }
        continue;
      }
      if (!name.endsWith('.apk')) continue;
      firstApk ??= uri.toString();
      if (!name.contains('armeabi') &&
          !name.contains('arm64') &&
          !name.contains('x86')) {
        universalApk ??= uri.toString();
      }
    }
    if (preferWindows) {
      return windowsExe ?? windowsZip ?? fallbackZip;
    }
    return universalApk ?? firstApk;
  }

  static Future<({int statusCode, String body})> _defaultHttpGet(
    Uri uri,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request =
          await client.getUrl(uri).timeout(const Duration(seconds: 10));
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/vnd.github+json',
      );
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Speedll-Connect/${AppVersion.versionName}',
      );
      final response =
          await request.close().timeout(const Duration(seconds: 10));
      final body = await utf8
          .decodeStream(response)
          .timeout(const Duration(seconds: 10));
      return (statusCode: response.statusCode, body: body);
    } finally {
      client.close(force: true);
    }
  }
}
