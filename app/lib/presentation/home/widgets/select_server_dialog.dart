import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speedll_subscription/speedll_subscription.dart';

import '../../../application/connection/connection_controller.dart';
import '../../../application/connection/connection_state.dart';
import '../../../application/localization/app_strings.dart';
import '../../../application/localization/locale_controller.dart';
import '../../../application/theme/theme_controller.dart';
import '../../../domain/ping/ping_service.dart';
import '../../../domain/profiles/country_flag_resolver.dart';
import 'country_flag_avatar.dart';
import 'import_subscription_dialog.dart';
import 'qr_share_dialog.dart';

class SelectServerDialog extends ConsumerWidget {
  const SelectServerDialog({this.initialSubscriptionId, super.key});

  final String? initialSubscriptionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(themePaletteProvider);
    return Dialog(
      backgroundColor: palette.dialogBackground,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 740),
        child: ProfilesBrowserPanel(
          isModal: true,
          initialSubscriptionId: initialSubscriptionId,
        ),
      ),
    );
  }
}

/// Modern Hiddify-style independent profile manager.
/// Each subscription is displayed as its own card with user name, status,
/// volume/expiry metrics, smart mode toggle, refresh, and delete actions.
/// Configs are grouped neatly by country in an expandable accordion.
class ProfilesBrowserPanel extends ConsumerStatefulWidget {
  const ProfilesBrowserPanel({
    this.isModal = false,
    this.initialSubscriptionId,
    super.key,
  });

  final bool isModal;
  final String? initialSubscriptionId;

  @override
  ConsumerState<ProfilesBrowserPanel> createState() =>
      _ProfilesBrowserPanelState();
}

class _ProfilesBrowserPanelState extends ConsumerState<ProfilesBrowserPanel> {
  final Set<String> _expandedSubscriptionIds = <String>{};
  bool _initialized = false;
  bool _manualExpanded = false;
  bool _sortByPing = false;

  void _ensureInitialized(
    List<SubscriptionSource> subscriptions,
    String? activeSubId,
    List<ServerProfile> manualProfiles,
  ) {
    if (_initialized) return;
    if (subscriptions.isEmpty && manualProfiles.isEmpty) return;
    _initialized = true;

    final targetSubId = widget.initialSubscriptionId;
    if (targetSubId != null &&
        subscriptions.any((s) => s.id == targetSubId)) {
      _expandedSubscriptionIds.add(targetSubId);
    } else if (activeSubId != null &&
        subscriptions.any((s) => s.id == activeSubId)) {
      _expandedSubscriptionIds.add(activeSubId);
    } else if (subscriptions.isNotEmpty) {
      _expandedSubscriptionIds.add(subscriptions.first.id);
    } else if (manualProfiles.isNotEmpty) {
      _manualExpanded = true;
    }
  }

  String _resolveSubName(
    SubscriptionSource sub,
    List<ServerProfile> subProfiles,
  ) {
    final cleanSub = SubscriptionSource.sanitizeSubscriberName(
      sub.subscriberName,
    );
    if (cleanSub != null) {
      return SubscriptionSource.formatSubscriptionTitle(cleanSub);
    }

    final d = sub.displayUserName;
    if (!d.contains('.') &&
        !d.contains('(') &&
        d != 'اشتراک کاربر' &&
        !d.toLowerCase().contains('base64:')) {
      return d;
    }

    final extracted = SubscriptionSource.extractSubscriberName(
      url: sub.url,
      profiles: subProfiles,
    );
    if (extracted != null && extracted.isNotEmpty) {
      return SubscriptionSource.formatSubscriptionTitle(extracted);
    }

    final clean = SubscriptionSource.sanitizeSubscriberName(
      sub.name.replaceAll(RegExp(r'\s*\([^\)]+\)'), ''),
      allowDots: false,
    );
    if (clean != null) {
      return SubscriptionSource.formatSubscriptionTitle(clean);
    }

    return d;
  }

