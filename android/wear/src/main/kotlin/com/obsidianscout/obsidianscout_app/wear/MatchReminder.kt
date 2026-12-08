package com.obsidianscout.obsidianscout_app.wear

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.VibrationEffect
import android.os.VibratorManager
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

/**
 * Optional buzz 5 minutes before each of our matches (the app screen's Reminders switch). Uses an inexact alarm
 * with a 2-minute window, so it needs no exact-alarm permission; it may arrive a minute or so early or late.
 */
object MatchReminder {
    const val LEAD_SECONDS = 5 * 60L
    private const val CHANNEL = "match_reminders"
    private const val LAST = "reminded_match"

    private fun pending(c: Context) = PendingIntent.getBroadcast(
        c, 0, Intent(c, MatchReminderReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** The next match we haven't buzzed for whose reminder time is still ahead (or just passed). */
    internal fun nextToRemind(summary: WatchSummary, now: Long, lastKey: String?): WatchMatch? =
        summary.matches.firstOrNull { m -> !m.played && m.start > 0 && m.start > now && key(m) != lastKey }

    private fun key(m: WatchMatch) = "${m.label}@${m.start}"

    /** Arms (or cancels) the alarm for the next match. Called whenever the summary or the switch changes. */
    fun schedule(c: Context) {
        val am = c.getSystemService(AlarmManager::class.java) ?: return
        val pi = pending(c)
        am.cancel(pi)
        if (!WatchStore.remindersOn(c)) return
        val now = System.currentTimeMillis() / 1000
        val last = c.getSharedPreferences("obsidian_wear", Context.MODE_PRIVATE).getString(LAST, null)
        val m = nextToRemind(WatchStore.summary(c), now, last) ?: return
        val at = maxOf(now + 5, m.start - LEAD_SECONDS) * 1000
        am.setWindow(AlarmManager.RTC_WAKEUP, at, 2 * 60_000L, pi)
    }

    fun fire(c: Context) {
        val now = System.currentTimeMillis() / 1000
        val prefs = c.getSharedPreferences("obsidian_wear", Context.MODE_PRIVATE)
        val m = nextToRemind(WatchStore.summary(c), now, prefs.getString(LAST, null))
        // Only buzz when the match really is close; a late alarm after the match started stays quiet.
        if (WatchStore.remindersOn(c) && m != null && m.start - now <= LEAD_SECONDS + 3 * 60) {
            prefs.edit().putString(LAST, key(m)).apply()
            buzz(c)
            notify(c, m, now)
        }
        schedule(c)
    }

    private fun buzz(c: Context) {
        val vib = c.getSystemService(VibratorManager::class.java)?.defaultVibrator ?: return
        vib.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 400, 200, 400), -1))
    }

    private fun notify(c: Context, m: WatchMatch, now: Long) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(c, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return
        val nm = c.getSystemService(NotificationManager::class.java) ?: return
        nm.createNotificationChannel(NotificationChannel(CHANNEL, c.getString(R.string.reminder_channel), NotificationManager.IMPORTANCE_HIGH))
        val open = PendingIntent.getActivity(
            c, 0, Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val alliance = when (m.alliance) { "red" -> "Red"; "blue" -> "Blue"; else -> null }
        val title = "${m.label} ${WatchStore.countdown(m.start, now)}"
        val body = listOfNotNull(alliance?.let { "$it alliance" }, m.partners.takeIf { it.isNotEmpty() }?.let { "with " + it.joinToString(" ") })
            .joinToString(", ")
        val n = NotificationCompat.Builder(c, CHANNEL)
            .setSmallIcon(R.drawable.ic_match)
            .setContentTitle(title)
            .setContentText(body)
            .setContentIntent(open)
            .setAutoCancel(true)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .build()
        runCatching { NotificationManagerCompat.from(c).notify(1, n) }
    }
}

/** The reminder alarm, plus re-arming it after a reboot. */
class MatchReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            MatchReminder.schedule(context)
        } else {
            MatchReminder.fire(context)
        }
    }
}
