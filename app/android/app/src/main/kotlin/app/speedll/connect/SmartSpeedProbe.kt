package app.speedll.connect

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Build
import android.util.Log
import io.nekohasekai.libbox.BridgeOptions
import io.nekohasekai.libbox.BridgeSession
import io.nekohasekai.libbox.CommandServer
import io.nekohasekai.libbox.CommandServerHandler
import io.nekohasekai.libbox.ConnectionOwner
import io.nekohasekai.libbox.InterfaceUpdateListener
import io.nekohasekai.libbox.Libbox
import io.nekohasekai.libbox.LocalDNSTransport
import io.nekohasekai.libbox.NeighborUpdateListener
import io.nekohasekai.libbox.NetworkInterface as LibboxNetworkInterface
import io.nekohasekai.libbox.NetworkInterfaceIterator
import io.nekohasekai.libbox.Notification as LibboxNotification
import io.nekohasekai.libbox.OverrideOptions
import io.nekohasekai.libbox.PlatformInterface
import io.nekohasekai.libbox.PlatformUser
import io.nekohasekai.libbox.ShellSession
import io.nekohasekai.libbox.StringIterator
import io.nekohasekai.libbox.SystemProxyStatus
import io.nekohasekai.libbox.TunOptions
import io.nekohasekai.libbox.WIFIState
import org.json.JSONArray
import org.json.JSONObject
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.NetworkInterface
import java.net.Proxy
import java.net.ServerSocket
import java.net.URL
import java.util.Collections
import java.util.concurrent.Callable
import java.util.concurrent.Executors
import java.util.concurrent.Future
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import javax.net.ssl.SSLException
import kotlin.math.abs

/**
 * Benchmarks candidate proxy profiles through an ephemeral non-TUN libbox
 * [CommandServer] instance without disturbing any active [LibboxVpnService]
 * session or touching its IPC socket (`CommandServer.start()` is never called).
 */
object SmartSpeedProbe {
    private const val TAG = "SpeedllSmartProbe"

    private const val STAGE2_CONNECT_TIMEOUT_MS = 3200
    private const val STAGE2_READ_TIMEOUT_MS = 3200
    private const val DOWNLOAD_TARGET_BYTES = 524_288 // 512 KB
    private const val DOWNLOAD_SOFT_DEADLINE_MS = 1800L
    private const val DOWNLOAD_TIMEOUT_MS = 3200
    private const val UPLOAD_LARGE_BYTES = 262_144 // 256 KB
    private const val UPLOAD_SMALL_BYTES = 131_072 // 128 KB
    private const val UPLOAD_TIMEOUT_MS = 3500

    private val probeLock = Any()
    private val canceled = AtomicBoolean(false)

    @Volatile
    private var activeServer: CommandServer? = null

    data class BenchmarkResult(
        val profileId: String,
        val reachable: Boolean,
        val ttfbMs: Int = -1,
        val jitterMs: Int = -1,
        val downloadMbps: Double = -1.0,
        val uploadMbps: Double = -1.0,
        val downloadBytes: Int = 0,
        val uploadBytes: Int = 0,
        val error: String? = null,
    ) {
        fun toMap(): Map<String, Any?> = mapOf(
            "profileId" to profileId,
            "reachable" to reachable,
            "ttfbMs" to ttfbMs,
            "jitterMs" to jitterMs,
            "downloadMbps" to downloadMbps,
            "uploadMbps" to uploadMbps,
            "downloadBytes" to downloadBytes,
            "uploadBytes" to uploadBytes,
            "error" to error,
        )
    }

    fun cancelActiveProbe() {
        canceled.set(true)
        val server = activeServer
        if (server != null) {
            try {
                server.closeService()
            } catch (_: Throwable) {
            }
            try {
                server.close()
            } catch (_: Throwable) {
            }
        }
    }

