import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/localization/app_strings.dart';
import '../../../application/localization/locale_controller.dart';
import '../../../application/theme/theme_controller.dart';
import '../../../domain/links/app_link_service.dart';
import '../../../domain/update/app_update_service.dart';
import '../../../domain/version/app_version.dart';

/// Opens an HTTPS URL externally and falls back to copying it cleanly if no
/// browser handler is available on the device.
Future<void> openExternalLinkWithFallback(
  BuildContext context,
  WidgetRef ref,
  AppStrings strings,
  String url,
) async {
  final opened = await ref.read(appLinkServiceProvider).openExternalUrl(url);
  if (opened || !context.mounted) return;
  await Clipboard.setData(ClipboardData(text: url));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(strings.linkOpenFailedToast),
      backgroundColor: const Color(0xFFD97706),
    ),
  );
}

/// Shows the interactive GitHub Releases update-checker dialog.
Future<void> showAppUpdateDialog(
  BuildContext context,
  WidgetRef ref,
  SpeedllThemePalette palette,
  AppStrings strings,
) {
  return showDialog<void>(
    context: context,
    builder: (_) => _AppUpdateDialog(palette: palette, strings: strings),
  );
}

class _AppUpdateDialog extends ConsumerStatefulWidget {
  const _AppUpdateDialog({
    required this.palette,
    required this.strings,
  });

  final SpeedllThemePalette palette;
  final AppStrings strings;