  String _transportSummary(ServerProfile profile) {
    final extra = profile.extraParams;
    final parts = <String>[profile.protocol.toUpperCase()];
    final net =
        (extra['transportType'] ?? extra['type'] ?? extra['network'] ?? '')
            .toString()
            .trim();
    if (net.isNotEmpty && net.toLowerCase() != 'tcp') {
      parts.add(net.toUpperCase());
    }
    final sec = (extra['security'] ?? '').toString().trim();
    if (sec.isNotEmpty && sec.toLowerCase() != 'none') {
      parts.add(sec.toUpperCase());
    } else if (extra['tls'] == true || extra['tls'] == 'tls') {
      parts.add('TLS');
    }
    return parts.join(' · ');
  }

  Color _pingBadgeColor(int? pingMs) {
    if (pingMs == null) return const Color(0xFF64748B);
    if (pingMs < 0) return const Color(0xFFEF4444);
    if (pingMs < 180) return const Color(0xFF16A34A);
    if (pingMs < 380) return const Color(0xFFD97706);
    return const Color(0xFFEA580C);
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(appStringsProvider);
    final palette = ref.watch(themePaletteProvider);
    final profiles = ref.watch(profilesListProvider);
    final subscriptions = ref.watch(subscriptionsListProvider);
    final connState = ref.watch(connectionControllerProvider);
    final activeProfile = connState.activeProfile;
    final activeSubId =
        activeProfile?.extraParams['subscriptionId']?.toString();

    final subById = <String, SubscriptionSource>{
      for (final s in subscriptions) s.id: s,
    };

    final connectableProfiles =
        profiles.where(PingService.isConnectableServer).toList();
    final manualProfiles = connectableProfiles
        .where(
          (p) =>
              p.extraParams['subscriptionId'] == null ||
              !subById.containsKey(p.extraParams['subscriptionId'].toString()),
        )
        .toList();

    _ensureInitialized(subscriptions, activeSubId, manualProfiles);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Row: Close (if modal) + Title + Ping All + Add Subscription
          Row(
            children: [
              if (widget.isModal)
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: IconButton.styleFrom(
                    backgroundColor: palette.textPrimary.withOpacity(0.10),
                  ),
                  icon: Icon(Icons.close_rounded, color: palette.textPrimary),
                ),
              if (widget.isModal) const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strings.myProfilesTitle,
                  textAlign:
                      widget.isModal ? TextAlign.center : TextAlign.start,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              IconButton(
                tooltip: strings.sortByPing,
                onPressed: () => setState(() => _sortByPing = !_sortByPing),
                style: IconButton.styleFrom(
                  backgroundColor: _sortByPing
                      ? palette.secondaryAccent.withOpacity(0.24)
                      : palette.primaryAccent.withOpacity(0.14),
                ),
                icon: Icon(
                  Icons.sort_rounded,
                  size: 20,
                  color: _sortByPing
                      ? palette.secondaryAccent
                      : palette.textPrimary.withOpacity(0.85),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: strings.testAllPings,
                onPressed: connState.isPingingAll
                    ? null
                    : () async {
                        await ref
                            .read(connectionControllerProvider.notifier)
                            .pingAllProfiles();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(strings.pingingAllCompletedToast),
                              duration: const Duration(seconds: 2),
                              backgroundColor: const Color(0xFF16A34A),
                            ),
                          );
                        }
                      },
                style: IconButton.styleFrom(
                  backgroundColor: palette.primaryAccent.withOpacity(0.20),
                ),
                icon: connState.isPingingAll
                    ? SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: palette.textPrimary,
                        ),
                      )
                    : Icon(
                        Icons.speed_rounded,
                        color: palette.secondaryAccent,
                        size: 21,
                      ),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: strings.addSubscriptionOrConfig,
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (_) => const ImportSubscriptionDialog(),
                  );
                },
                style: IconButton.styleFrom(
                  backgroundColor: palette.primaryAccent.withOpacity(0.24),
                ),
                icon: Icon(
                  Icons.add_rounded,
                  color: palette.textPrimary,
                  size: 24,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Main Content: Independent Subscription Cards
          Expanded(
            child: subscriptions.isEmpty && manualProfiles.isEmpty
                ? _buildEmptyState(palette, strings)
                : ListView(
                    padding: const EdgeInsets.only(bottom: 12),
                    children: [
                      // Subscriptions list
                      for (final sub in subscriptions) ...[
                        _buildSubscriptionCard(
                          context: context,
                          sub: sub,
                          subProfiles: connectableProfiles
                              .where(
                                (p) =>
                                    p.extraParams['subscriptionId']
                                        ?.toString() ==
                                    sub.id,
                              )
                              .toList(),
                          isActive: activeSubId == sub.id,
                          isExpanded:
                              _expandedSubscriptionIds.contains(sub.id),
                          palette: palette,
                          strings: strings,
                          connState: connState,
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Manual profiles card (if any exist)
                      if (manualProfiles.isNotEmpty) ...[
                        _buildManualCard(
                          context: context,
                          manualProfiles: manualProfiles,
                          isActive: activeProfile != null &&
                              (activeSubId == null ||
                                  !subById.containsKey(activeSubId)),
                          isExpanded: _manualExpanded,
                          palette: palette,
                          strings: strings,
                          connState: connState,
                        ),
                        const SizedBox(height: 14),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(SpeedllThemePalette palette, AppStrings strings) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: palette.primaryAccent.withOpacity(0.12),
              ),
              child: Icon(
                Icons.dns_outlined,
                size: 48,
                color: palette.primaryAccent,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              strings.noProfilesYet,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.textPrimary.withOpacity(0.85),
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (_) => const ImportSubscriptionDialog(),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.primaryAccent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 11,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: const Icon(Icons.add_rounded, size: 20),
              label: Text(
                strings.addSubscriptionOrConfig,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubscriptionCard({
    required BuildContext context,
    required SubscriptionSource sub,
    required List<ServerProfile> subProfiles,
    required bool isActive,
    required bool isExpanded,
    required SpeedllThemePalette palette,
    required AppStrings strings,
    required ConnectionUiState connState,
  }) {
    final displayName = _resolveSubName(sub, subProfiles);
    final info = sub.userInfo;
    final used = info?.usedBytes;
    final total = info?.totalBytes;
    final fraction = info?.usedFraction;
    final days = info?.remainingDays();
    final hasVolume = total != null && total > 0;

    return Container(
      decoration: BoxDecoration(
        color: palette.isLight
            ? Colors.white.withOpacity(0.96)
            : palette.cardSurface.withOpacity(0.92),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isActive
              ? palette.secondaryAccent.withOpacity(0.85)
              : palette.borderColor,
          width: isActive ? 2.0 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: isActive
                ? palette.secondaryAccent.withOpacity(0.18)
                : Colors.black.withOpacity(0.12),
            blurRadius: isActive ? 16 : 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Top Card Header: Avatar + User/Profile Name + Active Badge / Select Button
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [
                        palette.primaryAccent.withOpacity(0.35),
                        palette.secondaryAccent.withOpacity(0.25),
                      ],
                    ),
                  ),
                  child: Icon(
                    Icons.person_rounded,
                    size: 21,
                    color: palette.secondaryAccent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        strings.serversCountLabel(subProfiles.length),
                        style: TextStyle(
                          fontSize: 11,
                          color: palette.textPrimary.withOpacity(0.60),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (isActive)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF16A34A).withOpacity(0.20),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF4ADE80).withOpacity(0.85),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 13,
                          color: Color(0xFF4ADE80),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          strings.activeStatus,
                          style: const TextStyle(
                            color: Color(0xFF4ADE80),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  OutlinedButton(
                    onPressed: () => _activateSubscription(sub, subProfiles),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      minimumSize: const Size(0, 32),
                      side: BorderSide(
                        color: palette.primaryAccent.withOpacity(0.65),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      strings.selectAction,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: palette.primaryAccent,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // 2. Volume & Days Remaining Row with slim progress bar
          if (info != null && (hasVolume || days != null)) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      if (hasVolume && used != null) ...[
                        Text(
                          '📊 ${SubscriptionUserInfo.formatBytes(used)} / ${SubscriptionUserInfo.formatBytes(total)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary.withOpacity(0.85),
                          ),
                        ),
                      ],
                      if (hasVolume && days != null)
                        Text(
                          '  |  ',
                          style: TextStyle(
                            color: palette.textPrimary.withOpacity(0.40),
                          ),
                        ),
                      if (days != null) ...[
                        Text(
                          '⏳ $days ${strings.subscriptionUsageDaysLeft}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: days <= 3
                                ? const Color(0xFFEF4444)
                                : palette.secondaryAccent,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (fraction != null) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: fraction,
                        minHeight: 4,
                        backgroundColor: palette.isLight
                            ? Colors.black.withOpacity(0.08)
                            : Colors.white.withOpacity(0.12),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          fraction >= 0.85
                              ? const Color(0xFFEF4444)
                              : fraction >= 0.65
                                  ? const Color(0xFFF59E0B)
                                  : palette.secondaryAccent,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],

          const SizedBox(height: 6),

          // 3. Actions Strip: Row 1 [⚡ هوشمند | 👁️ مشاهده کانفیگ‌ها] + Row 2 [🔄 | 📋 | QR | 🗑️]
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: palette.isLight
                  ? Colors.black.withOpacity(0.03)
                  : Colors.white.withOpacity(0.03),
              borderRadius: BorderRadius.circular(16),
            ),
            margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    // Smart Mode action
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () async {
                        if (!isActive && subProfiles.isNotEmpty) {
                          await _activateSubscription(sub, subProfiles);
                        }
                        await ref
                            .read(connectionControllerProvider.notifier)
                            .setSmartMode(true);
                        if (context.mounted && connState.isConnected) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(strings.switchedWhileConnectedToast),
                              backgroundColor: const Color(0xFF16A34A),
                            ),
                          );
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isActive && connState.isSmartMode
                              ? palette.secondaryAccent.withOpacity(0.24)
                              : palette.primaryAccent.withOpacity(0.10),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isActive && connState.isSmartMode
                                ? palette.secondaryAccent
                                : Colors.transparent,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.bolt_rounded,
                              size: 15,
                              color: isActive && connState.isSmartMode
                                  ? palette.secondaryAccent
                                  : palette.textPrimary.withOpacity(0.85),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              strings.smartBadge,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: isActive && connState.isSmartMode
                                    ? palette.secondaryAccent
                                    : palette.textPrimary.withOpacity(0.85),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(width: 8),

                    // View Configs action
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          setState(() {
                            if (isExpanded) {
                              _expandedSubscriptionIds.remove(sub.id);
                            } else {
                              _expandedSubscriptionIds.add(sub.id);
                            }
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: isExpanded
                                ? palette.primaryAccent.withOpacity(0.20)
                                : palette.primaryAccent.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                isExpanded
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.visibility_outlined,
                                size: 15,
                                color: palette.textPrimary,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  isExpanded
                                      ? strings.hideConfigsLabel
                                      : '${strings.viewConfigsLabel} (${subProfiles.length})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _CompactToolChip(
                            icon: Icons.refresh_rounded,
                            label: strings.refreshLabel,
                            palette: palette,
                            isLoading: connState.isRefreshingSubscriptions,
                            onTap: connState.isRefreshingSubscriptions
                                ? null
                                : () async {
                                    final res = await ref
                                        .read(connectionControllerProvider
                                            .notifier)
                                        .refreshSubscriptionsNow();
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            res.isSuccess
                                                ? (res.isStatusOnly
                                                    ? strings
                                                        .subscriptionUpdatedExpiredToast
                                                    : strings
                                                        .subscriptionsUpdatedToast)
                                                : (res.errorMessage ??
                                                    strings
                                                        .subscriptionsUpdateFailedToast),
                                          ),
                                          backgroundColor: !res.isSuccess
                                              ? const Color(0xFFEF4444)
                                              : res.isStatusOnly
                                                  ? const Color(0xFFD97706)
                                                  : const Color(0xFF16A34A),
                                        ),
                                      );
                                    }
                                  },
                          ),
                          if (sub.url.trim().isNotEmpty) ...[
                            _CompactToolChip(
                              icon: Icons.content_copy_rounded,
                              label: strings.copyLinkAction,
                              palette: palette,
                              onTap: () => _copyShareLink(
                                context: context,
                                text: sub.url.trim(),
                                toastMessage:
                                    strings.subscriptionLinkCopiedToast,
                              ),
                            ),
                            _CompactToolChip(
                              icon: Icons.qr_code_2_rounded,
                              label: 'QR',
                              iconColor: palette.primaryAccent,
                              palette: palette,
                              onTap: () => QrShareDialog.show(
                                context,
                                title: strings.qrShareSubscriptionTitle,
                                subtitle: displayName,
                                shareText: sub.url.trim(),
                                copiedToast:
                                    strings.subscriptionLinkCopiedToast,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    _CompactIconAction(
                      tooltip: strings.deleteSubscriptionTitle,
                      icon: Icons.delete_outline_rounded,
                      iconSize: 18,
                      boxSize: 28,
                      color: const Color(0xFFEF4444),
                      onTap: () => _confirmDeleteSubscription(
                        context: context,
                        sub: sub,
                        displayName: displayName,
                        palette: palette,
                        strings: strings,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 4. Expanded Server List (grouped by country)
          if (isExpanded) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
              decoration: BoxDecoration(
                color: palette.isLight
                    ? Colors.grey.shade50.withOpacity(0.85)
                    : Colors.black.withOpacity(0.18),
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(22),
                  bottomRight: Radius.circular(22),
                ),
              ),
              child: subProfiles.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        strings.noConnectableServersInSub,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: palette.textPrimary.withOpacity(0.65),
                          fontSize: 12,
                        ),
                      ),
                    )
                  : _buildGroupedConfigsList(
                      profiles: subProfiles,
                      connState: connState,
                      palette: palette,
                      strings: strings,
                      activeSubId: sub.id,
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildManualCard({
    required BuildContext context,
    required List<ServerProfile> manualProfiles,
    required bool isActive,
    required bool isExpanded,
    required SpeedllThemePalette palette,
    required AppStrings strings,
    required ConnectionUiState connState,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: palette.isLight
            ? Colors.white.withOpacity(0.96)
            : palette.cardSurface.withOpacity(0.92),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isActive
              ? palette.secondaryAccent.withOpacity(0.85)
              : palette.borderColor,
          width: isActive ? 2.0 : 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: palette.primaryAccent.withOpacity(0.18),
                  ),
                  child: Icon(
                    Icons.vpn_key_rounded,
                    size: 19,
                    color: palette.primaryAccent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.manualConfigsSectionTitle,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        strings.serversCountLabel(manualProfiles.length),
                        style: TextStyle(
                          fontSize: 11,
                          color: palette.textPrimary.withOpacity(0.60),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isActive)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF16A34A).withOpacity(0.20),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF4ADE80).withOpacity(0.85),
                      ),
                    ),
                    child: Text(
                      strings.activeStatus,
                      style: const TextStyle(
                        color: Color(0xFF4ADE80),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: palette.isLight
                  ? Colors.black.withOpacity(0.03)
                  : Colors.white.withOpacity(0.03),
              borderRadius: BorderRadius.circular(16),
            ),
            margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () =>
                        setState(() => _manualExpanded = !_manualExpanded),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: _manualExpanded
                            ? palette.primaryAccent.withOpacity(0.20)
                            : palette.primaryAccent.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _manualExpanded
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.visibility_outlined,
                            size: 15,
                            color: palette.textPrimary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _manualExpanded
                                ? strings.hideConfigsLabel
                                : '${strings.viewConfigsLabel} (${manualProfiles.length})',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: strings.clearManualConfigsPrompt,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _confirmDeleteManual(
                    context: context,
                    palette: palette,
                    strings: strings,
                  ),
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: Color(0xFFEF4444),
                  ),
                ),
              ],
            ),
          ),
          if (_manualExpanded) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
              decoration: BoxDecoration(
                color: palette.isLight
                    ? Colors.grey.shade50.withOpacity(0.85)
                    : Colors.black.withOpacity(0.18),
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(22),
                  bottomRight: Radius.circular(22),
                ),
              ),
              child: _buildGroupedConfigsList(
                profiles: manualProfiles,
                connState: connState,
                palette: palette,
                strings: strings,
                activeSubId: null,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGroupedConfigsList({
    required List<ServerProfile> profiles,
    required ConnectionUiState connState,
    required SpeedllThemePalette palette,
    required AppStrings strings,
    required String? activeSubId,
  }) {
    final sortedProfiles = [...profiles];
    if (_sortByPing) {
      sortedProfiles.sort((a, b) {
        final benchA = connState.serverBenchmarks[a.id];
        final benchB = connState.serverBenchmarks[b.id];
        final hasScoreA = benchA != null && benchA.reachable && benchA.score > 0;
        final hasScoreB = benchB != null && benchB.reachable && benchB.score > 0;
        if (hasScoreA && hasScoreB) {
          return benchB.score.compareTo(benchA.score);
        }
        if (hasScoreA != hasScoreB) {
          return hasScoreA ? -1 : 1;
        }
        final pingA = connState.pingForProfile(a.id);
        final pingB = connState.pingForProfile(b.id);
        final scoreA = (pingA != null && pingA > 0) ? pingA : 999999;
        final scoreB = (pingB != null && pingB > 0) ? pingB : 999999;
        return scoreA.compareTo(scoreB);
      });
    }

    // Group by Country
    final countryMap = <String, List<ServerProfile>>{};
    for (final p in sortedProfiles) {
      final loc = CountryFlagResolver.resolve(p);
      final key = loc.localizedNameFor(strings.language);
      countryMap.putIfAbsent(key, () => <ServerProfile>[]).add(p);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in countryMap.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4, right: 4, left: 4),
            child: Row(
              children: [
                CountryFlagAvatar(
                  location: CountryFlagResolver.resolve(entry.value.first),
                  size: 18,
                ),
                const SizedBox(width: 6),
                Text(
                  '${entry.key} (${entry.value.length})',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary.withOpacity(0.85),
                  ),
                ),
              ],
            ),
          ),
          for (final profile in entry.value) ...[
            _buildCompactServerRow(
              profile: profile,
              connState: connState,
              palette: palette,
              strings: strings,
            ),
            const SizedBox(height: 6),
          ],
        ],
      ],
    );
  }

  Widget _buildCompactServerRow({
    required ServerProfile profile,
    required ConnectionUiState connState,
    required SpeedllThemePalette palette,
    required AppStrings strings,
  }) {
    final isSelected = profile.id == connState.activeProfile?.id &&
        !connState.isSmartMode;
    final isCurrentActive = profile.id == connState.activeProfile?.id;
    final isConnectable = PingService.isConnectableServer(profile);
    final isExpiredStatus = !isConnectable &&
        SafeProxyUri.isExpiredStatusText(profile.displayName);
    final loc = CountryFlagResolver.resolve(profile);
    final pingMs = connState.pingForProfile(profile.id);
    final pingColor = _pingBadgeColor(pingMs);
    final bench = connState.serverBenchmarks[profile.id];

    return Container(
      decoration: BoxDecoration(
        color: palette.isLight
            ? Colors.white
            : palette.cardSurface.withOpacity(0.95),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isExpiredStatus
              ? const Color(0xFFEF4444).withOpacity(0.65)
              : isCurrentActive
                  ? palette.primaryAccent
                  : palette.borderColor.withOpacity(0.65),
          width: isCurrentActive ? 1.8 : 1.0,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () async {
            final wasConnected = connState.isConnected;
            await ref
                .read(connectionControllerProvider.notifier)
                .selectProfile(profile, manualSelection: true);
            if (!mounted) return;
            if (wasConnected) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(strings.switchedWhileConnectedToast),
                  backgroundColor: const Color(0xFF16A34A),
                ),
              );
            }
            if (widget.isModal) {
              Navigator.of(context).pop();
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CountryFlagAvatar(location: loc, size: 24),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        profile.displayName,
                        maxLines: isConnectable ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isExpiredStatus
                              ? const Color(0xFFEF4444)
                              : palette.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: isConnectable ? 13 : 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (!isConnectable)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: (isExpiredStatus
                                  ? const Color(0xFFEF4444)
                                  : const Color(0xFFF59E0B))
                              .withOpacity(0.14),
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(
                            color: (isExpiredStatus
                                    ? const Color(0xFFEF4444)
                                    : const Color(0xFFF59E0B))
                                .withOpacity(0.45),
                          ),
                        ),
                        child: Text(
                          isExpiredStatus
                              ? strings.expiredBadge
                              : strings.statusNodeBadge,
                          style: TextStyle(
                            color: isExpiredStatus
                                ? const Color(0xFFEF4444)
                                : const Color(0xFFD97706),
                            fontWeight: FontWeight.w800,
                            fontSize: 10,
                          ),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: pingColor.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: pingColor.withOpacity(0.40)),
                        ),
                        child: Text(
                          strings.pingMsValue(pingMs),
                          style: TextStyle(
                            color: pingColor,
                            fontWeight: FontWeight.w800,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    const SizedBox(width: 6),
                    Icon(
                      isSelected || isCurrentActive
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      size: 18,
                      color: isSelected || isCurrentActive
                          ? palette.primaryAccent
                          : Colors.blueGrey.shade400,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const SizedBox(width: 32),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: palette.primaryAccent.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          _transportSummary(profile),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.primaryAccent,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          () {
                            final rawHost =
                                (profile.serverAddress ?? '—').trim();
                            final port = profile.serverPort ?? 443;
                            final formattedHost = rawHost.contains(':') &&
                                    !rawHost.startsWith('[')
                                ? '[$rawHost]'
                                : rawHost;
                            return '$formattedHost:$port';
                          }(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.textSecondary.withOpacity(0.75),
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ),
                    if (isConnectable) ...[
                      const SizedBox(width: 4),
                      _CompactIconAction(
                        tooltip: strings.copyConfigTooltip,
                        icon: Icons.content_copy_rounded,
                        iconSize: 15,
                        boxSize: 26,
                        color: palette.textSecondary.withOpacity(0.88),
                        onTap: () {
                          final exported =
                              _serializeOrToast(context, strings, profile);
                          if (exported == null) return;
                          _copyShareLink(
                            context: context,
                            text: exported,
                            toastMessage: strings.configCopiedToast,
                          );
                        },
                      ),
                      _CompactIconAction(
                        tooltip: strings.shareQrTooltip,
                        icon: Icons.qr_code_2_rounded,
                        iconSize: 16,
                        boxSize: 26,
                        color: palette.primaryAccent,
                        onTap: () {
                          final exported =
                              _serializeOrToast(context, strings, profile);
                          if (exported == null) return;
                          QrShareDialog.show(
                            context,
                            title: strings.qrShareConfigTitle,
                            subtitle: profile.displayName,
                            shareText: exported,
                            copiedToast: strings.configCopiedToast,
                          );
                        },
                      ),
                    ],
                    _CompactIconAction(
                      tooltip: strings.confirmDelete,
                      icon: Icons.close_rounded,
                      iconSize: 16,
                      boxSize: 24,
                      color: palette.textSecondary.withOpacity(0.68),
                      onTap: () async {
                        await ref
                            .read(profilesListProvider.notifier)
                            .removeProfile(profile.id);
                      },
                    ),
                  ],
                ),
                if (bench != null && (bench.hasThroughput || !bench.reachable))
                  Padding(
                    padding: const EdgeInsets.only(top: 5, left: 32, right: 32),
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (bench.hasThroughput) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF16A34A).withOpacity(0.14),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                '↓ ${bench.downloadMbps.toStringAsFixed(1)} · ↑ ${bench.uploadMbps.toStringAsFixed(1)} Mbps',
                                style: const TextStyle(
                                  color: Color(0xFF22C55E),
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ] else if (!bench.reachable) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.orange.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                strings.tunnelCheckFailedBadge,
                                style: const TextStyle(
                                  color: Colors.orange,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String? _serializeOrToast(
    BuildContext context,
    AppStrings strings,
    ServerProfile profile,
  ) {
    final exported = ProxyUriSerializer.serialize(profile);
    if (exported != null) return exported;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(strings.configExportUnavailableToast),
        backgroundColor: const Color(0xFFEF4444),
      ),
    );
    return null;
  }

  Future<void> _copyShareLink({
    required BuildContext context,
    required String text,
    required String toastMessage,
  }) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(toastMessage),
        backgroundColor: const Color(0xFF16A34A),
      ),
    );
  }

  Future<void> _activateSubscription(
    SubscriptionSource sub,
    List<ServerProfile> subProfiles,
  ) async {
    final connNotifier = ref.read(connectionControllerProvider.notifier);
    if (subProfiles.isNotEmpty) {
      await connNotifier.selectProfile(subProfiles.first, manualSelection: true);
    }
  }

  Future<void> _confirmDeleteSubscription({
    required BuildContext context,
    required SubscriptionSource sub,
    required String displayName,
    required SpeedllThemePalette palette,
    required AppStrings strings,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.dialogBackground,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444)),
            const SizedBox(width: 8),
            Text(
              strings.deleteSubscriptionTitle,
              style: TextStyle(color: palette.textPrimary, fontSize: 16),
            ),
          ],
        ),
        content: Text(
          strings.deleteSubscriptionPrompt(displayName),
          style: TextStyle(
            color: palette.textPrimary.withOpacity(0.85),
            fontSize: 13.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              strings.cancelAction,
              style: TextStyle(color: palette.textPrimary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(strings.confirmDelete),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref
          .read(connectionControllerProvider.notifier)
          .deleteSubscription(sub.id);
    }
  }

  Future<void> _confirmDeleteManual({
    required BuildContext context,
    required SpeedllThemePalette palette,
    required AppStrings strings,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.dialogBackground,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444)),
            const SizedBox(width: 8),
            Text(
              strings.manualConfigsSectionTitle,
              style: TextStyle(color: palette.textPrimary, fontSize: 16),
            ),
          ],
        ),
        content: Text(
          strings.clearManualConfigsPrompt,
          style: TextStyle(
            color: palette.textPrimary.withOpacity(0.85),
            fontSize: 13.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              strings.cancelAction,
              style: TextStyle(color: palette.textPrimary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(strings.confirmDelete),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref
          .read(connectionControllerProvider.notifier)
          .deleteManualProfiles();
    }
  }
}

class _CompactToolChip extends StatelessWidget {
  const _CompactToolChip({
    required this.icon,
    required this.label,
    required this.palette,
    this.iconColor,
    this.isLoading = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final SpeedllThemePalette palette;
  final Color? iconColor;
  final bool isLoading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: palette.primaryAccent.withOpacity(0.08),
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4.5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isLoading)
                const SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(strokeWidth: 1.8),
                )
              else
                Icon(
                  icon,
                  size: 14,
                  color: iconColor ?? palette.textPrimary.withOpacity(0.85),
                ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary.withOpacity(0.88),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactIconAction extends StatelessWidget {
  const _CompactIconAction({
    required this.tooltip,
    required this.icon,
    required this.iconSize,
    required this.boxSize,
    required this.color,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final double iconSize;
  final double boxSize;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: SizedBox(
            width: boxSize,
            height: boxSize,
            child: Icon(icon, size: iconSize, color: color),
          ),
        ),
      ),
    );
  }
}
