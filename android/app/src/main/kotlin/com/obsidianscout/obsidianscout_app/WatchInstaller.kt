package com.obsidianscout.obsidianscout_app

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.SystemClock
import androidx.wear.remote.interactions.RemoteActivityHelper
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.CapabilityClient
import com.google.android.gms.wearable.ChannelClient
import com.google.android.gms.wearable.MessageClient
import com.google.android.gms.wearable.Node
import com.google.android.gms.wearable.Wearable
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Sends a watch-app update to a paired Wear OS watch (lib/services/watch_install_service.dart). The watch app takes
 * it over a Data Layer channel, checks it and replies (wear/WatchUpdate.kt); then this opens the watch's install
 * screen, where the user confirms. The watch app has to be installed once by hand: only it can receive the file.
 * Everything here blocks, so call it off the main thread.
 */
object WatchInstaller {
    private const val CAPABILITY = "obsidianscout_wear_installer"
    private const val CHANNEL_PATH = "/obsidianscout/wear-apk"
    private const val PROGRESS_PATH = "/obsidianscout/wear-apk/progress"
    private const val RESULT_PATH = "/obsidianscout/wear-apk/result"
    private const val INSTALL_URI = "obsidianscout-wear://install"
    private const val TIMEOUT_SECONDS = 180L

    /** Connected watches, and those whose app can take updates. */
    fun status(context: Context): Map<String, Any?> {
        val connected = runCatching { Tasks.await(Wearable.getNodeClient(context).connectedNodes, 10, TimeUnit.SECONDS) }
            .getOrDefault(emptyList())
        val capable = capableNodes(context)
        return mapOf(
            "connected" to connected.size,
            "withApp" to capable.size,
            "names" to (capable.ifEmpty { connected }).map { it.displayName },
        )
    }

    private fun capableNodes(context: Context): List<Node> = runCatching {
        Tasks.await(
            Wearable.getCapabilityClient(context).getCapability(CAPABILITY, CapabilityClient.FILTER_REACHABLE),
            10, TimeUnit.SECONDS,
        ).nodes.sortedByDescending { it.isNearby }
    }.getOrDefault(emptyList())

    /**
     * Sends the APK at [path] to the first reachable watch that has the app. Returns status ("ready", "up_to_date",
     * "no_watch" or "error"), plus version, watch name and message where they apply.
     */
    fun send(
        context: Context,
        path: String,
        onProgress: ((stage: String, sent: Long, total: Long) -> Unit)? = null,
    ): Map<String, Any?> {
        val apk = File(path)
        try {
            AppUpdater.verifyApkSignature(context, apk)
        } catch (e: Exception) {
            return mapOf("status" to "error", "message" to (e.message ?: "The watch app package couldn't be verified."))
        }
        val node = capableNodes(context).firstOrNull() ?: return mapOf("status" to "no_watch")
        val totalBytes = apk.length()

        var reply: String? = null
        val sawWatchProgress = AtomicBoolean(false)
        val disconnected = AtomicBoolean(false)
        val done = CountDownLatch(1)
        val listener = MessageClient.OnMessageReceivedListener { event ->
            if (event.sourceNodeId != node.id) return@OnMessageReceivedListener
            when (event.path) {
                PROGRESS_PATH -> {
                    val received = String(event.data).toLongOrNull() ?: return@OnMessageReceivedListener
                    sawWatchProgress.set(true)
                    onProgress?.invoke("send", received.coerceIn(0L, totalBytes), totalBytes)
                }
                RESULT_PATH -> {
                    reply = String(event.data)
                    done.countDown()
                }
            }
        }
        val messages = Wearable.getMessageClient(context)
        val channels = Wearable.getChannelClient(context)
        var openedChannel: ChannelClient.Channel? = null
        val channelCallback = object : ChannelClient.ChannelCallback() {
            override fun onChannelClosed(
                closedChannel: ChannelClient.Channel,
                closeReason: Int,
                appSpecificErrorCode: Int,
            ) {
                if (closedChannel == openedChannel && closeReason == CLOSE_REASON_DISCONNECTED) {
                    disconnected.set(true)
                    done.countDown()
                }
            }
        }
        Tasks.await(messages.addListener(listener))
        Tasks.await(channels.registerChannelCallback(channelCallback))
        try {
            val channel = Tasks.await(channels.openChannel(node.id, CHANNEL_PATH), 30, TimeUnit.SECONDS)
            openedChannel = channel
            try {
                onProgress?.invoke("send", 0L, totalBytes)
                Tasks.await(channels.getOutputStream(channel), 30, TimeUnit.SECONDS).use { out ->
                    apk.inputStream().use { input ->
                        val buf = ByteArray(16 * 1024)
                        var sent = 0L
                        var lastReport = 0L
                        while (true) {
                            val n = input.read(buf)
                            if (n < 0) break
                            out.write(buf, 0, n)
                            sent += n
                            val now = SystemClock.elapsedRealtime()
                            if (!sawWatchProgress.get() && (now - lastReport >= 150L || sent == totalBytes)) {
                                lastReport = now
                                onProgress?.invoke("send", sent, totalBytes)
                            }
                        }
                        out.flush()
                    }
                }
                onProgress?.invoke("verify", totalBytes, totalBytes)
                if (!done.await(TIMEOUT_SECONDS, TimeUnit.SECONDS)) {
                    return mapOf(
                        "status" to "error", "watch" to node.displayName,
                        "message" to "The watch didn't answer. Keep it nearby and awake, then try again.",
                    )
                }
                if (reply == null && disconnected.get()) {
                    return mapOf(
                        "status" to "error", "watch" to node.displayName,
                        "message" to "The watch disconnected during the transfer. Keep it nearby and try again.",
                    )
                }
            } finally {
                runCatching { channels.close(channel) }
            }
        } catch (e: Exception) {
            return mapOf("status" to "error", "watch" to node.displayName, "message" to (e.message ?: "Couldn't send to the watch."))
        } finally {
            channels.unregisterChannelCallback(channelCallback)
            messages.removeListener(listener)
        }

        val result = reply.orEmpty()
        val kind = result.substringBefore(':')
        val detail = result.substringAfter(':', "")
        return when (kind) {
            "ready" -> {
                onProgress?.invoke("opening", totalBytes, totalBytes)
                val opened = openInstallScreen(context, node.id)
                mapOf("status" to "ready", "version" to detail, "watch" to node.displayName, "opened" to opened)
            }
            "up_to_date" -> mapOf("status" to "up_to_date", "version" to detail, "watch" to node.displayName)
            else -> mapOf("status" to "error", "watch" to node.displayName, "message" to detail.ifBlank { "The watch rejected the update." })
        }
    }

    /** Opens the watch's install screen. False if that failed; sending again reopens it (the APK is kept). */
    private fun openInstallScreen(context: Context, nodeId: String): Boolean {
        val executor = Executors.newSingleThreadExecutor()
        return try {
            val intent = Intent(Intent.ACTION_VIEW)
                .addCategory(Intent.CATEGORY_BROWSABLE)
                .setData(Uri.parse(INSTALL_URI))
            RemoteActivityHelper(context, executor).startRemoteActivity(intent, nodeId).get(30, TimeUnit.SECONDS)
            true
        } catch (e: Exception) {
            false
        } finally {
            executor.shutdown()
        }
    }
}