    fun benchmarkCandidates(
        context: Context,
        configJson: String,
        candidateIds: List<String>,
        maxFinalists: Int = 5,
    ): List<Map<String, Any?>> {
        if (candidateIds.isEmpty()) return emptyList()
        cancelActiveProbe()

        synchronized(probeLock) {
            canceled.set(false)
            LibboxRuntime.ensureSetup(context.applicationContext)

            val prepared = prepareValidConfig(configJson, candidateIds)
            if (prepared.ports.isEmpty() || canceled.get()) {
                return candidateIds.map {
                    BenchmarkResult(profileId = it, reachable = false, error = "Invalid probe config").toMap()
                }
            }

            val resultByIndex = HashMap<Int, BenchmarkResult>(candidateIds.size)
            for (idx in candidateIds.indices) {
                if (!prepared.validIndices.contains(idx)) {
                    resultByIndex[idx] = BenchmarkResult(
                        profileId = candidateIds[idx],
                        reachable = false,
                        error = "Invalid profile configuration",
                    )
                }
            }

            var probeServer: CommandServer? = null
            val stage2Pool = Executors.newFixedThreadPool(
                minOf(prepared.validIndices.size, 8).coerceAtLeast(1),
            )

            try {
                val handler = ProbeCommandServerHandler()
                val platform = ProbePlatformInterface(context.applicationContext)
                probeServer = CommandServer(handler, platform)
                activeServer = probeServer

                // Start BoxService cleanly without binding command.sock (start() is NOT called).
                probeServer.startOrReloadService(prepared.patchedConfigJson, OverrideOptions())

                // Allow mixed inbounds a brief moment to bind 127.0.0.1 sockets.
                Thread.sleep(140)
                if (canceled.get()) {
                    return candidateIds.map { BenchmarkResult(profileId = it, reachable = false).toMap() }
                }

                // Stage 2: Parallel HTTPS-over-tunnel verification + TTFB & Jitter
                val futures = ArrayList<Pair<Int, Future<BenchmarkResult>>>(prepared.validIndices.size)
                for ((boundPos, origIdx) in prepared.validIndices.withIndex()) {
                    val port = prepared.ports[boundPos]
                    val profileId = candidateIds[origIdx]
                    val future = stage2Pool.submit(
                        Callable {
                            measureStage2HttpReachability(profileId, port)
                        },
                    )
                    futures.add(origIdx to future)
                }

                val verified = ArrayList<Pair<Int, BenchmarkResult>>()
                for ((origIdx, future) in futures) {
                    val stage2 = try {
                        future.get(8500, TimeUnit.MILLISECONDS)
                    } catch (e: Throwable) {
                        BenchmarkResult(
                            profileId = candidateIds[origIdx],
                            reachable = false,
                            error = e.message ?: "Stage 2 timeout",
                        )
                    }
                    resultByIndex[origIdx] = stage2
                    if (stage2.reachable) {
                        verified.add(origIdx to stage2)
                    }
                }

                if (canceled.get() || verified.isEmpty()) {
                    return buildOrderedResults(candidateIds, resultByIndex)
                }

                // Stage 3: Uncontended sequential Download + Upload benchmark on top finalists
                val finalistCount = maxFinalists.coerceIn(1, verified.size)
                val finalists = verified
                    .sortedBy { it.second.ttfbMs }
                    .take(finalistCount)

                // Map original candidate index -> bound local port index
                val portByOrigIndex = HashMap<Int, Int>(prepared.validIndices.size)
                prepared.validIndices.forEachIndexed { boundPos, origIdx ->
                    portByOrigIndex[origIdx] = prepared.ports[boundPos]
                }

                for ((origIdx, stage2) in finalists) {
                    if (canceled.get()) break
                    val port = portByOrigIndex[origIdx] ?: continue
                    val fullResult = measureStage3Throughput(stage2, port)
                    resultByIndex[origIdx] = fullResult
                }
            } catch (e: Throwable) {
                Log.w(TAG, "SmartSpeedProbe execution failed: ${e.message}")
            } finally {
                stage2Pool.shutdownNow()
                if (probeServer != null) {
                    try {
                        probeServer.closeService()
                    } catch (_: Throwable) {
                    }
                    try {
                        probeServer.close()
                    } catch (_: Throwable) {
                    }
                }
                if (activeServer === probeServer) {
                    activeServer = null
                }
            }

            return buildOrderedResults(candidateIds, resultByIndex)
        }
    }

    private fun buildOrderedResults(
        candidateIds: List<String>,
        resultByIndex: Map<Int, BenchmarkResult>,
    ): List<Map<String, Any?>> {
        return candidateIds.indices.map { idx ->
            (resultByIndex[idx] ?: BenchmarkResult(profileId = candidateIds[idx], reachable = false)).toMap()
        }
    }

