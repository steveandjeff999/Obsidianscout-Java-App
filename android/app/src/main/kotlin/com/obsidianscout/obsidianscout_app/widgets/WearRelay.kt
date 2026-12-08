package com.obsidianscout.obsidianscout_app.widgets

import android.content.Context
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService
import org.json.JSONArray
import org.json.JSONObject

/**
 * Wear OS relay (#49). The watch never talks to the server: the phone sends it a small summary of the widget
 * snapshot (team, event, our next 3 matches) through the Wear Data Layer, and the watch tile and complication draw
 * from that. The watch says "hello" when a tile or complication is added, which keeps the phone's widget refresh
 * running even with no home-screen widget placed, and "bye" when the last one is removed.
 */
object WearRelay {
    const val PATH = "/obsidianscout/next-matches"
    const val HELLO = "/obsidianscout/hello"
    const val BYE = "/obsidianscout/bye"
    /** The watch app's Refresh button: send the summary now, even with no tile or complication in use. */
    const val REFRESH = "/obsidianscout/refresh"
    private const val ACTIVE = "wear_relay_active"
    private const val LAST = "wear_relay_last"

    fun active(context: Context) = WidgetPrefs.of(context).getBoolean(ACTIVE, false)

    fun setActive(context: Context, on: Boolean) {
        WidgetPrefs.of(context).edit().putBoolean(ACTIVE, on).apply()
    }

    /** The summary the watch shows, from the stored snapshot. Pure apart from reading prefs; times are epoch seconds. */
    internal fun summary(snapshot: Snapshot, now: Long): JSONObject {
        val o = JSONObject().put("v", 1)
        if (!snapshot.present) return o.put("signedOut", true)
        o.put("teamNumber", snapshot.teamNumber)
        snapshot.eventName?.let { o.put("event", it) }
        val us = "frc${snapshot.teamNumber}"
        val arr = JSONArray()
        for (m in snapshot.ourUpcoming(now).take(3)) {
            val ours = if (m.alliance == "blue") m.blue else m.red
            val theirs = if (m.alliance == "blue") m.red else m.blue
            fun num(k: String) = k.removePrefix("frc").removePrefix("ftc")
            arr.put(
                JSONObject()
                    .put("label", m.label)
                    .put("alliance", m.alliance ?: "")
                    .put("start", m.start ?: 0L)
                    .put("partners", JSONArray(ours.filter { it != us && num(it) != "${snapshot.teamNumber}" }.map(::num)))
                    .put("opponents", JSONArray(theirs.map(::num)))
            )
        }
        return o.put("matches", arr).put("generatedAt", snapshot.generatedAt)
    }

    /**
     * Sends the summary when it changed since the last send. Safe to call often; does nothing without a paired watch.
     * [force] sends even when no tile or complication is in use (the watch app asked).
     */
    fun push(context: Context, force: Boolean = false) {
        if (!force && !active(context)) return
        val app = context.applicationContext
        val json = summary(WidgetPrefs.snapshot(app), System.currentTimeMillis() / 1000).toString()
        val prefs = WidgetPrefs.of(app)
        if (prefs.getString(LAST, null) == json) return
        runCatching {
            val req = PutDataMapRequest.create(PATH).apply {
                dataMap.putString("json", json)
                dataMap.putLong("sentAt", System.currentTimeMillis())
            }.asPutDataRequest().setUrgent()
            Wearable.getDataClient(app).putDataItem(req).addOnSuccessListener {
                prefs.edit().putString(LAST, json).apply()
            }
        }
    }
}

/** Receives the watch's hello / bye. Declared in the manifest with the Wear MESSAGE_RECEIVED filter. */
class WearRelayListenerService : WearableListenerService() {
    override fun onMessageReceived(event: MessageEvent) {
        when (event.path) {
            WearRelay.HELLO -> {
                WearRelay.setActive(this, true)
                // Send even an unchanged summary: the watch may be new or reset.
                WidgetPrefs.of(this).edit().remove("wear_relay_last").apply()
                WearRelay.push(this)
                WidgetScheduler.ensurePeriodic(this)
                WidgetPollReceiver.triggerNow(this)
            }
            WearRelay.REFRESH -> {
                WidgetPrefs.of(this).edit().remove("wear_relay_last").apply()
                WearRelay.push(this, force = true)
                // Fetch fresh data too; when it lands, it reaches the watch if a tile or complication is in use.
                WidgetPollReceiver.triggerNow(this)
            }
            WearRelay.BYE -> {
                WearRelay.setActive(this, false)
                WidgetScheduler.stopIfUnused(this)
            }
        }
    }
}
