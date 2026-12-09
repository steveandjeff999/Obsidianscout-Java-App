package com.obsidianscout.obsidianscout_app.wear

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.VibratorManager
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import org.json.JSONObject
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicInteger

/**
 * Displays notifications forwarded from the phone app (chat, Slack, exports, alerts) on the watch.
 */
object WatchNotify {
    const val PATH = "/obsidianscout/notify"
    private const val CHANNEL = "obsidian_forwarded"
    private val nextId = AtomicInteger(5000)
    private val recent = ConcurrentHashMap<String, Long>()

    fun show(context: Context, rawJson: String) {
        val o = runCatching { JSONObject(rawJson) }.getOrNull() ?: return
        val title = o.optString("title").trim().ifEmpty { "ObsidianScout" }
        val body = o.optString("body").trim()
        val section = o.optString("section").trim()
        val key = o.optString("id").ifEmpty { "$title|$body" }

        val now = SystemClock.elapsedRealtime()
        val prev = recent.put(key, now)
        if (prev != null && now - prev < 5_000L) return
        if (recent.size > 64) {
            recent.entries.removeIf { now - it.value > 30_000L }
        }

        buzz(context)

        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return

        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL, "ObsidianScout alerts", NotificationManager.IMPORTANCE_HIGH),
        )
        val openIntent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            if (section.isNotEmpty()) putExtra(MainActivity.EXTRA_SECTION, section)
        }
        val pi = PendingIntent.getActivity(
            context,
            nextId.get(),
            openIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val n = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_match)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setContentIntent(pi)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()
        runCatching { NotificationManagerCompat.from(context).notify(nextId.incrementAndGet(), n) }
    }

    private fun buzz(context: Context) {
        runCatching {
            val vib = context.getSystemService(VibratorManager::class.java)?.defaultVibrator ?: return
            vib.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 120, 80, 180), -1))
        }
    }
}