    private data class PreparedProbeConfig(
        val patchedConfigJson: String,
        val validIndices: List<Int>,
        val ports: IntArray,
    )

    private fun prepareValidConfig(
        rawConfigJson: String,
        candidateIds: List<String>,
    ): PreparedProbeConfig {
        val root = JSONObject(rawConfigJson)
        val rawInbounds = root.optJSONArray("inbounds") ?: JSONArray()
        val count = minOf(rawInbounds.length(), candidateIds.size)
        if (count == 0) {
            return PreparedProbeConfig(rawConfigJson, emptyList(), IntArray(0))
        }

        val initialPorts = allocateFreePorts(count)
        for (i in 0 until count) {
            rawInbounds.getJSONObject(i).put("listen_port", initialPorts[i])
        }
        val initialJson = root.toString()
        try {
            Libbox.checkConfig(initialJson)
            return PreparedProbeConfig(
                patchedConfigJson = initialJson,
                validIndices = (0 until count).toList(),
                ports = initialPorts,
            )
        } catch (e: Throwable) {
            Log.w(TAG, "Batch probe config failed validation, filtering individual candidates: ${e.message}")
        }

        // Fallback: isolate bad profiles individually so valid candidates still run.
        val rawOutbounds = root.optJSONArray("outbounds") ?: JSONArray()
        val rawEndpoints = root.optJSONArray("endpoints") ?: JSONArray()
        val validIndices = ArrayList<Int>()
        val filteredInbounds = JSONArray()
        val filteredOutbounds = JSONArray()
        val filteredEndpoints = JSONArray()
        val filteredRules = JSONArray()

        val tagToOutbound = HashMap<String, JSONObject>()
        var directOutbound: JSONObject? = null
        for (i in 0 until rawOutbounds.length()) {
            val obj = rawOutbounds.getJSONObject(i)
            val tag = obj.optString("tag")
            if (tag == "direct") {
                directOutbound = obj
            } else {
                tagToOutbound[tag] = obj
            }
        }
        val tagToEndpoint = HashMap<String, JSONObject>()
        for (i in 0 until rawEndpoints.length()) {
            val obj = rawEndpoints.getJSONObject(i)
            tagToEndpoint[obj.optString("tag")] = obj
        }

        val validPorts = allocateFreePorts(count)
        for (i in 0 until count) {
            val inboundTag = "probe-in-$i"
            val outboundTag = "probe-out-$i"
            val inboundObj = JSONObject(rawInbounds.getJSONObject(i).toString())
            inboundObj.put("listen_port", validPorts[i])

            val testRoot = JSONObject(root.toString())
            testRoot.put("inbounds", JSONArray().put(inboundObj))

            val testOutbounds = JSONArray()
            val outObj = tagToOutbound[outboundTag]
            if (outObj != null) {
                testOutbounds.put(outObj)
            }
            if (directOutbound != null) {
                testOutbounds.put(directOutbound)
            }
            testRoot.put("outbounds", testOutbounds)

            val epObj = tagToEndpoint[outboundTag]
            if (epObj != null) {
                testRoot.put("endpoints", JSONArray().put(epObj))
            } else {
                testRoot.remove("endpoints")
            }

            val testRoute = JSONObject(root.getJSONObject("route").toString())
            testRoute.put(
                "rules",
                JSONArray().put(
                    JSONObject()
                        .put("inbound", JSONArray().put(inboundTag))
                        .put("outbound", outboundTag),
                ),
            )
            testRoot.put("route", testRoute)

            try {
                Libbox.checkConfig(testRoot.toString())
                validIndices.add(i)
                filteredInbounds.put(inboundObj)
                if (outObj != null) filteredOutbounds.put(outObj)
                if (epObj != null) filteredEndpoints.put(epObj)
                filteredRules.put(
                    JSONObject()
                        .put("inbound", JSONArray().put(inboundTag))
                        .put("outbound", outboundTag),
                )
            } catch (ex: Throwable) {
                Log.w(TAG, "Skipping invalid probe candidate ${candidateIds[i]}: ${ex.message}")
            }
        }

        if (validIndices.isEmpty()) {
            return PreparedProbeConfig(rawConfigJson, emptyList(), IntArray(0))
        }
        if (directOutbound != null) {
            filteredOutbounds.put(directOutbound)
        }

        root.put("inbounds", filteredInbounds)
        root.put("outbounds", filteredOutbounds)
        if (filteredEndpoints.length() > 0) {
            root.put("endpoints", filteredEndpoints)
        } else {
            root.remove("endpoints")
        }
        val filteredRoute = root.getJSONObject("route")
        filteredRoute.put("rules", filteredRules)

        val boundPorts = IntArray(validIndices.size) { pos -> validPorts[validIndices[pos]] }
        return PreparedProbeConfig(
            patchedConfigJson = root.toString(),
            validIndices = validIndices,
            ports = boundPorts,
        )
    }

