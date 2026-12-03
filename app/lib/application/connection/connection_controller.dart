import 'dart:async';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speedll_subscription/speedll_subscription.dart';
import '../../data/storage/secure_profile_storage.dart';
import '../../domain/connection/connection_phase.dart';
import '../../domain/diagnostics/diagnostic_error_mapper.dart';
import '../../domain/engine/android_vpn_engine_adapter.dart';
import '../../domain/engine/connection_engine.dart';
import '../../domain/engine/windows_vpn_engine_adapter.dart';
import '../../domain/ping/ping_service.dart';
import '../../domain/ping/smart_speed_service.dart';
import '../../domain/routing/region_detector.dart';
import '../../domain/scanner/qr_scanner_service.dart';
import '../../domain/share/share_qr_service.dart';
import 'connection_state.dart';

final secureProfileStorageProvider = Provider<SecureProfileStorage>((ref) {
  return const SecureProfileStorage();
});

final qrScannerServiceProvider = Provider<QrScannerService>((ref) {
  return const AndroidQrScannerService();
});

final shareQrServiceProvider = Provider<ShareAndQrService>((ref) {
  return const AndroidShareAndQrService();
});

final pingServiceProvider = Provider<PingService>((ref) {
  return const PingService();
});

final subscriptionUpdaterProvider = Provider<SubscriptionUpdater>((ref) {
  final updater = SubscriptionUpdater();
  ref.onDispose(updater.stopPeriodicRefresh);
  return updater;
});

final connectionEngineProvider = Provider<ConnectionEngine>((ref) {
  if (!Platform.environment.containsKey('FLUTTER_TEST') &&
      (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    return WindowsVpnEngineAdapter();
  }
  return AndroidVpnEngineAdapter();
});

final desktopTunModeProvider =
    StateNotifierProvider<DesktopTunModeNotifier, bool>((ref) {
  final storage = ref.watch(secureProfileStorageProvider);
  final engine = ref.watch(connectionEngineProvider);
  return DesktopTunModeNotifier(storage: storage, engine: engine);
});

class DesktopTunModeNotifier extends StateNotifier<bool> {
  DesktopTunModeNotifier({
    required this.storage,
    required this.engine,
  }) : super(false) {
    _load();
  }

  final SecureProfileStorage storage;
  final ConnectionEngine engine;

  Future<void> _load() async {
    final enabled = await storage.loadDesktopTunMode();
    if (!mounted) return;
    state = enabled;
    _apply(enabled);
  }

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    await storage.saveDesktopTunMode(enabled);
    _apply(enabled);
  }

  void _apply(bool enabled) {
    final currentEngine = engine;
    if (currentEngine is WindowsVpnEngineAdapter) {
      currentEngine.setUseTunAdapter(enabled);
    }
  }
}

final subscriptionsListProvider =
    StateNotifierProvider<SubscriptionsNotifier, List<SubscriptionSource>>(
        (ref) {
  final storage = ref.watch(secureProfileStorageProvider);
  return SubscriptionsNotifier(storage: storage);
});

class SubscriptionsNotifier extends StateNotifier<List<SubscriptionSource>> {
  SubscriptionsNotifier({required this.storage}) : super(const []) {
    _loadInitial();
  }

  final SecureProfileStorage storage;

  Future<void> _loadInitial() async {
    final loaded = await storage.loadSubscriptions();
    if (mounted) {
      final merged = <String, SubscriptionSource>{
        for (final source in loaded) source.id: source,
        for (final source in state) source.id: source,
      };
      state = merged.values.toList();
    }
  }

  Future<void> addOrUpdateSubscription(SubscriptionSource source) async {
    final index = state.indexWhere(
      (s) => s.id == source.id || s.url == source.url,
    );
    if (index >= 0) {
      final updated = [...state];
      updated[index] = source;
      state = updated;
    } else {
      state = [...state, source];
    }
    await storage.saveSubscriptions(state);
  }

  Future<void> removeSubscription(String id) async {
    state = state.where((s) => s.id != id).toList();
    await storage.saveSubscriptions(state);
  }

  Future<void> renameSubscription(String id, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    state = [
      for (final s in state)
        if (s.id == id) s.copyWith(name: trimmed) else s,
    ];
    await storage.saveSubscriptions(state);
  }
}

final profilesListProvider =
    StateNotifierProvider<ProfilesNotifier, List<ServerProfile>>((ref) {
  final storage = ref.watch(secureProfileStorageProvider);
  return ProfilesNotifier(storage: storage);
});

class ProfilesNotifier extends StateNotifier<List<ServerProfile>> {
  ProfilesNotifier({required this.storage}) : super(const []) {
    _loadInitial();
  }

  final SecureProfileStorage storage;

  static bool _shouldKeepProfile(ServerProfile profile) =>
      PingService.isConnectableServer(profile) ||
      profile.extraParams['isStatusOnlyNode'] == true;

  Future<void> _loadInitial() async {
    final allSavedProfiles = await storage.loadProfiles();
    final savedProfiles = allSavedProfiles.where(_shouldKeepProfile).toList();
    if (allSavedProfiles.length != savedProfiles.length) {
      for (final removed in allSavedProfiles.where(
        (profile) => !_shouldKeepProfile(profile),
      )) {
        await storage.deleteProfileSecret(removed.id);
      }
      await storage.saveProfiles(savedProfiles);
    }
    if (mounted && savedProfiles.isNotEmpty) {
      final byId = <String, ServerProfile>{
        for (final profile in savedProfiles) profile.id: profile,
        for (final profile in state) profile.id: profile,
      };
      state = byId.values.toList();
    }
  }

  Future<void> addProfiles(List<ServerProfile> newProfiles) async {
    final byId = <String, ServerProfile>{
      for (final existing in state)
        if (_shouldKeepProfile(existing)) existing.id: existing,
    };
    for (final profile in newProfiles) {
      if (_shouldKeepProfile(profile)) {
        byId[profile.id] = profile;
      }
    }
    state = byId.values.toList();
    await storage.saveProfiles(state);
  }

  /// Replaces all profiles belonging to [subscriptionId] with [newProfiles],
  /// removing entries that no longer exist in the upstream subscription while
  /// preserving manually added profiles and other subscriptions.
  Future<void> replaceSubscriptionProfiles(
    String subscriptionId,
    List<ServerProfile> newProfiles,
  ) async {
    final preserved = state
        .where(
          (p) =>
              p.extraParams['subscriptionId'] != subscriptionId &&
              _shouldKeepProfile(p),
        )
        .toList();
    final merged = <String, ServerProfile>{
      for (final profile in preserved) profile.id: profile,
      for (final profile in newProfiles)
        if (_shouldKeepProfile(profile)) profile.id: profile,
    };
    final removed = state.where(
      (p) =>
          p.extraParams['subscriptionId'] == subscriptionId &&
          !merged.containsKey(p.id),
    );
    state = merged.values.toList();
    for (final profile in removed) {
      await storage.deleteProfileSecret(profile.id);
    }
    await storage.saveProfiles(state);
  }

