import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:speedll_subscription/speedll_subscription.dart';

import 'ping_service.dart';

/// Callback matching [AndroidVpnEngineAdapter.benchmarkCandidates].
typedef NativeCandidateBenchmarker = Future<List<Map<String, dynamic>>> Function(
  String configJson,
  List<String> candidateIds, {
  int maxFinalists,
});

/// Real-tunnel throughput & latency measurement for a single server profile.
class ServerSpeedBenchmark {
  const ServerSpeedBenchmark({
    required this.profileId,
    required this.reachable,
    this.ttfbMs = -1,
    this.jitterMs = -1,
    this.downloadMbps = -1.0,
    this.uploadMbps = -1.0,
    this.downloadBytes = 0,
    this.uploadBytes = 0,
    required this.score,
    required this.measuredAt,
  });

  factory ServerSpeedBenchmark.fromMap(
    Map<dynamic, dynamic> raw, {
    DateTime? measuredAt,
  }) {
    final profileId = (raw['profileId'] ?? '').toString();
    final reachable = raw['reachable'] == true;
    final ttfbMs = _asInt(raw['ttfbMs'], fallback: -1);
    final jitterMs = _asInt(raw['jitterMs'], fallback: -1);
    final downloadMbps = _asDouble(raw['downloadMbps'], fallback: -1.0);
    final uploadMbps = _asDouble(raw['uploadMbps'], fallback: -1.0);
    final downloadBytes = _asInt(raw['downloadBytes'], fallback: 0);
    final uploadBytes = _asInt(raw['uploadBytes'], fallback: 0);

    return ServerSpeedBenchmark(
      profileId: profileId,
      reachable: reachable,
      ttfbMs: ttfbMs,
      jitterMs: jitterMs,
      downloadMbps: downloadMbps,
      uploadMbps: uploadMbps,
      downloadBytes: downloadBytes,
      uploadBytes: uploadBytes,
      score: computeScore(
        reachable: reachable,
        ttfbMs: ttfbMs,
        jitterMs: jitterMs,
        downloadMbps: downloadMbps,
        uploadMbps: uploadMbps,
      ),
      measuredAt: measuredAt ?? DateTime.now(),
    );
  }

  final String profileId;
  final bool reachable;
  final int ttfbMs;
  final int jitterMs;
  final double downloadMbps;
  final double uploadMbps;
  final int downloadBytes;
  final int uploadBytes;
  final double score;
  final DateTime measuredAt;

  bool get hasThroughput => downloadMbps > 0 && uploadMbps > 0;

  bool isFresh({Duration maxAge = const Duration(minutes: 4)}) {
    return DateTime.now().difference(measuredAt) <= maxAge;
  }

  /// Balanced Instagram/streaming suitability score (`0..100`, or `-1` if dead).
  ///
  /// Weights real tunnel Download throughput (50%), Upload throughput (30%),
  /// and TLS/HTTP TTFB + Jitter smoothness (20%). Unreachable nodes are always
  /// disqualified (`-1.0`) regardless of raw TCP ping.
  static double computeScore({
    required bool reachable,
    required int ttfbMs,
    required int jitterMs,
    required double downloadMbps,
    required double uploadMbps,
  }) {
    if (!reachable || ttfbMs <= 0) return -1.0;

    final clampedTtfb = ttfbMs.clamp(60, 1800).toDouble();
    final ttfbNorm = (1800.0 - clampedTtfb) / (1800.0 - 60.0);
    final clampedJitter = (jitterMs < 0 ? 0 : jitterMs).clamp(0, 600).toDouble();
    final jitterNorm = (600.0 - clampedJitter) / 600.0;

    // Stage 2 verified only (did not enter or finish Stage 3 throughput):
    // give a modest score (< 20) so any Stage 3 server with real speed wins,
    // while verified tunnels still beat dead nodes.
    if (downloadMbps <= 0 && uploadMbps <= 0) {
      return 5.0 + 10.0 * ttfbNorm + 3.0 * jitterNorm;
    }

    // Logarithmic saturation prevents a single burst from completely ignoring
    // balanced upload + responsiveness, while heavily rewarding high real Mbps.
    final safeDl = downloadMbps > 0 ? downloadMbps.clamp(0.0, 60.0) : 0.0;
    final dlScore = 50.0 *
        (math.log(1.0 + safeDl) / math.log(1.0 + 30.0)).clamp(0.0, 1.0);

    final safeUl = uploadMbps > 0 ? uploadMbps.clamp(0.0, 30.0) : 0.0;
    final ulScore = 30.0 *
        (math.log(1.0 + safeUl) / math.log(1.0 + 15.0)).clamp(0.0, 1.0);

    final responsivenessScore = 14.0 * ttfbNorm + 6.0 * jitterNorm;
    return dlScore + ulScore + responsivenessScore;
  }