    private fun allocateFreePorts(count: Int): IntArray {
        val loopback = InetAddress.getByName("127.0.0.1")
        val sockets = ArrayList<ServerSocket>(count)
        return try {
            for (i in 0 until count) {
                sockets.add(ServerSocket(0, 1, loopback))
            }
            IntArray(count) { idx -> sockets[idx].localPort }
        } finally {
            for (socket in sockets) {
                try {
                    socket.close()
                } catch (_: Throwable) {
                }
            }
        }
    }

    private fun measureStage2HttpReachability(
        profileId: String,
        proxyPort: Int,
    ): BenchmarkResult {
        if (canceled.get()) {
            return BenchmarkResult(profileId = profileId, reachable = false, error = "Canceled")
        }

        val proxy = Proxy(Proxy.Type.HTTP, InetSocketAddress("127.0.0.1", proxyPort))
        val firstProbe = timedGenerate204(
            proxy = proxy,
            primaryUrl = "https://www.gstatic.com/generate_204",
            fallbackUrl = "http://cp.cloudflare.com/generate_204",
        )
        if (firstProbe == null) {
            return BenchmarkResult(
                profileId = profileId,
                reachable = false,
                error = "Tunnel HTTP check failed",
            )
        }

        if (canceled.get()) {
            return BenchmarkResult(
                profileId = profileId,
                reachable = true,
                ttfbMs = firstProbe,
                jitterMs = 0,
            )
        }

        val secondProbe = timedGenerate204(
            proxy = proxy,
            primaryUrl = "https://cp.cloudflare.com/generate_204",
            fallbackUrl = "http://www.gstatic.com/generate_204",
        )
        val ttfbMs = if (secondProbe != null) {
            ((firstProbe + secondProbe) / 2.0).toInt().coerceAtLeast(1)
        } else {
            firstProbe.coerceAtLeast(1)
        }
        val jitterMs = if (secondProbe != null) abs(secondProbe - firstProbe) else 0

        return BenchmarkResult(
            profileId = profileId,
            reachable = true,
            ttfbMs = ttfbMs,
            jitterMs = jitterMs,
        )
    }

    private fun timedGenerate204(
        proxy: Proxy,
        primaryUrl: String,
        fallbackUrl: String,
    ): Int? {
        return try {
            singleHttpGetStatus(proxy, primaryUrl)
        } catch (sslErr: SSLException) {
            // Legacy Android devices (e.g. Android 6) may lack newer root CAs; retry HTTP over the
            // already-encrypted local tunnel proxy.
            try {
                singleHttpGetStatus(proxy, fallbackUrl)
            } catch (_: Throwable) {
                null
            }
        } catch (_: Throwable) {
            try {
                singleHttpGetStatus(proxy, fallbackUrl)
            } catch (_: Throwable) {
                null
            }
        }
    }

    private fun singleHttpGetStatus(proxy: Proxy, urlString: String): Int? {
        val conn = (URL(urlString).openConnection(proxy) as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = STAGE2_CONNECT_TIMEOUT_MS
            readTimeout = STAGE2_READ_TIMEOUT_MS
            instanceFollowRedirects = false
            useCaches = false
            setRequestProperty("Connection", "close")
        }
        return try {
            val startedNs = System.nanoTime()
            val code = conn.responseCode
            val elapsedMs = ((System.nanoTime() - startedNs) / 1_000_000L).toInt().coerceAtLeast(1)
            drainQuietly(conn.inputStream)
            if (code in 200..299) elapsedMs else null
        } finally {
            conn.disconnect()
        }
    }

