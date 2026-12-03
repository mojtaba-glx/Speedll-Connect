import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speedll_subscription/speedll_subscription.dart';

import '../../../application/connection/connection_controller.dart';
import '../../../application/localization/app_strings.dart';
import '../../../application/localization/locale_controller.dart';
import '../../../application/theme/theme_controller.dart';
import '../../../domain/ping/ping_service.dart';
import '../../../domain/scanner/qr_scanner_service.dart';

class ImportSubscriptionDialog extends ConsumerStatefulWidget {
  const ImportSubscriptionDialog({super.key});

  @override
  ConsumerState<ImportSubscriptionDialog> createState() =>
      _ImportSubscriptionDialogState();
}

class _ImportSubscriptionDialogState
    extends ConsumerState<ImportSubscriptionDialog> {
  final TextEditingController _textController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _textController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final clipText = data?.text?.trim() ?? '';
    if (clipText.isNotEmpty && mounted) {
      setState(() {
        _textController.text = clipText;
        _errorMessage = null;
      });
    }
  }

  Future<void> _scanWithCamera(AppStrings strings) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final scanner = ref.read(qrScannerServiceProvider);
      final scannedText = await scanner.scanQrCode(
        labels: QrScannerLabels(
          title: strings.qrScannerTitle,
          subtitle: strings.qrScannerSubtitle,
          cancel: strings.qrScannerCancel,
          permDenied: strings.qrPermissionDeniedError,
          noCamera: strings.qrNoCameraError,
          openFailed: strings.qrOpenCameraFailedError,
          configFailed: strings.qrConfigPreviewError,
        ),
      );
      if (!mounted) return;

      if (scannedText == null || scannedText.trim().isEmpty) {
        setState(() {
          _isLoading = false;
        });
        return;
      }

      _textController.text = scannedText.trim();
      await _processImport(strings, sourceOverride: ProfileSource.qrCode);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _processImport(
    AppStrings strings, {
    ProfileSource? sourceOverride,
  }) async {
    final text = _textController.text.trim();
    if (text.isEmpty) {
      setState(() {
        _isLoading = false;
        _errorMessage = strings.importEmptyInputError;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final lower = text.toLowerCase();
    final isWebSubscriptionUrl = !text.contains('\n') &&
        (lower.startsWith('https://') || lower.startsWith('http://'));

    List<ServerProfile> importedProfiles = const <ServerProfile>[];
    String? failureMessage;
    String? importedSubscriptionId;
    var isStatusOnlySubscription = false;

    if (isWebSubscriptionUrl) {
      final updater = ref.read(subscriptionUpdaterProvider);
      final updateResult = await updater.fetchAndValidate(text);
      if (updateResult.isSuccess && updateResult.profiles.isNotEmpty) {
        importedProfiles = updateResult.profiles;
        isStatusOnlySubscription = updateResult.isStatusOnly;
        final uri = Uri.tryParse(text);
        final customName = _nameController.text.trim();
        String autoName = '';
        if (uri != null) {
          if (uri.fragment.trim().isNotEmpty) {
            autoName = Uri.decodeComponent(uri.fragment.trim());
          } else {
            for (final q in ['name', 'user', 'username', 'remark', 'title']) {
              final val = uri.queryParameters[q]?.trim();
              if (val != null && val.isNotEmpty) {
                autoName = Uri.decodeComponent(val);
                break;
              }
            }
            if (autoName.isEmpty) {
              final segs =
                  uri.pathSegments.where((s) => s.trim().isNotEmpty).toList();
              final subIdx = segs.indexWhere((s) => s.toLowerCase() == 'sub');
              if (subIdx >= 0 && subIdx + 1 < segs.length) {
                final c = segs[subIdx + 1].trim();
                if (!c.contains('.') && c.length <= 24) {
                  autoName = Uri.decodeComponent(c);
                }
              }
            }
          }
        }
        final existingSubs = ref.read(subscriptionsListProvider);
        final subId = 'sub_${SafeProxyUri.stableHash(text)}';
        final existingMatch = existingSubs
            .where((s) => s.id == subId || s.url == text)
            .firstOrNull;
        final extractedSubscriber = SubscriptionSource.sanitizeSubscriberName(
              updateResult.subscriberName,
            ) ??
            SubscriptionSource.extractSubscriberName(
              url: text,
              profiles: updateResult.profiles,
            );
        final cleanAutoName =
            SubscriptionSource.sanitizeSubscriberName(autoName) ?? '';
        final existingClean = existingMatch != null
            ? SubscriptionSource.sanitizeSubscriberName(existingMatch.name)
            : null;
        final fallbackName = SubscriptionSource.generateSmartFallbackName(text);
        final cleanCustomName = customName.isNotEmpty
            ? (customName.toLowerCase().startsWith('base64:')
                ? (SubscriptionSource.sanitizeSubscriberName(customName) ??
                    customName)
                : customName)
            : '';
        final resolvedName = cleanCustomName.isNotEmpty
            ? cleanCustomName
            : (extractedSubscriber != null
                ? SubscriptionSource.formatSubscriptionTitle(
                    extractedSubscriber,
                  )
                : (existingMatch != null &&
                        existingClean != null &&
                        !existingMatch.name.contains('(')
                    ? existingMatch.displayUserName
                    : (cleanAutoName.isNotEmpty
                        ? SubscriptionSource.formatSubscriptionTitle(
                            cleanAutoName,
                          )
                        : '${strings.subscriptionLabel} $fallbackName')));
        final subSource = SubscriptionSource(
          id: subId,
          name: resolvedName,
          url: text,
          lastUpdatedAt: DateTime.now().toUtc(),
          lastStatusMessage: isStatusOnlySubscription
              ? updateResult.profiles.first.displayName
              : '${updateResult.profiles.length}',
          userInfo: updateResult.userInfo,
          subscriberName: extractedSubscriber,
        );
        importedSubscriptionId = subSource.id;
        await ref
            .read(subscriptionsListProvider.notifier)
            .addOrUpdateSubscription(subSource);
      } else {
        failureMessage =
            updateResult.errorMessage ?? strings.importFetchFailedError;
      }
    } else {
      const detector = SubscriptionDetector();
      final result = await detector.detectAndParse(text);
      final usableProfiles =
          result.profiles.where(PingService.isConnectableServer).toList();
      if (result.isSuccess && usableProfiles.isNotEmpty) {
        importedProfiles = sourceOverride != null
            ? usableProfiles
                .map((p) => p.copyWith(source: sourceOverride))
                .toList()
            : usableProfiles;
      } else {
        failureMessage = result.isSuccess
            ? strings.importStatusOnlyInfoError
            : result.errorMessage ?? strings.importInvalidFormatError;
      }
    }

    if (!mounted) return;

    if (importedProfiles.isNotEmpty) {
      final profilesNotifier = ref.read(profilesListProvider.notifier);
      if (importedSubscriptionId != null) {
        final annotated = importedProfiles
            .map(
              (profile) => profile.copyWith(
                extraParams: <String, dynamic>{
                  ...profile.extraParams,
                  'subscriptionId': importedSubscriptionId,
                },
              ),
            )
            .toList();
        importedProfiles = annotated;
        await profilesNotifier.replaceSubscriptionProfiles(
          importedSubscriptionId,
          annotated,
        );
      } else {
        await profilesNotifier.addProfiles(importedProfiles);
      }

      final connNotifier = ref.read(connectionControllerProvider.notifier);
      final realCount =
          importedProfiles.where(PingService.isConnectableServer).length;

      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            realCount > 0
                ? strings.importSavedAndConnectingToast(realCount)
                : strings.importStatusOnlySavedToast,
          ),
          backgroundColor:
              realCount > 0 ? const Color(0xFF16A34A) : const Color(0xFFD97706),
        ),
      );
      if (realCount > 0) {
        unawaited(
          connNotifier.activateAndConnectImportedProfiles(importedProfiles),
        );
      } else {
        unawaited(connNotifier.selectProfile(importedProfiles.first));
      }
    } else {
      setState(() {
        _isLoading = false;
        _errorMessage = failureMessage ?? strings.importInvalidFormatError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(appStringsProvider);
    final palette = ref.watch(themePaletteProvider);
    final textDir = strings.language.textDirection;
    final alignStart =
        textDir == TextDirection.rtl ? TextAlign.right : TextAlign.left;

    return Directionality(
      textDirection: textDir,
      child: Dialog(
        backgroundColor: palette.dialogBackground,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: palette.borderColor.withOpacity(0.55)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: palette.primaryAccent.withOpacity(0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.add_link_rounded,
                        color: palette.primaryAccent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        strings.addSubscriptionOrConfig,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed:
                          _isLoading ? null : () => Navigator.of(context).pop(),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  strings.importDialogSubtitle,
                  textAlign: alignStart,
                  style: TextStyle(
                    fontSize: 11.8,
                    height: 1.4,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _nameController,
                  textAlign: alignStart,
                  style: TextStyle(fontSize: 13, color: palette.textPrimary),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: strings.importNameHint,
                    hintStyle: TextStyle(
                      fontSize: 11.5,
                      color: palette.textSecondary.withOpacity(0.72),
                    ),
                    prefixIcon: Icon(
                      Icons.folder_special_outlined,
                      size: 18,
                      color: palette.primaryAccent,
                    ),
                    filled: true,
                    fillColor: palette.cardSurface.withOpacity(0.55),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: palette.borderColor.withOpacity(0.6),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: palette.borderColor.withOpacity(0.55),
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (Platform.isAndroid ||
                        Platform.environment.containsKey('FLUTTER_TEST')) ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _isLoading
                              ? null
                              : () => _scanWithCamera(strings),
                          icon: const Icon(Icons.qr_code_scanner_rounded,
                              size: 17),
                          label: Text(
                            strings.scanQrShortLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: palette.primaryAccent,
                            side: BorderSide(
                              color: palette.primaryAccent.withOpacity(0.55),
                            ),
                            minimumSize: const Size.fromHeight(40),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isLoading ? null : _pasteFromClipboard,
                        icon: const Icon(Icons.content_paste_rounded, size: 17),
                        label: Text(
                          strings.pasteFromClipboard,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: palette.textPrimary,
                          side: BorderSide(
                            color: palette.borderColor.withOpacity(0.75),
                          ),
                          minimumSize: const Size.fromHeight(40),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _textController,
                  maxLines: 3,
                  minLines: 3,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: palette.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: strings.importInputHint,
                    hintStyle: TextStyle(
                      fontSize: 11.5,
                      color: palette.textSecondary.withOpacity(0.68),
                    ),
                    filled: true,
                    fillColor: palette.cardSurface.withOpacity(0.55),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: palette.borderColor.withOpacity(0.6),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: palette.borderColor.withOpacity(0.55),
                      ),
                    ),
                    contentPadding: const EdgeInsets.all(11),
                  ),
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: const Color(0xFFEF4444).withOpacity(0.45),
                      ),
                    ),
                    child: Text(
                      _errorMessage!,
                      textAlign: alignStart,
                      style: const TextStyle(
                        color: Color(0xFFEF4444),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    TextButton(
                      onPressed:
                          _isLoading ? null : () => Navigator.of(context).pop(),
                      child: Text(
                        strings.cancelAction,
                        style: TextStyle(color: palette.textSecondary),
                      ),
                    ),
                    FilledButton(
                      onPressed:
                          _isLoading ? null : () => _processImport(strings),
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.primaryAccent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              strings.addServersAction,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