  static int _asInt(dynamic value, {required int fallback}) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  static double _asDouble(dynamic value, {required double fallback}) {
    if (value is double) return value;
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? fallback;
  }
}

class SmartEvaluationResult {
  const SmartEvaluationResult({
    required this.bestProfile,
    required this.tcpPings,
    required this.benchmarks,
    required this.usedRealThroughput,
  });

  final ServerProfile? bestProfile;
  final Map<String, int> tcpPings;
  final Map<String, ServerSpeedBenchmark> benchmarks;
  final bool usedRealThroughput;
}

/// Three-stage intelligent server selector:
/// 1. Fast TCP reachability scan ([PingService]).
/// 2. Parallel HTTPS-over-tunnel verification + TTFB/jitter check (`SmartSpeedProbe`).
/// 3. Sequential uncontended Download + Upload benchmark on top finalists.
class SmartSpeedService {
  SmartSpeedService({
    required this.pingService,
    SingboxConverter? converter,
    NativeCandidateBenchmarker? nativeBenchmarker,
    this.enableInFlutterTest = false,
  })  : _converter = converter ?? const SingboxConverter(),
        _nativeBenchmarker = nativeBenchmarker;

  final PingService pingService;
  final SingboxConverter _converter;
  final NativeCandidateBenchmarker? _nativeBenchmarker;
  final bool enableInFlutterTest;

  final Map<String, ServerSpeedBenchmark> _cache =
      <String, ServerSpeedBenchmark>{};

  Map<String, ServerSpeedBenchmark> get cachedBenchmarks =>
      Map<String, ServerSpeedBenchmark>.unmodifiable(_cache);

  void clearCache() {
    _cache.clear();
  }