    private fun measureStage3Throughput(
        stage2: BenchmarkResult,
        proxyPort: Int,
    ): BenchmarkResult {
        val proxy = Proxy(Proxy.Type.HTTP, InetSocketAddress("127.0.0.1", proxyPort))
        val download = measureDownload(proxy)
        if (canceled.get()) {
            return stage2.copy(
                downloadMbps = download.mbps,
                downloadBytes = download.bytes,
            )
        }

        // Adapt upload payload so slower nodes still complete cleanly without timeout.
        val uploadTargetBytes = if (download.mbps in 0.01..2.0) {
            UPLOAD_SMALL_BYTES
        } else {
            UPLOAD_LARGE_BYTES
        }
        val upload = measureUpload(proxy, uploadTargetBytes)

        return stage2.copy(
            downloadMbps = download.mbps,
            uploadMbps = upload.mbps,
            downloadBytes = download.bytes,
            uploadBytes = upload.bytes,
        )
    }

    private data class TransferMeasurement(
        val mbps: Double,
        val bytes: Int,
    )

    private fun measureDownload(proxy: Proxy): TransferMeasurement {
        val urls = listOf(
            "https://speed.cloudflare.com/__down?bytes=$DOWNLOAD_TARGET_BYTES",
            "http://speed.cloudflare.com/__down?bytes=$DOWNLOAD_TARGET_BYTES",
        )
        for (urlString in urls) {
            if (canceled.get()) return TransferMeasurement(-1.0, 0)
            val result = tryDownloadUrl(proxy, urlString)
            if (result.mbps > 0.0) return result
        }
        return TransferMeasurement(-1.0, 0)
    }

    private fun tryDownloadUrl(proxy: Proxy, urlString: String): TransferMeasurement {
        val conn = (URL(urlString).openConnection(proxy) as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = DOWNLOAD_TIMEOUT_MS
            readTimeout = DOWNLOAD_TIMEOUT_MS
            instanceFollowRedirects = false
            useCaches = false
            setRequestProperty("Connection", "close")
            setRequestProperty("Accept-Encoding", "identity")
        }
        return try {
            val code = conn.responseCode
            if (code !in 200..299) {
                return TransferMeasurement(-1.0, 0)
            }
            val buffer = ByteArray(16_384)
            var totalBytes = 0
            var firstPayloadNs = 0L
            conn.inputStream.use { stream ->
                while (!canceled.get() && totalBytes < DOWNLOAD_TARGET_BYTES) {
                    val read = stream.read(buffer)
                    if (read <= 0) break
                    val nowNs = System.nanoTime()
                    if (firstPayloadNs == 0L) {
                        firstPayloadNs = nowNs
                    }
                    totalBytes += read
                    val elapsedMs = (nowNs - firstPayloadNs) / 1_000_000L
                    if (elapsedMs >= DOWNLOAD_SOFT_DEADLINE_MS && totalBytes >= 16_384) {
                        break
                    }
                }
            }
            val endNs = System.nanoTime()
            if (totalBytes < 8_192 || firstPayloadNs == 0L) {
                return TransferMeasurement(-1.0, totalBytes)
            }
            val elapsedNs = (endNs - firstPayloadNs).coerceAtLeast(15_000_000L) // floor 15ms
            val mbps = (totalBytes * 8.0) / (elapsedNs / 1_000_000_000.0 * 1_000_000.0)
            TransferMeasurement(mbps = mbps, bytes = totalBytes)
        } catch (_: Throwable) {
            TransferMeasurement(-1.0, 0)
        } finally {
            conn.disconnect()
        }
    }

    private fun measureUpload(proxy: Proxy, targetBytes: Int): TransferMeasurement {
        val urls = listOf(
            "https://speed.cloudflare.com/__up",
            "http://speed.cloudflare.com/__up",
        )
        for (urlString in urls) {
            if (canceled.get()) return TransferMeasurement(-1.0, 0)
            val result = tryUploadUrl(proxy, urlString, targetBytes)
            if (result.mbps > 0.0) return result
        }
        return TransferMeasurement(-1.0, 0)
    }