  @override
  ConsumerState<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends ConsumerState<_AppUpdateDialog> {
  bool _loading = true;
  AppUpdateResult? _result;

  @override
  void initState() {
    super.initState();
    _runCheck();
  }

  Future<void> _runCheck() async {
    setState(() => _loading = true);
    final res = await ref.read(appUpdateServiceProvider).checkForUpdates();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _result = res;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final strings = widget.strings;
    final res = _result;

    final IconData headerIcon;
    final Color headerColor;
    final String titleText;
    if (_loading) {
      headerIcon = Icons.system_update_rounded;
      headerColor = palette.primaryAccentLight;
      titleText = strings.appUpdateTitle;
    } else if (res?.status == AppUpdateStatus.updateAvailable) {
      headerIcon = Icons.new_releases_rounded;
      headerColor = const Color(0xFF10B981);
      titleText = strings.updateAvailableTitle('v${res!.latestVersion}');
    } else if (res?.status == AppUpdateStatus.upToDate) {
      headerIcon = Icons.verified_rounded;
      headerColor = const Color(0xFF10B981);
      titleText = strings.upToDateTitle;
    } else if (res?.status == AppUpdateStatus.noPublishedRelease) {
      headerIcon = Icons.info_outline_rounded;
      headerColor = const Color(0xFF38BDF8);
      titleText = strings.noPublishedReleaseTitle;
    } else {
      headerIcon = Icons.cloud_off_rounded;
      headerColor = const Color(0xFFF59E0B);
      titleText = strings.updateCheckFailedTitle;
    }

    return AlertDialog(
      backgroundColor: palette.dialogBackground,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Row(
        children: [
          Icon(headerIcon, color: headerColor, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              titleText,
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      content: _loading
          ? Row(
              children: [
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: palette.secondaryAccent,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    strings.checkingUpdatesLabel,
                    style: TextStyle(
                      color: palette.textPrimary.withOpacity(0.86),
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ],
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    switch (res?.status) {
                      AppUpdateStatus.updateAvailable =>
                        strings.updateAvailableBody(
                          AppVersion.fullVersion,
                          'v${res?.latestVersion ?? ""}',
                        ),
                      AppUpdateStatus.upToDate =>
                        strings.upToDateBody(AppVersion.fullVersion),
                      AppUpdateStatus.noPublishedRelease =>
                        strings.noPublishedReleaseBody,
                      _ => strings.updateCheckFailedBody,
                    },
                    style: TextStyle(
                      color: palette.textPrimary.withOpacity(0.86),
                      fontSize: 13.5,
                      height: 1.5,
                    ),
                  ),
                  if (res?.releaseNotes != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: palette.cardSurface.withOpacity(0.75),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: palette.borderColor.withOpacity(0.55),
                        ),
                      ),
                      child: Text(
                        res!.releaseNotes!,
                        style: TextStyle(
                          color: palette.textPrimary.withOpacity(0.8),
                          fontSize: 12,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
      actions: [
        if (!_loading && res?.status != AppUpdateStatus.updateAvailable)
          TextButton(
            onPressed: _runCheck,
            child: Text(strings.recheckUpdatesButton),
          ),
        if (!_loading)
          TextButton(
            onPressed: () {
              final url = (res?.status == AppUpdateStatus.updateAvailable
                      ? (res?.downloadUrl ?? res?.releaseUrl)
                      : res?.releaseUrl) ??
                  AppVersion.releasesUrl;
              unawaited(
                openExternalLinkWithFallback(context, ref, strings, url),
              );
            },
            child: Text(
              res?.status == AppUpdateStatus.updateAvailable
                  ? strings.downloadUpdateButton
                  : strings.openReleasesButton,
            ),
          ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          style: FilledButton.styleFrom(
            backgroundColor: palette.primaryAccent,
          ),
          child: Text(strings.closeAction),
        ),
      ],
    );
  }
}

/// Dedicated multilingual About Us screen covering App/Core versions, Updates,
/// Terms of Service, Privacy Policy, Third-Party Licenses, Source Code, and Telegram.
class AboutAppPage extends ConsumerWidget {
  const AboutAppPage({super.key});

  void _showTextDialog(
    BuildContext context, {
    required SpeedllThemePalette palette,
    required AppStrings strings,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String body,
    Widget? extraAction,
  }) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.dialogBackground,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            Icon(icon, color: iconColor, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Text(
            body,
            style: TextStyle(
              color: palette.textPrimary.withOpacity(0.86),
              fontSize: 13.2,
              height: 1.58,
            ),
          ),
        ),
        actions: [
          if (extraAction != null) extraAction,
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: FilledButton.styleFrom(
              backgroundColor: palette.primaryAccent,
            ),
            child: Text(strings.closeAction),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final localeState = ref.watch(localeControllerProvider);
    final strings = ref.watch(appStringsProvider);
    final palette = ref.watch(themePaletteProvider);
    final hasTelegram = AppVersion.telegramChannelUrl.trim().isNotEmpty;

    return Directionality(
      textDirection: localeState.language.textDirection,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: palette.backgroundGradient,
          ),
        ),
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            foregroundColor: palette.textPrimary,
            title: Text(
              strings.aboutUsTitle,
              style: TextStyle(
                color: palette.textPrimary,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Brand Header Card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: palette.cardSurface.withOpacity(0.86),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: palette.borderColor.withOpacity(0.65),
                    ),
                  ),
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.asset(
                          'assets/branding/app_icon.png',
                          width: 72,
                          height: 72,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              color: palette.primaryAccent.withOpacity(0.22),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Icon(
                              Icons.shield_rounded,
                              size: 40,
                              color: palette.primaryAccentLight,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Speedll Connect',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        strings.appTagline,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: palette.textPrimary.withOpacity(0.72),
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: palette.primaryAccent.withOpacity(0.18),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: palette.primaryAccentLight.withOpacity(0.35),
                          ),
                        ),
                        child: Text(
                          'v${AppVersion.versionName} · Build ${AppVersion.buildNumber}',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: palette.primaryAccentLight,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                _AboutSectionLabel(
                  label: strings.versionAndUpdateSection,
                  palette: palette,
                ),
                _AboutGroupCard(
                  palette: palette,
                  children: [
                    _AboutTile(
                      icon: Icons.info_rounded,
                      iconColor: const Color(0xFF0EA5E9),
                      title: strings.appVersionLabel,
                      trailingValue: AppVersion.fullVersion,
                      palette: palette,
                    ),
                    _AboutTile(
                      icon: Icons.memory_rounded,
                      iconColor: const Color(0xFF14B8A6),
                      title: strings.coreEngineLabel,
                      trailingValue: AppVersion.coreEngineVersion,
                      palette: palette,
                    ),
                    _AboutTile(
                      icon: Icons.system_update_rounded,
                      iconColor: const Color(0xFF10B981),
                      title: strings.appUpdateTitle,
                      subtitle: strings.appUpdateSubtitle,
                      palette: palette,
                      onTap: () => showAppUpdateDialog(
                        context,
                        ref,
                        palette,
                        strings,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                _AboutSectionLabel(
                  label: strings.legalAndPrivacySection,
                  palette: palette,
                ),
                _AboutGroupCard(
                  palette: palette,
                  children: [
                    _AboutTile(
                      icon: Icons.description_rounded,
                      iconColor: const Color(0xFF6366F1),
                      title: strings.termsOfServiceTitle,
                      palette: palette,
                      onTap: () => _showTextDialog(
                        context,
                        palette: palette,
                        strings: strings,
                        icon: Icons.description_rounded,
                        iconColor: const Color(0xFF6366F1),
                        title: strings.termsOfServiceTitle,
                        body: strings.termsOfServiceBody,
                      ),
                    ),
                    _AboutTile(
                      icon: Icons.privacy_tip_rounded,
                      iconColor: const Color(0xFF22C55E),
                      title: strings.privacyPolicyTitle,
                      palette: palette,
                      onTap: () => _showTextDialog(
                        context,
                        palette: palette,
                        strings: strings,
                        icon: Icons.privacy_tip_rounded,
                        iconColor: const Color(0xFF22C55E),
                        title: strings.privacyPolicyTitle,
                        body: strings.privacyPolicyBody,
                      ),
                    ),
                    _AboutTile(
                      icon: Icons.gavel_rounded,
                      iconColor: const Color(0xFFF59E0B),
                      title: strings.thirdPartyLicensesTitle,
                      palette: palette,
                      onTap: () => _showTextDialog(
                        context,
                        palette: palette,
                        strings: strings,
                        icon: Icons.gavel_rounded,
                        iconColor: const Color(0xFFF59E0B),
                        title: strings.thirdPartyLicensesTitle,
                        body: strings.thirdPartyLicensesSummary,
                        extraAction: TextButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            showLicensePage(
                              context: context,
                              applicationName: 'Speedll Connect',
                              applicationVersion: AppVersion.fullVersion,
                            );
                          },
                          child: Text(strings.viewAllPackageLicensesButton),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                _AboutSectionLabel(
                  label: strings.sourceAndCommunitySection,
                  palette: palette,
                ),
                _AboutGroupCard(
                  palette: palette,
                  children: [
                    _AboutTile(
                      icon: Icons.code_rounded,
                      iconColor: const Color(0xFFA855F7),
                      title: strings.sourceCodeTitle,
                      subtitle: strings.sourceCodeSubtitle,
                      palette: palette,
                      onTap: () => openExternalLinkWithFallback(
                        context,
                        ref,
                        strings,
                        AppVersion.sourceCodeUrl,
                      ),
                      trailingWidget: IconButton(
                        tooltip: strings.copyLinkAction,
                        icon: Icon(
                          Icons.copy_rounded,
                          size: 18,
                          color: palette.textPrimary.withOpacity(0.65),
                        ),
                        onPressed: () async {
                          await Clipboard.setData(
                            const ClipboardData(
                              text: AppVersion.sourceCodeUrl,
                            ),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(strings.sourceCodeCopiedToast),
                                backgroundColor: const Color(0xFF16A34A),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                    _AboutTile(
                      icon: Icons.send_rounded,
                      iconColor: const Color(0xFF0EA5E9),
                      title: strings.telegramChannelTitle,
                      subtitle: hasTelegram
                          ? strings.telegramSubtitleConfigured
                          : strings.telegramSubtitlePending,
                      trailingValue:
                          hasTelegram ? null : strings.telegramComingSoonBadge,
                      palette: palette,
                      onTap: () {
                        if (hasTelegram) {
                          unawaited(
                            openExternalLinkWithFallback(
                              context,
                              ref,
                              strings,
                              AppVersion.telegramChannelUrl,
                            ),
                          );
                        } else {
                          _showTextDialog(
                            context,
                            palette: palette,
                            strings: strings,
                            icon: Icons.send_rounded,
                            iconColor: const Color(0xFF0EA5E9),
                            title: strings.telegramChannelTitle,
                            body: strings.telegramNotConfiguredBody,
                            extraAction: TextButton(
                              onPressed: () {
                                Navigator.of(context).pop();
                                unawaited(
                                  openExternalLinkWithFallback(
                                    context,
                                    ref,
                                    strings,
                                    AppVersion.releasesUrl,
                                  ),
                                );
                              },
                              child: Text(strings.openReleasesButton),
                            ),
                          );
                        }
                      },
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

class _AboutSectionLabel extends StatelessWidget {
  const _AboutSectionLabel({
    required this.label,
    required this.palette,
  });

  final String label;
  final SpeedllThemePalette palette;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6, left: 6, bottom: 8),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: palette.primaryAccentLight,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _AboutGroupCard extends StatelessWidget {
  const _AboutGroupCard({
    required this.palette,
    required this.children,
  });

  final SpeedllThemePalette palette;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: palette.cardSurface.withOpacity(0.84),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: palette.borderColor.withOpacity(0.55),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              children[i],
              if (i < children.length - 1)
                Divider(
                  height: 1,
                  thickness: 0.8,
                  indent: 58,
                  endIndent: 16,
                  color: palette.borderColor.withOpacity(0.40),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AboutTile extends StatelessWidget {
  const _AboutTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.palette,
    this.subtitle,
    this.trailingValue,
    this.trailingWidget,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final String? trailingValue;
  final Widget? trailingWidget;
  final VoidCallback? onTap;
  final SpeedllThemePalette palette;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconColor.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 20, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 11.2,
                          color: palette.textPrimary.withOpacity(0.58),
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (trailingWidget != null)
                trailingWidget!
              else if (trailingValue != null)
                Text(
                  trailingValue!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary.withOpacity(0.62),
                  ),
                ),
              if (onTap != null && trailingWidget == null) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_left_rounded,
                  size: 20,
                  color: palette.textPrimary.withOpacity(0.42),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
