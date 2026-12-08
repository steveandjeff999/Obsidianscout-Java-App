package com.obsidianscout.obsidianscout_app.wear

import android.content.Context
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.os.Build
import android.os.SystemClock
import com.google.android.gms.wearable.ChannelClient
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService
import com.google.android.gms.tasks.Tasks
import java.io.File
import java.security.MessageDigest

/**
 * Updates of this watch app sent from the phone (Settings > Wear OS watch > Install on watch). The phone streams the
 * APK over a Data Layer channel; [WatchUpdateService] saves and checks it, then tells the phone "ready", and the
 * phone opens [InstallUpdateActivity] on the watch, which hands it to the system installer.
 */
object WatchUpdate {
    const val CHANNEL_PATH = "/obsidianscout/wear-apk"
    const val PROGRESS_PATH = "/obsidianscout/wear-apk/progress"
    const val RESULT_PATH = "/obsidianscout/wear-apk/result"

    /** The received APK, kept until it installs or a newer one arrives. */
    fun apkFile(context: Context) = File(context.cacheDir, "wear-update.apk")

    private fun partFile(context: Context) = File(context.cacheDir, "wear-update.apk.part")

    /** Largest APK accepted; the wear build is a few MB. */
    private const val MAX_BYTES = 64L * 1024 * 1024

    private fun digests(signatures: Array<Signature>?): Set<String> {
        if (signatures == null) return emptySet()
        val md = MessageDigest.getInstance("SHA-256")
        return signatures.mapTo(HashSet()) { s -> md.reset(); md.digest(s.toByteArray()).joinToString("") { "%02x".format(it) } }
    }

    private fun packageInfo(context: Context, archive: File?): PackageInfo? {
        val pm = context.packageManager
        val flags = PackageManager.GET_SIGNING_CERTIFICATES
        return if (archive != null) {
            if (Build.VERSION.SDK_INT >= 33) {
                pm.getPackageArchiveInfo(archive.absolutePath, PackageManager.PackageInfoFlags.of(flags.toLong()))
            } else {
                @Suppress("DEPRECATION") pm.getPackageArchiveInfo(archive.absolutePath, flags)
            }
        } else {
            if (Build.VERSION.SDK_INT >= 33) {
                pm.getPackageInfo(context.packageName, PackageManager.PackageInfoFlags.of(flags.toLong()))
            } else {
                @Suppress("DEPRECATION") pm.getPackageInfo(context.packageName, flags)
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun versionCode(info: PackageInfo) = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()

    /**
     * Checks a received APK: this app's package, signed by this app's key (or a newer key whose rotation lineage
     * includes it), and newer than what's installed. Returns "ready:<version>", "up_to_date:<version>" or
     * "error:<reason>".
     */
    fun check(context: Context, apk: File): String {
        val archive = packageInfo(context, apk) ?: return "error:The file isn't a valid app package."
        if (archive.packageName != context.packageName) return "error:The package is for a different app."
        val installed = packageInfo(context, null) ?: return "error:Can't read the installed watch app."
        val installedSigners = digests(installed.signingInfo?.apkContentsSigners)
        val archiveInfo = archive.signingInfo
        val archiveSigners = digests(archiveInfo?.apkContentsSigners) +
            digests(if (archiveInfo?.hasMultipleSigners() == true) null else archiveInfo?.signingCertificateHistory)
        // Some builds don't report certificates for archives; the installer still refuses a foreign key then.
        if (installedSigners.isNotEmpty() && archiveSigners.isNotEmpty() && !archiveSigners.containsAll(installedSigners)) {
            return "error:The package isn't signed with the watch app's key."
        }
        val name = archive.versionName ?: versionCode(archive).toString()
        if (versionCode(archive) <= versionCode(installed)) return "up_to_date:${installed.versionName ?: name}"
        return "ready:$name"
    }

    /** Saves the channel's bytes to [apkFile], checks them and returns the result for the phone. */
    fun receive(context: Context, channel: ChannelClient.Channel): String {
        val client: ChannelClient = Wearable.getChannelClient(context)
        val messages = Wearable.getMessageClient(context)
        val part = partFile(context)
        val target = apkFile(context)
        return try {
            Tasks.await(client.getInputStream(channel)).use { input ->
                part.outputStream().use { out ->
                    val buf = ByteArray(64 * 1024)
                    var total = 0L
                    var lastReport = 0L
                    while (true) {
                        val n = input.read(buf)
                        if (n < 0) break
                        total += n
                        if (total > MAX_BYTES) throw IllegalStateException("The package is too large.")
                        out.write(buf, 0, n)
                        val now = SystemClock.elapsedRealtime()
                        if (now - lastReport >= 250L) {
                            lastReport = now
                            messages.sendMessage(channel.nodeId, PROGRESS_PATH, total.toString().toByteArray())
                        }
                    }
                    messages.sendMessage(channel.nodeId, PROGRESS_PATH, total.toString().toByteArray())
                }
            }
            val result = check(context, part)
            if (result.startsWith("ready:")) {
                target.delete()
                if (!part.renameTo(target)) return "error:Couldn't save the package on the watch."
            } else {
                part.delete()
            }
            result
        } catch (e: Exception) {
            part.delete()
            "error:" + (e.message ?: "The transfer failed.")
        } finally {
            runCatching { client.close(channel) }
        }
    }
}

/** Receives an APK the phone sends and replies with the check result. Declared with the CHANNEL_EVENT filter. */
class WatchUpdateService : WearableListenerService() {
    override fun onChannelOpened(channel: ChannelClient.Channel) {
        if (channel.path != WatchUpdate.CHANNEL_PATH) return
        // Listener callbacks already run on a background thread. Receiving here, rather than on a thread of our
        // own, keeps the service bound (and the process alive) until the transfer is done.
        val result = WatchUpdate.receive(this, channel)
        runCatching {
            Tasks.await(Wearable.getMessageClient(this).sendMessage(channel.nodeId, WatchUpdate.RESULT_PATH, result.toByteArray()))
        }
    }
}