    private fun tryUploadUrl(
        proxy: Proxy,
        urlString: String,
        targetBytes: Int,
    ): TransferMeasurement {
        val conn = (URL(urlString).openConnection(proxy) as HttpURLConnection).apply {
            requestMethod = "POST"
            doOutput = true
            connectTimeout = UPLOAD_TIMEOUT_MS
            readTimeout = UPLOAD_TIMEOUT_MS
            instanceFollowRedirects = false
            useCaches = false
            setFixedLengthStreamingMode(targetBytes)
            setRequestProperty("Content-Type", "application/octet-stream")
            setRequestProperty("Connection", "close")
        }
        return try {
            val chunk = ByteArray(16_384)
            var remaining = targetBytes
            val startedNs = System.nanoTime()
            conn.outputStream.use { out ->
                while (remaining > 0 && !canceled.get()) {
                    val toWrite = minOf(chunk.size, remaining)
                    out.write(chunk, 0, toWrite)
                    remaining -= toWrite
                }
                out.flush()
            }
            val code = conn.responseCode
            val finishedNs = System.nanoTime()
            drainQuietly(conn.inputStream)
            if (code !in 200..299 || remaining > 0) {
                return TransferMeasurement(-1.0, 0)
            }
            val elapsedNs = (finishedNs - startedNs).coerceAtLeast(15_000_000L) // floor 15ms
            val mbps = (targetBytes * 8.0) / (elapsedNs / 1_000_000_000.0 * 1_000_000.0)
            TransferMeasurement(mbps = mbps, bytes = targetBytes)
        } catch (_: Throwable) {
            TransferMeasurement(-1.0, 0)
        } finally {
            conn.disconnect()
        }
    }

    private fun drainQuietly(stream: InputStream?) {
        if (stream == null) return
        try {
            val buf = ByteArray(1024)
            while (stream.read(buf) > 0) {
                // Drain small HTTP body so socket closes cleanly.
            }
        } catch (_: Throwable) {
        } finally {
            try {
                stream.close()
            } catch (_: Throwable) {
            }
        }
    }

    private class ProbeCommandServerHandler : CommandServerHandler {
        override fun serviceStop() {}
        override fun serviceReload() {}
        override fun getSystemProxyStatus(): SystemProxyStatus =
            SystemProxyStatus().apply {
                available = false
                enabled = false
            }

        override fun setSystemProxyEnabled(isEnabled: Boolean) {}
        override fun triggerNativeCrash() {}
        override fun writeDebugMessage(message: String?) {}
        override fun connectSSHAgent(): Int = -1
    }

