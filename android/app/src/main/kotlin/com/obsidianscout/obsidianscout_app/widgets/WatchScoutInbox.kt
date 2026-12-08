package com.obsidianscout.obsidianscout_app.widgets

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.obsidianscout.obsidianscout_app.MainActivity
import com.obsidianscout.obsidianscout_app.R
import org.json.JSONArray
import org.json.JSONObject

/**
 * Match scouting entries filled in on the watch. The watch sends each one to the phone, which keeps it here until
 * the app hands it to its normal upload path (lib/services/watch_scout_bridge.dart: submitMatchScouting, which
 * uploads now or queues in the outbox). Only a signed-in user who may open the Scout page can add entries; the app
 * checks again before uploading, and the server checks the user's role when it gets the entry.
 */
object WatchScoutInbox {
    const val ENTRY_PATH = "/obsidianscout/scout-entry"
    const val ACK_PATH = "/obsidianscout/scout-entry/ack"
    private const val KEY = "watch_scout_inbox_v1"
    private const val CHANNEL = "watch_scouting"
    private const val NOTIFICATION_ID = 4901
    private const val MAX_ENTRIES = 200

    /** Set by MainActivity while the app runs, so it uploads new entries straight away. */
    @Volatile var onArrived: (() -> Unit)? = null

    private val lock = Any()

    private fun read(context: Context): JSONArray =
        runCatching { JSONArray(WidgetPrefs.of(context).getString(KEY, null) ?: "[]") }.getOrDefault(JSONArray())

    /** Stores one entry from the watch. Returns the reply for the watch: "<id>:queued", "<id>:denied" or ":bad". */
    fun receive(context: Context, raw: String): String {
        val entry = runCatching { JSONObject(raw) }.getOrNull() ?: return ":bad"
        val id = entry.optString("id")
        if (id.isBlank() || entry.optJSONObject("data") == null || entry.optString("matchKey").isBlank() || entry.optInt("targetTeamNumber") <= 0) {
            return "$id:bad"
        }
        val local = WidgetPrefs.local(context)
        if (!local.signedIn || local.pages["scout"] != true) return "$id:denied"
        synchronized(lock) {
            val list = read(context)
            val seen = (0 until list.length()).any { list.optJSONObject(it)?.optString("id") == id }
            if (!seen) {
                if (list.length() >= MAX_ENTRIES) return "$id:full"
                entry.put("receivedAt", System.currentTimeMillis() / 1000)
                list.put(entry)
                WidgetPrefs.of(context).edit().putString(KEY, list.toString()).commit()
            }
        }
        val listener = onArrived
        if (listener != null) listener() else notifyWaiting(context)
        return "$id:queued"
    }

    /** Entries waiting for the app, as JSON strings. They stay until [remove] is called with their ids. */
    fun pending(context: Context): List<String> = synchronized(lock) {
        val list = read(context)
        (0 until list.length()).mapNotNull { list.optJSONObject(it)?.toString() }
    }

    fun remove(context: Context, ids: Collection<String>) {
        synchronized(lock) {
            val list = read(context)
            val kept = JSONArray()
            for (i in 0 until list.length()) {
                val e = list.optJSONObject(i) ?: continue
                if (e.optString("id") !in ids) kept.put(e)
            }
            WidgetPrefs.of(context).edit().putString(KEY, kept.toString()).commit()
            if (kept.length() == 0) runCatching { NotificationManagerCompat.from(context).cancel(NOTIFICATION_ID) }
        }
    }

    /** With the app closed, says entries are waiting; opening the app uploads them. */
    private fun notifyWaiting(context: Context) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return
        val count = synchronized(lock) { read(context).length() }
        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "Scouting from your watch", NotificationManager.IMPORTANCE_DEFAULT))
        val open = PendingIntent.getActivity(
            context, NOTIFICATION_ID, Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val n = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.fa_clipboard_list)
            .setContentTitle(if (count == 1) "1 scouting entry from your watch" else "$count scouting entries from your watch")
            .setContentText("Open ObsidianScout to upload.")
            .setContentIntent(open)
            .setAutoCancel(true)
            .setOnlyAlertOnce(true)
            .build()
        runCatching { NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, n) }
    }
}