  Future<void> removeProfile(String id) async {
    state = state.where((p) => p.id != id).toList();
    await storage.deleteProfileSecret(id);
    await storage.saveProfiles(state);
  }

  /// Removes all profiles belonging to [subscriptionId] and purges their saved secrets.
  Future<void> removeSubscriptionProfiles(String subscriptionId) async {
    final toRemove = state
        .where((p) =>
            p.extraParams['subscriptionId']?.toString() == subscriptionId)
        .toList();
    state = state
        .where((p) =>
            p.extraParams['subscriptionId']?.toString() != subscriptionId)
        .toList();
    for (final p in toRemove) {
      await storage.deleteProfileSecret(p.id);
    }
    await storage.saveProfiles(state);
  }

  /// Removes all manual / single profiles that do not belong to any valid subscription.
  Future<void> removeManualProfiles(Set<String> validSubscriptionIds) async {
    final toRemove = state.where((p) {
      final subId = p.extraParams['subscriptionId']?.toString();
      return subId == null || !validSubscriptionIds.contains(subId);
    }).toList();
    final idsToRemove = toRemove.map((p) => p.id).toSet();
    state = state.where((p) => !idsToRemove.contains(p.id)).toList();
    for (final p in toRemove) {
      await storage.deleteProfileSecret(p.id);
    }
    await storage.saveProfiles(state);
  }

  Future<void> clearAllProfiles() async {
    final ids = state.map((p) => p.id).toList();
    state = const [];
    for (final id in ids) {
      await storage.deleteProfileSecret(id);
    }
    await storage.saveProfiles(const []);
  }

  Future<void> renameProfile(String id, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    state = [
      for (final p in state)
        if (p.id == id)
          p.copyWith(displayName: trimmed, updatedAt: DateTime.now().toUtc())
        else
          p,
    ];
    await storage.saveProfiles(state);
  }
}

final smartSpeedServiceProvider = Provider<SmartSpeedService>((ref) {
  final pingService = ref.watch(pingServiceProvider);
  final engine = ref.watch(connectionEngineProvider);
  return SmartSpeedService(
    pingService: pingService,
    nativeBenchmarker: engine is AndroidVpnEngineAdapter
        ? (
            String configJson,
            List<String> candidateIds, {
            int maxFinalists = 5,
          }) =>
            engine.benchmarkCandidates(
              configJson,
              candidateIds,
              maxFinalists: maxFinalists,
            )
        : null,
  );
});

final connectionControllerProvider =
    StateNotifierProvider<ConnectionController, ConnectionUiState>((ref) {
  final engine = ref.watch(connectionEngineProvider);
  final storage = ref.watch(secureProfileStorageProvider);
  final updater = ref.watch(subscriptionUpdaterProvider);
  final pingService = ref.watch(pingServiceProvider);
  final smartSpeedService = ref.watch(smartSpeedServiceProvider);
  final profilesNotifier = ref.read(profilesListProvider.notifier);
  final subscriptionsNotifier = ref.read(subscriptionsListProvider.notifier);

  return ConnectionController(
    engine: engine,
    storage: storage,
    updater: updater,
    pingService: pingService,
    smartSpeedService: smartSpeedService,
    profilesNotifier: profilesNotifier,
    subscriptionsNotifier: subscriptionsNotifier,
    readProfiles: () => ref.read(profilesListProvider),
    readSubscriptions: () => ref.read(subscriptionsListProvider),
  );
});

class ConnectionController extends StateNotifier<ConnectionUiState> {
  static const Duration _smartHealthInterval = Duration(seconds: 60);