    private class ProbePlatformInterface(
        private val context: Context,
    ) : PlatformInterface {
        private val localResolver = LocalResolver()

        override fun usePlatformAutoDetectInterfaceControl(): Boolean = true

        override fun autoDetectInterfaceControl(fd: Int) {
            if (fd > 0 && LibboxVpnService.isRunning) {
                val protectedOk = LibboxVpnService.protectSocketFd(fd)
                if (!protectedOk) {
                    throw IllegalStateException("protect($fd) failed while VPN is active")
                }
            }
        }

        override fun openTun(options: TunOptions): Int {
            throw UnsupportedOperationException("Probe platform does not support TUN")
        }

        override fun startDefaultInterfaceMonitor(listener: InterfaceUpdateListener) {
            val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                ?: return
            val selected = findActivePhysicalNetwork(cm) ?: return
            val lp = cm.getLinkProperties(selected.first) ?: return
            val ifName = lp.interfaceName ?: return
            val ifIndex = try {
                NetworkInterface.getByName(ifName)?.index ?: 0
            } catch (_: Throwable) {
                0
            }
            val isExpensive = !selected.second.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
            listener.updateDefaultInterface(ifName, ifIndex, isExpensive, false)
        }

        override fun closeDefaultInterfaceMonitor(listener: InterfaceUpdateListener) {}

        override fun getInterfaces(): NetworkInterfaceIterator {
            val list = ArrayList<LibboxNetworkInterface>()
            val interfaces = NetworkInterface.getNetworkInterfaces()
            if (interfaces != null) {
                for (sysIface in Collections.list(interfaces)) {
                    try {
                        if (!sysIface.isUp || sysIface.isLoopback) continue
                        val iface = LibboxNetworkInterface()
                        iface.name = sysIface.name
                        iface.index = sysIface.index
                        iface.mtu = try {
                            sysIface.mtu.coerceAtLeast(1280)
                        } catch (_: Throwable) {
                            1500
                        }
                        var flags = 1 // IFF_UP
                        if (sysIface.supportsMulticast()) flags = flags or 0x1000 // IFF_MULTICAST
                        if (sysIface.isPointToPoint) flags = flags or 0x10 // IFF_POINTOPOINT
                        flags = flags or 0x40 // IFF_RUNNING
                        iface.flags = flags

                        val lowerName = sysIface.name.lowercase()
                        iface.type = when {
                            lowerName.startsWith("wlan") || lowerName.startsWith("wifi") ->
                                Libbox.InterfaceTypeWIFI
                            lowerName.startsWith("rmnet") ||
                                lowerName.startsWith("ccmni") ||
                                lowerName.startsWith("pdp") -> Libbox.InterfaceTypeCellular
                            lowerName.startsWith("eth") -> Libbox.InterfaceTypeEthernet
                            else -> Libbox.InterfaceTypeOther
                        }

                        val addrs = sysIface.interfaceAddresses.mapNotNull { addr ->
                            val host = addr.address.hostAddress?.substringBefore('%')
                                ?: return@mapNotNull null
                            "$host/${addr.networkPrefixLength}"
                        }
                        iface.addresses = ProbeStringIterator(addrs)
                        iface.dnsServer = ProbeStringIterator(emptyList())
                        iface.gateway = ProbeStringIterator(emptyList())
                        iface.metered = iface.type == Libbox.InterfaceTypeCellular
                        list.add(iface)
                    } catch (_: Throwable) {
                    }
                }
            }
            val iterator = list.iterator()
            return object : NetworkInterfaceIterator {
                override fun hasNext(): Boolean = iterator.hasNext()
                override fun next(): LibboxNetworkInterface = iterator.next()
            }
        }

        override fun findConnectionOwner(
            ipProtocol: Int,
            sourceAddress: String,
            sourcePort: Int,
            destinationAddress: String,
            destinationPort: Int,
        ): ConnectionOwner = ConnectionOwner()

        override fun underNetworkExtension(): Boolean = false
        override fun includeAllNetworks(): Boolean = false
        override fun clearDNSCache() {}
        override fun readWIFIState(): WIFIState? = null
        override fun localDNSTransport(): LocalDNSTransport = localResolver
        override fun startNeighborMonitor(listener: NeighborUpdateListener) {}
        override fun closeNeighborMonitor(listener: NeighborUpdateListener) {}
        override fun usePlatformShell(): Boolean = false
        override fun checkPlatformShell() {}
        override fun lookupUser(username: String): PlatformUser {
            throw UnsupportedOperationException("Not supported")
        }

        override fun openShellSession(
            user: PlatformUser,
            command: String,
            args: StringIterator,
            directory: String,
            rows: Int,
            cols: Int,
        ): ShellSession {
            throw UnsupportedOperationException("Not supported")
        }

        override fun readSystemSSHHostKey(): String = ""
        override fun lookupSFTPServer(): String = ""
        override fun tailscaleHostname(): String = ""
        override fun usePlatformBridge(): Boolean = false
        override fun createBridge(options: BridgeOptions): BridgeSession {
            throw UnsupportedOperationException("Not supported")
        }

        override fun registerMyInterface(name: String) {}
        override fun sendNotification(notification: LibboxNotification) {}
        override fun cancelNotification(identifier: String, typeID: Int) {}

        private fun findActivePhysicalNetwork(
            cm: ConnectivityManager,
        ): Pair<Network, NetworkCapabilities>? {
            val active = cm.activeNetwork
            if (active != null) {
                val activeCaps = cm.getNetworkCapabilities(active)
                if (activeCaps != null &&
                    !activeCaps.hasTransport(NetworkCapabilities.TRANSPORT_VPN) &&
                    activeCaps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                ) {
                    return active to activeCaps
                }
            }

            @Suppress("DEPRECATION")
            val allNetworks = cm.allNetworks ?: return null
            var fallback: Pair<Network, NetworkCapabilities>? = null
            for (net in allNetworks) {
                val caps = cm.getNetworkCapabilities(net) ?: continue
                if (caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) continue
                if (!caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)) continue
                if (caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)) {
                    return net to caps
                }
                if (fallback == null) {
                    fallback = net to caps
                }
            }
            return fallback
        }
    }

    private class ProbeStringIterator(values: List<String>) : StringIterator {
        private val count = values.size
        private val iter = values.iterator()
        override fun len(): Int = count
        override fun hasNext(): Boolean = iter.hasNext()
        override fun next(): String = iter.next()
    }
}