  /// Evaluates [profiles] and picks the fastest usable server for real traffic.
  ///
  /// When [forceRefresh] is false and cached Stage-3 throughput results exist
  /// for reachable candidates within [cacheMaxAge], returns immediately without
  /// re-running the native throughput benchmark.
  Future<SmartEvaluationResult> selectBestProfile(
    List<ServerProfile> profiles, {
    Map<String, int>? existingTcpPings,
    SingboxRoutingOptions routingOptions = const SingboxRoutingOptions(),
    bool preferIpv6 = true,
    bool forceRefresh = false,
    Duration cacheMaxAge = const Duration(minutes: 4),
    int maxStage1Candidates = 10,
    int maxStage3Finalists = 5,
    void Function(String profileId, int ms)? onSingleTcpPing,
  }) async {
    final connectable = profiles
        .where(PingService.isConnectableServer)
        .toList();
    if (connectable.isEmpty) {
      return const SmartEvaluationResult(
        bestProfile: null,
        tcpPings: <String, int>{},
        benchmarks: <String, ServerSpeedBenchmark>{},
        usedRealThroughput: false,
      );
    }

    // Reuse fresh cached real benchmarks when allowed.
    if (!forceRefresh) {
      final freshMap = <String, ServerSpeedBenchmark>{};
      for (final p in connectable) {
        final cached = _cache[p.id];
        if (cached != null &&
            cached.reachable &&
            cached.isFresh(maxAge: cacheMaxAge)) {
          freshMap[p.id] = cached;
        }
      }
      final cachedThroughputCount =
          freshMap.values.where((b) => b.hasThroughput).length;
      if (cachedThroughputCount > 0) {
        final bestCached = pickBestFromBenchmarks(connectable, freshMap);
        if (bestCached != null) {
          return SmartEvaluationResult(
            bestProfile: bestCached,
            tcpPings: existingTcpPings ?? const <String, int>{},
            benchmarks: Map<String, ServerSpeedBenchmark>.from(_cache),
            usedRealThroughput: true,
          );
        }
      }
    }

    // Stage 1: Fast TCP reachability scan (unless fresh pings already passed).
    Map<String, int> tcpPings;
    if (existingTcpPings != null &&
        !forceRefresh &&
        connectable.every((p) => existingTcpPings.containsKey(p.id))) {
      tcpPings = Map<String, int>.from(existingTcpPings);
    } else {
      tcpPings = await pingService.measureBatchParallel(
        connectable,
        samplesPerProfile: 2,
        preferIpv6: preferIpv6,
        onSingleResult: onSingleTcpPing,
      );
    }

    final stage1Candidates = _selectStage1Candidates(
      connectable,
      tcpPings,
      limit: maxStage1Candidates,
    );

    final benchmarker = _nativeBenchmarker;
    final allowNative = benchmarker != null &&
        (!Platform.environment.containsKey('FLUTTER_TEST') ||
            enableInFlutterTest);

    if (allowNative && stage1Candidates.isNotEmpty) {
      try {
        final placeholderPorts =
            List<int>.generate(stage1Candidates.length, (i) => 24500 + i);
        final probeConfig = _converter.buildSmartProbeConfig(
          stage1Candidates,
          placeholderPorts,
          routingOptions: routingOptions,
        );
        final rawResults = await benchmarker(
          jsonEncode(probeConfig),
          stage1Candidates.map((p) => p.id).toList(),
          maxFinalists: math.min(maxStage3Finalists, stage1Candidates.length),
        );

        final now = DateTime.now();
        final roundBenchmarks = <String, ServerSpeedBenchmark>{};
        for (final item in rawResults) {
          final parsed = ServerSpeedBenchmark.fromMap(item, measuredAt: now);
          if (parsed.profileId.isEmpty) continue;
          roundBenchmarks[parsed.profileId] = parsed;
          _cache[parsed.profileId] = parsed;
        }

        final bestReal = pickBestFromBenchmarks(
          stage1Candidates,
          roundBenchmarks,
        );
        if (bestReal != null) {
          return SmartEvaluationResult(
            bestProfile: bestReal,
            tcpPings: tcpPings,
            benchmarks: Map<String, ServerSpeedBenchmark>.from(_cache),
            usedRealThroughput:
                roundBenchmarks[bestReal.id]?.hasThroughput ?? false,
          );
        }
      } catch (_) {
        // Fall back gracefully to TCP ping selection if native probe errors.
      }
    }

    final fallbackBest = pingService.pickBestProfile(connectable, tcpPings);
    return SmartEvaluationResult(
      bestProfile: fallbackBest ?? connectable.first,
      tcpPings: tcpPings,
      benchmarks: Map<String, ServerSpeedBenchmark>.from(_cache),
      usedRealThroughput: false,
    );
  }

  static ServerProfile? pickBestFromBenchmarks(
    List<ServerProfile> profiles,
    Map<String, ServerSpeedBenchmark> benchmarks,
  ) {
    ServerProfile? winner;
    var bestScore = -1.0;

    for (final profile in profiles) {
      if (!PingService.isConnectableServer(profile)) continue;
      final bench = benchmarks[profile.id];
      if (bench == null || !bench.reachable || bench.score <= 0) continue;
      if (bench.score > bestScore) {
        bestScore = bench.score;
        winner = profile;
      }
    }
    return winner;
  }

  static List<ServerProfile> _selectStage1Candidates(
    List<ServerProfile> connectable,
    Map<String, int> tcpPings, {
    required int limit,
  }) {
    final reachable = <ServerProfile>[];
    final unreachable = <ServerProfile>[];
    for (final profile in connectable) {
      final ms = tcpPings[profile.id] ?? -1;
      if (ms > 0) {
        reachable.add(profile);
      } else {
        unreachable.add(profile);
      }
    }
    reachable.sort(
      (a, b) => (tcpPings[a.id] ?? 99999).compareTo(tcpPings[b.id] ?? 99999),
    );
    if (reachable.isNotEmpty) {
      return reachable.take(limit).toList();
    }
    // If local ISP drops raw TCP probes (or all returned -1), still let top 5
    // candidates go through real tunnel verification rather than giving up.
    return unreachable.take(math.min(limit, 5)).toList();
  }
}