  ConnectionController({
    required this.engine,
    required this.storage,
    required this.updater,
    required this.pingService,
    SmartSpeedService? smartSpeedService,
    required this.profilesNotifier,
    required this.subscriptionsNotifier,
    required List<ServerProfile> Function() readProfiles,
    required List<SubscriptionSource> Function() readSubscriptions,
    Duration periodicRefreshInterval = const Duration(hours: 6),
    Duration smartHealthInterval = _smartHealthInterval,
  })  : smartSpeedService =
            smartSpeedService ?? SmartSpeedService(pingService: pingService),
        _readProfiles = readProfiles,
        _readSubscriptions = readSubscriptions,
        _periodicRefreshInterval = periodicRefreshInterval,
        _activeSmartHealthInterval = smartHealthInterval,
        super(const ConnectionUiState()) {
    _subscription = engine.connectionPhases.listen((phase) {
      final previousPhase = state.phase;
      if (phase == ConnectionPhase.failed) {
        _isHotSwitching = false;
        final currentEngine = engine;
        final report = currentEngine is AndroidVpnEngineAdapter
            ? (currentEngine.lastDiagnosticReport ??
                DiagnosticErrorMapper.fromCodeOrError('ERR-CONN-GENERAL'))
            : currentEngine is WindowsVpnEngineAdapter
                ? (currentEngine.lastDiagnosticReport ??
                    DiagnosticErrorMapper.fromCodeOrError('ERR-CONN-GENERAL'))
                : DiagnosticErrorMapper.fromCodeOrError('ERR-CONN-GENERAL');
        state = state.copyWith(
          phase: phase,
          errorMessage: report.formattedDisplay,
          diagnosticCode: report.code,
        );
      } else if (phase == ConnectionPhase.connected) {
        state = state.copyWith(
          phase: phase,
          errorMessage: null,
          diagnosticCode: null,
        );
      } else {
        state = state.copyWith(phase: phase);
      }

      if (phase == ConnectionPhase.connected) {
        final keepTimer =
            previousPhase == ConnectionPhase.reconnecting || _isHotSwitching;
        _isHotSwitching = false;
        _consecutiveSmartHealthFailures = 0;
        _smartFailoverAttempts = 0;
        if (!keepTimer) {
          state = state.copyWith(
            uplinkBytesPerSec: 0,
            downlinkBytesPerSec: 0,
            uplinkTotalBytes: 0,
            downlinkTotalBytes: 0,
            trafficHistory: const <TrafficSample>[],
          );
        }
        if (state.isSmartMode && state.activeProfile != null) {
          _smartLockedProfileId = state.activeProfile!.id;
          state = state.copyWith(smartLockedProfileId: _smartLockedProfileId);
        }
        _startTimer(resetDuration: !keepTimer);
        if (!Platform.environment.containsKey('FLUTTER_TEST')) {
          unawaited(pingActiveProfile());
        }
      } else if (phase == ConnectionPhase.failed) {
        _stopTimer();
        state = state.copyWith(
          uplinkBytesPerSec: 0,
          downlinkBytesPerSec: 0,
        );
        if (state.isSmartMode &&
            state.activeProfile != null &&
            _smartFailoverAttempts < 2 &&
            !Platform.environment.containsKey('FLUTTER_TEST')) {
          _smartFailoverAttempts++;
          unawaited(_triggerSmartFailover(state.activeProfile!.id));
        }
      } else if (phase != ConnectionPhase.reconnecting && !_isHotSwitching) {
        _stopTimer();
        if (phase == ConnectionPhase.disconnected) {
          _smartLockedProfileId = null;
          _consecutiveSmartHealthFailures = 0;
          state = state.copyWith(
            smartLockedProfileId: null,
            uplinkBytesPerSec: 0,
            downlinkBytesPerSec: 0,
            uplinkTotalBytes: 0,
            downlinkTotalBytes: 0,
            trafficHistory: const <TrafficSample>[],
          );
        }
      }
    });

    final currentEngine = engine;
    if (currentEngine is AndroidVpnEngineAdapter) {
      _trafficSubscription = currentEngine.trafficStats.listen(_onTrafficStats);
      _quickTileSubscription =
          currentEngine.quickTileConnectRequests.listen((_) {
        _onQuickTileConnectRequested();
      });
    }

    _initPersistedState();
    _startPeriodicBackgroundUpdates(periodicRefreshInterval);
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      _lifecycleListener = AppLifecycleListener(
        onStateChange: (lifecycleState) {
          if (lifecycleState == AppLifecycleState.resumed) {
            if (mounted && state.isConnected) {
              _startTimer(resetDuration: false);
            }
            unawaited(_onAppResumed());
          } else {
            _stopTimer();
          }
        },
      );
    }
  }

  final ConnectionEngine engine;
  final SecureProfileStorage storage;
  final SubscriptionUpdater updater;
  final PingService pingService;
  final SmartSpeedService smartSpeedService;
  final ProfilesNotifier profilesNotifier;
  final SubscriptionsNotifier subscriptionsNotifier;
  final List<ServerProfile> Function() _readProfiles;
  final List<SubscriptionSource> Function() _readSubscriptions;

  StreamSubscription<ConnectionPhase>? _subscription;
  StreamSubscription<TrafficStatsSnapshot>? _trafficSubscription;
  StreamSubscription<void>? _quickTileSubscription;
  Timer? _timer;
  Timer? _smartHealthTimer;
  DateTime? _connectedSince;
  AppLifecycleListener? _lifecycleListener;
  bool _isHotSwitching = false;
  String? _smartLockedProfileId;
  int _consecutiveSmartHealthFailures = 0;
  int _smartFailoverAttempts = 0;
  bool _isCheckingSmartHealth = false;
  final Duration _periodicRefreshInterval;
  final Duration _activeSmartHealthInterval;

  /// Runs the 3-stage smart evaluation (TCP reachability -> parallel HTTPS
  /// tunnel check -> sequential Download+Upload benchmark) and syncs UI state.
  Future<ServerProfile?> _evaluateSmartBest(
    List<ServerProfile> candidates, {
    Map<String, int>? existingTcpPings,
    bool forceRefresh = false,
  }) async {
    if (!mounted || candidates.isEmpty) return null;
    state = state.copyWith(isBenchmarkingSpeed: true);
    try {
      final eval = await smartSpeedService.selectBestProfile(
        candidates,
        existingTcpPings: existingTcpPings,
        routingOptions: state.routingOptions,
        preferIpv6: state.routingOptions.enableIpv6,
        forceRefresh: forceRefresh,
        onSingleTcpPing: (profileId, ms) {
          if (!mounted) return;
          state = state.copyWith(
            profilePings: <String, int>{
              ...state.profilePings,
              profileId: ms,
            },
          );
        },
      );
      if (!mounted) return eval.bestProfile;
      final mergedPings = eval.tcpPings.isNotEmpty
          ? <String, int>{...state.profilePings, ...eval.tcpPings}
          : state.profilePings;
      state = state.copyWith(
        profilePings: mergedPings,
        serverBenchmarks: eval.benchmarks,
        isBenchmarkingSpeed: false,
      );
      return eval.bestProfile;
    } catch (_) {
      if (mounted) {
        state = state.copyWith(isBenchmarkingSpeed: false);
      }
      return null;
    }
  }

  Future<void> _initPersistedState() async {
    var routingOptions = await storage.loadRoutingOptions();
    if (!Platform.environment.containsKey('FLUTTER_TEST') &&
        routingOptions.region == RoutingRegion.auto) {
      routingOptions = routingOptions.copyWith(
        region: RegionDetector.detect(),
      );
      await storage.saveRoutingOptions(routingOptions);
    }
    final smartMode = await storage.loadSmartModeEnabled();
    final currentEngine = engine;
    if (currentEngine is AndroidVpnEngineAdapter) {
      currentEngine.updateRoutingOptions(routingOptions);
    } else if (currentEngine is WindowsVpnEngineAdapter) {
      currentEngine.updateRoutingOptions(routingOptions);
    }

    final allSavedProfiles = await storage.loadProfiles();
    final savedProfiles =
        allSavedProfiles.where(PingService.isConnectableServer).toList();
    final savedActiveId = await storage.loadActiveProfileId();

    ServerProfile? resolvedActive;
    if (savedActiveId != null && savedProfiles.isNotEmpty) {
      for (final p in savedProfiles) {
        if (p.id == savedActiveId && PingService.isConnectableServer(p)) {
          resolvedActive = p;
          break;
        }
      }
    }
    if (resolvedActive == null && savedProfiles.isNotEmpty) {
      resolvedActive = savedProfiles.first;
    }

    if (mounted) {
      state = state.copyWith(
        routingOptions: routingOptions,
        isSmartMode: smartMode,
        activeProfile: resolvedActive ?? state.activeProfile,
      );
      if (resolvedActive != null &&
          !Platform.environment.containsKey('FLUTTER_TEST')) {
        unawaited(pingActiveProfile());
      }
    }

    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      await syncWithNativeState();
    }

    await _maybeRefreshStaleSubscriptions();
  }

  Future<void> _maybeRefreshStaleSubscriptions() async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    final savedSubscriptions = await storage.loadSubscriptions();
    if (savedSubscriptions.isEmpty) return;
    final now = DateTime.now().toUtc();
    final hasStale = savedSubscriptions.any(
      (s) =>
          s.autoUpdate &&
          s.url.trim().isNotEmpty &&
          (s.lastUpdatedAt == null ||
              now.difference(s.lastUpdatedAt!) >= _periodicRefreshInterval),
    );
    if (!hasStale) return;
    await _refreshSubscriptions(savedSubscriptions);
  }

  void _startPeriodicBackgroundUpdates(Duration interval) {
    updater.startPeriodicRefresh(
      interval: interval,
      getSubscriptionUrls: () async {
        final subs = _readSubscriptions();
        return subs
            .where((s) => s.autoUpdate && s.url.trim().isNotEmpty)
            .map((s) => s.url)
            .toList();
      },
      onUpdateResult: (url, result) async {
        if (!mounted) return;
        final subs = _readSubscriptions();
        final source = subs.where((s) => s.url == url).firstOrNull;
        if (result.isSuccess && result.profiles.isNotEmpty) {
          if (source != null) {
            final annotated = _annotateProfiles(result.profiles, source.id);
            await profilesNotifier.replaceSubscriptionProfiles(
              source.id,
              annotated,
            );
            await subscriptionsNotifier.addOrUpdateSubscription(
              _buildUpdatedSubscription(source, result),
            );
            final currentActive = state.activeProfile;
            if (result.isStatusOnly &&
                currentActive != null &&
                currentActive.extraParams['subscriptionId']?.toString() ==
                    source.id) {
              if (state.isConnected || state.isConnecting) {
                await engine.disconnect();
              }
              await selectProfile(
                annotated.first,
                keepSmartMode: state.isSmartMode,
              );
            }
          } else {
            await profilesNotifier.addProfiles(result.profiles);
          }
          state = state.copyWith(
            lastSubscriptionStatus: result.isStatusOnly
                ? 'اشتراک در پس‌زمینه بررسی شد: اشتراک منقضی یا بدون سرور فعال است.'
                : 'اشتراک در پس‌زمینه به‌روزرسانی شد (${result.profiles.length} سرور).',
          );
        } else if (result.isOfflineError) {
          state = state.copyWith(
            lastSubscriptionStatus: result.errorMessage,
          );
        } else if (source != null && result.userInfo != null) {
          await subscriptionsNotifier.addOrUpdateSubscription(
            source.copyWith(userInfo: result.userInfo),
          );
        }
      },
    );
  }

  SubscriptionSource _buildUpdatedSubscription(
    SubscriptionSource source,
    SubscriptionUpdateResult result,
  ) {
    final cleanIncomingSub =
        SubscriptionSource.sanitizeSubscriberName(result.subscriberName);
    final cleanExistingSub =
        SubscriptionSource.sanitizeSubscriberName(source.subscriberName);
    final effectiveSub = cleanIncomingSub ?? cleanExistingSub;

    final currentName = source.name.trim();
    final isStaleAutoName = currentName.isEmpty ||
        currentName == 'اشتراک' ||
        currentName.toLowerCase().contains('base64:') ||
        currentName.contains('.') ||
        currentName.startsWith('sub_') ||
        RegExp(r'^اشتراک\s*\d+$').hasMatch(currentName);

    String resolvedName;
    if (effectiveSub != null &&
        (isStaleAutoName ||
            (cleanIncomingSub != null &&
                cleanIncomingSub != cleanExistingSub))) {
      resolvedName = SubscriptionSource.formatSubscriptionTitle(effectiveSub);
    } else if (currentName.toLowerCase().contains('base64:')) {
      resolvedName = source.displayUserName;
    } else {
      resolvedName = source.name;
    }

    return source.copyWith(
      lastUpdatedAt: DateTime.now().toUtc(),
      lastStatusMessage: result.isStatusOnly
          ? result.profiles.first.displayName
          : 'به‌روزرسانی موفق (${result.profiles.length} سرور)',
      userInfo: result.userInfo,
      subscriberName: effectiveSub,
      name: resolvedName,
    );
  }

  /// Measures the real TCP ping of the currently active profile and updates [ConnectionUiState.livePingMs].
  Future<int?> pingActiveProfile({int samples = 3}) async {
    final active = state.activeProfile;
    if (active == null) return null;
    final ms = await pingService.measurePingMs(
      active,
      samples: samples,
      preferIpv6: state.routingOptions.enableIpv6,
    );
    if (!mounted) return ms;

    final updatedMap = <String, int>{
      ...state.profilePings,
      active.id: ms,
    };
    final updatedHistory = ms > 0
        ? <int>[
            ...state.pingHistory.skip(
              state.pingHistory.length >= 16
                  ? state.pingHistory.length - 15
                  : 0,
            ),
            ms,
          ]
        : state.pingHistory;

    state = state.copyWith(
      livePingMs: ms,
      profilePings: updatedMap,
      pingHistory: updatedHistory,
    );
    return ms;
  }

  /// Measures real TCP latency for all saved profiles and updates [ConnectionUiState.profilePings].
  /// If [isSmartMode] is enabled, automatically selects (and hot-switches if connected) the fastest profile.
  Future<Map<String, int>> pingAllProfiles() async {
    if (state.isPingingAll) return state.profilePings;
    final profiles = _readProfiles();
    if (profiles.isEmpty) return const <String, int>{};

    state = state.copyWith(isPingingAll: true);
    try {
      final results = await pingService.measureAllPings(
        profiles,
        preferIpv6: state.routingOptions.enableIpv6,
        onSingleResult: (profileId, ms) {
          if (!mounted) return;
          final nextMap = <String, int>{
            ...state.profilePings,
            profileId: ms,
          };
          state = state.copyWith(
            profilePings: nextMap,
            livePingMs:
                state.activeProfile?.id == profileId ? ms : state.livePingMs,
          );
        },
      );

      if (!mounted) return results;

      final best = await _evaluateSmartBest(
        profiles,
        existingTcpPings: results,
        forceRefresh: true,
      );
      if (!mounted) return results;

      // In Smart Mode, only auto-select from pingAllProfiles when NOT already
      // connecting/connected and locked onto a working server.
      if (state.isSmartMode &&
          !state.isConnected &&
          !state.isConnecting &&
          _smartLockedProfileId == null) {
        if (best != null && best.id != state.activeProfile?.id) {
          await selectProfile(best, keepSmartMode: true);
        }
      }
      return results;
    } finally {
      if (mounted) {
        state = state.copyWith(isPingingAll: false);
      }
    }
  }

  /// Enables or disables Smart Auto-Select mode.
  /// When enabled, evaluates Stage 1-3 server speed/latency, picks the best
  /// Download+Upload server, and locks onto it if connected.
  Future<void> setSmartMode(bool enabled) async {
    if (!enabled) {
      _smartLockedProfileId = null;
      _consecutiveSmartHealthFailures = 0;
    }
    state = state.copyWith(
      isSmartMode: enabled,
      smartLockedProfileId: enabled ? _smartLockedProfileId : null,
    );
    await storage.saveSmartModeEnabled(enabled);

    if (enabled) {
      final profiles = _readProfiles();
      if (profiles.isEmpty) return;

      if (!Platform.environment.containsKey('FLUTTER_TEST') ||
          smartSpeedService.enableInFlutterTest ||
          state.profilePings.isNotEmpty) {
        final best = await _evaluateSmartBest(
          profiles,
          existingTcpPings:
              state.profilePings.isNotEmpty ? state.profilePings : null,
          forceRefresh: false,
        );
        if (!mounted) return;
        if (best != null) {
          if (state.isConnected) {
            _smartLockedProfileId = best.id;
            state = state.copyWith(smartLockedProfileId: _smartLockedProfileId);
          }
          await selectProfile(best, keepSmartMode: true);
        }
      }
    }
  }

  /// Manually triggers a background refresh of all saved subscription links.
  Future<SubscriptionUpdateResult> refreshSubscriptionsNow() async {
    final subs = _readSubscriptions();
    if (subs.isEmpty) {
      return const SubscriptionUpdateResult(
        isSuccess: false,
        errorMessage:
            'هنوز هیچ لینک اشتراک (HTTPS) برای به‌روزرسانی ثبت نشده است.',
      );
    }
    return _refreshSubscriptions(subs);
  }

  /// Deletes a subscription and all associated profiles and keys.
  Future<void> deleteSubscription(String subscriptionId) async {
    final active = state.activeProfile;
    final isActiveSub =
        active?.extraParams['subscriptionId']?.toString() == subscriptionId;

    await subscriptionsNotifier.removeSubscription(subscriptionId);
    await profilesNotifier.removeSubscriptionProfiles(subscriptionId);

    if (isActiveSub) {
      final remaining =
          _readProfiles().where(PingService.isConnectableServer).toList();
      await selectProfile(remaining.isNotEmpty ? remaining.first : null);
    }
  }

  /// Removes all manual / standalone profiles that do not belong to a subscription.
  Future<void> deleteManualProfiles() async {
    final subs = _readSubscriptions();
    final validSubIds = subs.map((s) => s.id).toSet();
    final active = state.activeProfile;
    final activeSubId = active?.extraParams['subscriptionId']?.toString();
    final isActiveManual =
        activeSubId == null || !validSubIds.contains(activeSubId);

    await profilesNotifier.removeManualProfiles(validSubIds);

    if (isActiveManual) {
      final remaining =
          _readProfiles().where(PingService.isConnectableServer).toList();
      await selectProfile(remaining.isNotEmpty ? remaining.first : null);
    }
  }

  List<ServerProfile> _annotateProfiles(
    List<ServerProfile> profiles,
    String subscriptionId,
  ) {
    return profiles
        .map(
          (profile) => profile.copyWith(
            extraParams: <String, dynamic>{
              ...profile.extraParams,
              'subscriptionId': subscriptionId,
            },
          ),
        )
        .toList();
  }

  Future<SubscriptionUpdateResult> _refreshSubscriptions(
    List<SubscriptionSource> subs,
  ) async {
    state = state.copyWith(
      isRefreshingSubscriptions: true,
      errorMessage: null,
    );

    SubscriptionUpdateResult? lastResult;
    var totalUpdated = 0;
    var realServerCount = 0;
    var statusOnlyCount = 0;

    try {
      for (final sub in subs) {
        final res = await updater.fetchAndValidate(sub.url);
        lastResult = res;
        if (res.isSuccess && res.profiles.isNotEmpty) {
          totalUpdated += res.profiles.length;
          if (res.isStatusOnly) {
            statusOnlyCount++;
          } else {
            realServerCount +=
                res.profiles.where(PingService.isConnectableServer).length;
          }
          final annotated = _annotateProfiles(res.profiles, sub.id);
          await profilesNotifier.replaceSubscriptionProfiles(
            sub.id,
            annotated,
          );
          await subscriptionsNotifier.addOrUpdateSubscription(
            _buildUpdatedSubscription(sub, res),
          );
          final currentActive = state.activeProfile;
          final activeBelongsToSub =
              currentActive?.extraParams['subscriptionId']?.toString() ==
                  sub.id;
          if (res.isStatusOnly && activeBelongsToSub) {
            if (state.isConnected || state.isConnecting) {
              await engine.disconnect();
            }
            await selectProfile(
              annotated.first,
              keepSmartMode: state.isSmartMode,
            );
          } else if (currentActive == null ||
              (!PingService.isConnectableServer(currentActive) &&
                  !res.isStatusOnly)) {
            final firstConnectable = annotated.firstWhere(
              PingService.isConnectableServer,
              orElse: () => annotated.first,
            );
            await selectProfile(
              firstConnectable,
              keepSmartMode: state.isSmartMode,
            );
          }
        } else {
          await subscriptionsNotifier.addOrUpdateSubscription(
            sub.copyWith(
              lastStatusMessage: res.errorMessage,
              userInfo: res.userInfo,
            ),
          );
        }
      }

      if (totalUpdated > 0) {
        final profiles = _readProfiles();
        final active = state.activeProfile;
        if (active != null &&
            profiles.isNotEmpty &&
            !profiles.any((p) => p.id == active.id)) {
          final replacement = profiles.firstWhere(
            PingService.isConnectableServer,
            orElse: () => profiles.first,
          );
          await selectProfile(
            replacement,
            keepSmartMode: state.isSmartMode,
          );
        }

        final onlyStatusUpdated = statusOnlyCount > 0 && realServerCount == 0;
        final msg = onlyStatusUpdated
            ? 'به‌روزرسانی انجام شد: اشتراک منقضی شده یا سرور فعالی ندارد.'
            : 'تعداد $realServerCount سرور از لینک اشتراک به‌روزرسانی شد.';
        state = state.copyWith(
          isRefreshingSubscriptions: false,
          lastSubscriptionStatus: msg,
        );
        if (!Platform.environment.containsKey('FLUTTER_TEST') &&
            realServerCount > 0) {
          unawaited(pingActiveProfile());
        }
        return SubscriptionUpdateResult(
          isSuccess: true,
          isStatusOnly: onlyStatusUpdated,
          profiles: profiles,
        );
      } else {
        final err = lastResult?.errorMessage ?? 'خطا در به‌روزرسانی اشتراک.';
        state = state.copyWith(
          isRefreshingSubscriptions: false,
          lastSubscriptionStatus: err,
        );
        return lastResult ??
            SubscriptionUpdateResult(
              isSuccess: false,
              errorMessage: err,
            );
      }
    } finally {
      if (mounted && state.isRefreshingSubscriptions) {
        state = state.copyWith(isRefreshingSubscriptions: false);
      }
    }
  }

  /// Selects [profile] as active. If the VPN is currently connected (`isConnected` or `isConnecting`),
  /// automatically hot-switches the active VPN tunnel to the new profile without disconnecting first.
  Future<void> selectProfile(
    ServerProfile? profile, {
    bool manualSelection = false,
    bool keepSmartMode = false,
  }) async {
    final previousId = state.activeProfile?.id;
    final nextSmart = manualSelection ? false : state.isSmartMode;
    if (manualSelection) {
      _smartLockedProfileId = null;
      _consecutiveSmartHealthFailures = 0;
    } else if (nextSmart && state.isConnected && profile != null) {
      _smartLockedProfileId = profile.id;
    }

    final cachedPing = profile != null ? state.profilePings[profile.id] : null;

    state = state.copyWith(
      activeProfile: profile,
      isSmartMode: nextSmart,
      livePingMs: cachedPing,
      smartLockedProfileId: nextSmart ? _smartLockedProfileId : null,
    );

    if (manualSelection) {
      await storage.saveSmartModeEnabled(false);
    }
    await storage.saveActiveProfileId(profile?.id);

    if (profile != null &&
        !Platform.environment.containsKey('FLUTTER_TEST') &&
        cachedPing == null) {
      unawaited(pingActiveProfile());
    }

    // Hot-switch active connection if user changes profile while already connected
    if (profile != null &&
        previousId != null &&
        previousId != profile.id &&
        (state.isConnected || state.isConnecting)) {
      _isHotSwitching = true;
      try {
        state = state.copyWith(errorMessage: null, diagnosticCode: null);
        await engine.connect(profile);
      } catch (e) {
        _isHotSwitching = false;
        final report = DiagnosticErrorMapper.fromCodeOrError(e);
        state = state.copyWith(
          errorMessage: report.formattedDisplay,
          diagnosticCode: report.code,
        );
      }
    }
  }

  Future<void> updateRoutingOptions(SingboxRoutingOptions options) async {
    final ipv6Changed = options.enableIpv6 != state.routingOptions.enableIpv6;
    if (ipv6Changed) {
      PingService.clearDnsCache();
    }
    final currentEngine = engine;
    if (currentEngine is AndroidVpnEngineAdapter) {
      currentEngine.updateRoutingOptions(options);
    } else if (currentEngine is WindowsVpnEngineAdapter) {
      currentEngine.updateRoutingOptions(options);
    }
    state = state.copyWith(routingOptions: options);
    await storage.saveRoutingOptions(options);

    // If currently connected, hot-apply the updated routing rules to the active tunnel
    final active = state.activeProfile;
    if (active != null && state.isConnected) {
      _isHotSwitching = true;
      try {
        await engine.connect(active);
        if (ipv6Changed) {
          unawaited(pingActiveProfile(samples: 1));
        }
      } catch (e) {
        _isHotSwitching = false;
        final report = DiagnosticErrorMapper.fromCodeOrError(e);
        state = state.copyWith(
          errorMessage: report.formattedDisplay,
          diagnosticCode: report.code,
        );
      }
    }
  }

  Future<RoutingRegion> detectAndApplyRegion() async {
    final region = RegionDetector.detect();
    final isGlobal = region == RoutingRegion.global;
    await updateRoutingOptions(
      state.routingOptions.copyWith(
        region: region,
        bypassIranDomains: !isGlobal,
        bypassLan: !isGlobal,
      ),
    );
    return region;
  }

  /// Opens the native platform VPN system settings (e.g. Always-on VPN / Kill Switch on Android).
  Future<bool> openSystemVpnSettings() async {
    final currentEngine = engine;
    if (currentEngine is AndroidVpnEngineAdapter) {
      return currentEngine.openVpnSettings();
    }
    return false;
  }

  /// Checks whether Android battery optimization is set to Unrestricted for this app.
  Future<bool> isIgnoringBatteryOptimizations() async {
    final currentEngine = engine;
    if (currentEngine is AndroidVpnEngineAdapter) {
      return currentEngine.isIgnoringBatteryOptimizations();
    }
    return true;
  }

  /// Inspects Android Battery Optimization, Background Restriction, and Data Saver status.
  Future<PowerAndBackgroundStatus> getPowerAndBackgroundStatus() async {
    final currentEngine = engine;
    if (currentEngine is AndroidVpnEngineAdapter) {
      return currentEngine.getPowerAndBackgroundStatus();
    }
    return const PowerAndBackgroundStatus(ignoringBatteryOptimizations: true);
  }

  /// Launches Android's system Battery Optimization settings page.
  Future<bool> openBatteryOptimizationSettings() async {
    final currentEngine = engine;
    if (currentEngine is AndroidVpnEngineAdapter) {
      return currentEngine.openBatteryOptimizationSettings();
    }
    return false;
  }

  /// Launches Android's App Info settings page (for MIUI/HyperOS & OneUI background settings).
  Future<bool> openAppDetailsSettings() async {
    final currentEngine = engine;
    if (currentEngine is AndroidVpnEngineAdapter) {
      return currentEngine.openAppDetailsSettings();
    }
    return false;
  }

  /// Launches Android's Unrestricted Data Usage screen (Data Saver whitelist).
  Future<bool> openDataSaverSettings() async {
    final currentEngine = engine;
    if (currentEngine is AndroidVpnEngineAdapter) {
      return currentEngine.openDataSaverSettings();
    }
    return false;
  }

  /// Restores routing, DNS, Smart Mode, and persisted preferences to defaults
  /// while keeping saved profiles and subscriptions intact.
  Future<void> resetAllSettings() async {
    PingService.clearDnsCache();
    smartSpeedService.clearCache();
    await storage.resetSettingsToDefaults();
    final defaultRegion = Platform.environment.containsKey('FLUTTER_TEST')
        ? RoutingRegion.auto
        : RegionDetector.detect();
    final defaultRouting = SingboxRoutingOptions(region: defaultRegion);
    _smartLockedProfileId = null;
    _consecutiveSmartHealthFailures = 0;
    state = state.copyWith(
      isSmartMode: false,
      smartLockedProfileId: null,
    );
    await storage.saveSmartModeEnabled(false);
    await updateRoutingOptions(defaultRouting);
  }

  /// Requests adding Speedll Connect's Quick Settings Tile to the system shade (Android 13+).
  Future<String> requestAddQuickSettingsTile() async {
    final currentEngine = engine;
    if (currentEngine is AndroidVpnEngineAdapter) {
      return currentEngine.requestAddQuickSettingsTile();
    }
    return 'unsupported';
  }

  void _onQuickTileConnectRequested() {
    if (!mounted ||
        state.isConnected ||
        state.isConnecting ||
        state.isDisconnecting) {
      return;
    }
    if (_readProfiles().isEmpty) return;
    unawaited(toggleConnection());
  }

  /// Selects a newly imported subscription or single profile and immediately
  /// initiates connection (or hot-switches the running tunnel onto it).
  Future<void> activateAndConnectImportedProfiles(
    List<ServerProfile> importedProfiles,
  ) async {
    if (importedProfiles.isEmpty) return;

    final connectable =
        importedProfiles.where(PingService.isConnectableServer).toList();
    final candidates = connectable.isNotEmpty ? connectable : importedProfiles;

    var target = candidates.first;
    if (state.isSmartMode &&
        candidates.length > 1 &&
        (!Platform.environment.containsKey('FLUTTER_TEST') ||
            smartSpeedService.enableInFlutterTest)) {
      final best = await _evaluateSmartBest(
        candidates,
        forceRefresh: true,
      );
      if (best != null) {
        target = best;
      }
    }

    if (!mounted) return;

    final previousId = state.activeProfile?.id;
    final wasActive = state.isConnected || state.isConnecting;

    if (state.isSmartMode) {
      _smartLockedProfileId = target.id;
    }

    if (wasActive && previousId != null && previousId != target.id) {
      await selectProfile(target, keepSmartMode: true);
      return;
    }

    final cachedPing = state.profilePings[target.id];
    state = state.copyWith(
      activeProfile: target,
      livePingMs: cachedPing,
      smartLockedProfileId: state.isSmartMode ? target.id : null,
      errorMessage: null,
      diagnosticCode: null,
    );
    await storage.saveActiveProfileId(target.id);

    if (!Platform.environment.containsKey('FLUTTER_TEST') &&
        cachedPing == null) {
      unawaited(pingActiveProfile());
    }

    _isHotSwitching = wasActive;
    try {
      await engine.connect(target);
    } catch (e) {
      _isHotSwitching = false;
      final report = DiagnosticErrorMapper.fromCodeOrError(e);
      state = state.copyWith(
        errorMessage: report.formattedDisplay,
        diagnosticCode: report.code,
      );
    }
  }

  /// Appends [next] while keeping early session anchor timestamps intact so the
  /// statistics chart spans the full multi-hour connected session duration.
  static List<TrafficSample> compactTrafficHistory(
    List<TrafficSample> current,
    TrafficSample next, {
    int maxSamples = 60,
  }) {
    final updated = <TrafficSample>[...current, next];
    if (updated.length <= maxSamples) return updated;

    final compacted = <TrafficSample>[updated.first];
    for (var i = 1; i + 1 < updated.length; i += 2) {
      final a = updated[i];
      final b = updated[i + 1];
      compacted.add(
        TrafficSample(
          elapsed: b.elapsed,
          uplinkBps: a.uplinkBps > b.uplinkBps ? a.uplinkBps : b.uplinkBps,
          downlinkBps:
              a.downlinkBps > b.downlinkBps ? a.downlinkBps : b.downlinkBps,
        ),
      );
    }
    if ((updated.length - 1).isOdd) {
      compacted.add(updated.last);
    }
    return compacted;
  }

  void _onTrafficStats(TrafficStatsSnapshot stats) {
    if (!mounted || (!state.isConnected && !state.isConnecting)) return;
    final since = _connectedSince;
    final elapsed = since != null
        ? DateTime.now().difference(since)
        : state.connectedDuration;
    final sample = TrafficSample(
      elapsed: elapsed.isNegative ? Duration.zero : elapsed,
      uplinkBps: stats.uplinkBps,
      downlinkBps: stats.downlinkBps,
    );
    state = state.copyWith(
      uplinkBytesPerSec: stats.uplinkBps,
      downlinkBytesPerSec: stats.downlinkBps,
      uplinkTotalBytes: stats.uplinkTotalBytes,
      downlinkTotalBytes: stats.downlinkTotalBytes,
      trafficHistory: compactTrafficHistory(state.trafficHistory, sample),
    );
  }

  void _startTimer({bool resetDuration = true}) {
    _timer?.cancel();
    if (resetDuration || _connectedSince == null) {
      _connectedSince = DateTime.now();
      state = state.copyWith(connectedDuration: Duration.zero);
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final since = _connectedSince;
      if (since == null) return;
      state = state.copyWith(
        connectedDuration: DateTime.now().difference(since),
      );
    });
    _startSmartHealthMonitor();
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
    _smartHealthTimer?.cancel();
    _smartHealthTimer = null;
  }

  void _startSmartHealthMonitor() {
    _smartHealthTimer?.cancel();
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    _smartHealthTimer = Timer.periodic(_activeSmartHealthInterval, (_) {
      unawaited(checkSmartConnectionHealth());
    });
  }

  Future<void> _onAppResumed() async {
    PingService.clearDnsCache();
    await syncWithNativeState();
  }

  /// Synchronizes Dart connection phase and uptime with native Android VPN state
  /// so an Activity restart or lifecycle resume never drifts out of sync.
  Future<void> syncWithNativeState() async {
    final currentEngine = engine;
    if (currentEngine is! AndroidVpnEngineAdapter || !mounted) return;
    final nativeState = await currentEngine.getNativeTunnelState();
    if (!mounted) return;

    if (state.phase == ConnectionPhase.connected && !nativeState.isRunning) {
      _stopTimer();
      _connectedSince = null;
      _smartLockedProfileId = null;
      _consecutiveSmartHealthFailures = 0;
      state = state.copyWith(
        phase: ConnectionPhase.disconnected,
        connectedDuration: Duration.zero,
        smartLockedProfileId: null,
        uplinkBytesPerSec: 0,
        downlinkBytesPerSec: 0,
        uplinkTotalBytes: 0,
        downlinkTotalBytes: 0,
        trafficHistory: const <TrafficSample>[],
      );
      return;
    }

    if (nativeState.isRunning &&
        (state.phase == ConnectionPhase.disconnected ||
            state.phase == ConnectionPhase.connected)) {
      final nativeElapsed = Duration(seconds: nativeState.connectedSeconds);
      final shouldBackdateStart = nativeState.connectedSeconds > 0 &&
          (_connectedSince == null ||
              DateTime.now().difference(_connectedSince!).inSeconds + 2 <
                  nativeState.connectedSeconds);
      if (shouldBackdateStart) {
        _connectedSince = DateTime.now().subtract(nativeElapsed);
      }
      if (state.phase != ConnectionPhase.connected || shouldBackdateStart) {
        state = state.copyWith(
          phase: ConnectionPhase.connected,
          connectedDuration:
              shouldBackdateStart ? nativeElapsed : state.connectedDuration,
          errorMessage: null,
          diagnosticCode: null,
        );
        _startTimer(resetDuration: false);
      }
    }
  }

  /// Checks active server health in Smart Mode; if the locked server fails or
  /// experiences extreme latency (>1800ms) for 2 consecutive checks, tries
  /// flushing stale sockets once before failing over to another server.
  Future<void> checkSmartConnectionHealth() async {
    if (!mounted ||
        _isCheckingSmartHealth ||
        !state.isConnected ||
        !state.isSmartMode ||
        _isHotSwitching ||
        state.isPingingAll) {
      return;
    }
    final active = state.activeProfile;
    if (active == null) return;

    _isCheckingSmartHealth = true;
    try {
      final ms = await pingActiveProfile(samples: 1);
      if (!mounted || !state.isConnected || !state.isSmartMode) return;

      final isUnhealthy = ms == null || ms <= 0 || ms > 1800;
      if (isUnhealthy) {
        _consecutiveSmartHealthFailures++;
        if (_consecutiveSmartHealthFailures == 1) {
          final currentEngine = engine;
          if (currentEngine is AndroidVpnEngineAdapter) {
            await currentEngine.resetNetwork();
          } else {
            PingService.clearDnsCache();
          }
        } else if (_consecutiveSmartHealthFailures >= 2) {
          _consecutiveSmartHealthFailures = 0;
          await _triggerSmartFailover(active.id);
        }
      } else {
        _consecutiveSmartHealthFailures = 0;
      }
    } finally {
      _isCheckingSmartHealth = false;
    }
  }

  Future<void> _triggerSmartFailover(String unhealthyProfileId) async {
    if (!mounted || !state.isSmartMode) return;
    final profiles = _readProfiles();
    if (profiles.length <= 1) return;

    final candidates =
        profiles.where((p) => p.id != unhealthyProfileId).toList();
    if (candidates.isEmpty) return;

    final best = await _evaluateSmartBest(
      candidates,
      forceRefresh: true,
    );
    if (!mounted || !state.isSmartMode) return;

    final tcpPing = best != null ? (state.profilePings[best.id] ?? -1) : -1;
    final bench = best != null ? state.serverBenchmarks[best.id] : null;
    final isUsable = bench?.reachable == true || tcpPing > 0;
    if (best != null && best.id != unhealthyProfileId && isUsable) {
      _smartLockedProfileId = best.id;
      state = state.copyWith(
        smartLockedProfileId: _smartLockedProfileId,
        lastSubscriptionStatus:
            'اتصال هوشمند به سرور پایدارتر (${best.displayName}) جابه‌جا شد.',
      );
      await selectProfile(best, keepSmartMode: true);
    }
  }

  Future<void> toggleConnection() async {
    if (state.isDisconnecting) return;
    if (state.isConnected || state.isConnecting) {
      _smartLockedProfileId = null;
      _consecutiveSmartHealthFailures = 0;
      state = state.copyWith(smartLockedProfileId: null);
      await engine.disconnect();
    } else {
      var profile = state.activeProfile;
      final profiles = _readProfiles();

      if (state.isSmartMode && profiles.isNotEmpty) {
        state = state.copyWith(
          phase: ConnectionPhase.preparing,
          isPingingAll: true,
          errorMessage: null,
          diagnosticCode: null,
        );
        ServerProfile? best;
        try {
          final existingPings =
              Platform.environment.containsKey('FLUTTER_TEST') &&
                      state.profilePings.isNotEmpty
                  ? state.profilePings
                  : null;
          best = await _evaluateSmartBest(
            profiles,
            existingTcpPings: existingPings,
            forceRefresh: false,
          );
        } finally {
          if (mounted) {
            state = state.copyWith(isPingingAll: false);
          }
        }
        if (best != null) {
          profile = best;
          _smartLockedProfileId = best.id;
          final livePing = state.profilePings[best.id] ??
              state.serverBenchmarks[best.id]?.ttfbMs;
          state = state.copyWith(
            activeProfile: best,
            smartLockedProfileId: best.id,
            livePingMs: livePing,
          );
          await storage.saveActiveProfileId(best.id);
        }
      } else if (profile != null &&
          !PingService.isConnectableServer(profile) &&
          profiles.isNotEmpty) {
        final activeSubId = profile.extraParams['subscriptionId']?.toString();
        final scopedProfiles = activeSubId != null
            ? profiles
                .where(
                  (p) =>
                      p.extraParams['subscriptionId']?.toString() ==
                      activeSubId,
                )
                .toList()
            : profiles;
        final best =
            pingService.pickBestProfile(scopedProfiles, state.profilePings);
        if (best != null) {
          profile = best;
          state = state.copyWith(activeProfile: best);
          await storage.saveActiveProfileId(best.id);
        }
      }

      if (profile == null) {
        state = state.copyWith(
          phase: ConnectionPhase.disconnected,
          errorMessage: 'لطفاً ابتدا یک سرور را انتخاب یا اضافه کنید.',
          diagnosticCode: null,
        );
        return;
      }
      if (!PingService.isConnectableServer(profile)) {
        final isExpired = SafeProxyUri.isExpiredStatusText(profile.displayName);
        state = state.copyWith(
          phase: ConnectionPhase.failed,
          errorMessage: isExpired
              ? 'اشتراک شما به پایان رسیده است. لطفاً اشتراک را تمدید و به‌روزرسانی کنید.'
              : 'این ردیف فقط اطلاعات وضعیت اشتراک است و قابل اتصال نیست.',
          diagnosticCode: null,
        );
        return;
      }
      try {
        state = state.copyWith(errorMessage: null, diagnosticCode: null);
        await engine.connect(profile);
      } catch (e) {
        final report = DiagnosticErrorMapper.fromCodeOrError(e);
        state = state.copyWith(
          errorMessage: report.formattedDisplay,
          diagnosticCode: report.code,
        );
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _smartHealthTimer?.cancel();
    _lifecycleListener?.dispose();
    _subscription?.cancel();
    _trafficSubscription?.cancel();
    _quickTileSubscription?.cancel();
    updater.stopPeriodicRefresh();
    super.dispose();
  }
}
