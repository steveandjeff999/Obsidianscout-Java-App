package com.obsidianscout.obsidianscout_app.wear

import android.content.ComponentName
import android.content.Context
import androidx.wear.tiles.TileService
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester
import com.google.android.gms.wearable.Wearable
import org.json.JSONObject

data class WatchMatch(val label: String, val alliance: String, val start: Long, val partners: List<String>, val opponents: List<String>)

data class WatchSummary(val signedOut: Boolean, val teamNumber: Int, val event: String?, val matches: List<WatchMatch>) {
    /** Our next match that hasn't started more than 3 minutes ago (the phone's list can be up to 15 minutes old). */
    fun next(nowSeconds: Long): WatchMatch? = matches.firstOrNull { it.start == 0L || it.start + 180 > nowSeconds }

    companion object {
        val EMPTY = WatchSummary(false, 0, null, emptyList())

        fun parse(json: String?): WatchSummary {
            val o = runCatching { JSONObject(json ?: return EMPTY) }.getOrNull() ?: return EMPTY
            if (o.optBoolean("signedOut")) return WatchSummary(true, 0, null, emptyList())
            val arr = o.optJSONArray("matches")
            val list = (0 until (arr?.length() ?: 0)).mapNotNull { i ->
                val m = arr!!.optJSONObject(i) ?: return@mapNotNull null
                fun strs(k: String) = m.optJSONArray(k)?.let { a -> (0 until a.length()).map { a.optString(it) } }.orEmpty()
                WatchMatch(m.optString("label"), m.optString("alliance"), m.optLong("start"), strs("partners"), strs("opponents"))
            }
            return WatchSummary(false, o.optInt("teamNumber"), o.optString("event").takeIf { it.isNotEmpty() }, list)
        }
    }
}

/** What the phone last sent, plus the hello / bye messages that keep the phone sending. */
object WatchStore {
    private const val FILE = "obsidian_wear"
    private const val JSON = "summary"
    private const val TILE_ON = "tile_on"
    private const val COMPLICATIONS = "complications"

    private fun prefs(c: Context) = c.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun summary(c: Context) = WatchSummary.parse(prefs(c).getString(JSON, null))

    fun save(c: Context, json: String) {
        prefs(c).edit().putString(JSON, json).apply()
        TileService.getUpdater(c).requestUpdate(NextMatchTileService::class.java)
        ComplicationDataSourceUpdateRequester.create(c, ComponentName(c, NextMatchComplicationService::class.java)).requestUpdateAll()
    }

    fun tileAdded(c: Context, on: Boolean) {
        prefs(c).edit().putBoolean(TILE_ON, on).apply()
        sayHelloOrBye(c)
    }

    fun complication(c: Context, id: Int, on: Boolean) {
        val ids = prefs(c).getStringSet(COMPLICATIONS, emptySet())!!.toMutableSet()
        if (on) ids += "$id" else ids -= "$id"
        prefs(c).edit().putStringSet(COMPLICATIONS, ids).apply()
        sayHelloOrBye(c)
    }

    private fun sayHelloOrBye(c: Context) {
        val p = prefs(c)
        val inUse = p.getBoolean(TILE_ON, false) || p.getStringSet(COMPLICATIONS, emptySet())!!.isNotEmpty()
        val path = if (inUse) "/obsidianscout/hello" else "/obsidianscout/bye"
        val app = c.applicationContext
        Wearable.getNodeClient(app).connectedNodes.addOnSuccessListener { nodes ->
            nodes.forEach { Wearable.getMessageClient(app).sendMessage(it.id, path, ByteArray(0)) }
        }
        if (inUse) {
            // Pick up whatever the phone already sent before this watch asked.
            Wearable.getDataClient(app).dataItems.addOnSuccessListener { items ->
                try {
                    items.forEach { item ->
                        if (item.uri.path == "/obsidianscout/next-matches") {
                            com.google.android.gms.wearable.DataMapItem.fromDataItem(item).dataMap.getString("json")?.let { save(app, it) }
                        }
                    }
                } finally {
                    items.release() // the buffer holds native memory: free it even if reading an item fails
                }
            }
        }
    }

    fun countdown(start: Long, now: Long): String {
        if (start <= 0) return ""
        val mins = (start - now) / 60
        return when {
            mins <= 0 -> "now"
            mins < 60 -> "in ${mins}m"
            else -> "in ${mins / 60}h ${mins % 60}m"
        }
    }
}
