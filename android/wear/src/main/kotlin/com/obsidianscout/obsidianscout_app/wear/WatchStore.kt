package com.obsidianscout.obsidianscout_app.wear

import android.content.ComponentName
import android.content.Context
import androidx.wear.tiles.TileService
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester
import com.google.android.gms.wearable.Wearable
import org.json.JSONObject

data class WatchMatch(
    val label: String,
    val alliance: String,
    val start: Long,
    val partners: List<String>,
    val opponents: List<String>,
    val played: Boolean = false,
    val redScore: Int? = null,
    val blueScore: Int? = null,
)

data class WatchSummary(
    val signedOut: Boolean,
    val teamNumber: Int,
    val event: String?,
    val matches: List<WatchMatch>,
    /** When the phone made this summary (epoch seconds), 0 if unknown. */
    val generatedAt: Long = 0,
    /** The whole summary, for the sections below (predictor, assignments, battery, checklist, rankings, chat, scout). */
    val raw: JSONObject? = null,
) {
    /**
     * Whether this user may have [kind] (a widget name such as "predictor", or "scout"). The phone works this out
     * from the user's role (WearRelay.kt) and sends only allowed sections. A phone app too old to say allows only
     * the match tiles it always sent.
     */
    fun allowed(kind: String): Boolean {
        if (signedOut || teamNumber == 0) return false
        val access = raw?.optJSONObject("allowed") ?: return kind == "next_match" || kind == "schedule"
        return access.optBoolean(kind, false)
    }

    /** A section of the summary, only when this user may have it. */
    fun section(kind: String): JSONObject? = if (allowed(kind)) raw?.optJSONObject(kind) else null

    val pendingUploads: Int get() = raw?.optInt("pendingUploads", 0) ?: 0

    /** Upcoming matches that haven't been played and haven't started more than 3 minutes ago. */
    fun upcoming(nowSeconds: Long): List<WatchMatch> = matches.filter { !it.played && (it.start == 0L || it.start + 180 > nowSeconds) }

    /** Our next match that hasn't started more than 3 minutes ago (the phone's list can be up to 15 minutes old). */
    fun next(nowSeconds: Long): WatchMatch? = upcoming(nowSeconds).firstOrNull()

    companion object {
        val EMPTY = WatchSummary(false, 0, null, emptyList())

        fun parse(json: String?): WatchSummary {
            val o = runCatching { JSONObject(json ?: return EMPTY) }.getOrNull() ?: return EMPTY
            if (o.optBoolean("signedOut")) return WatchSummary(true, 0, null, emptyList())
            val arr = o.optJSONArray("matches")
            val list = (0 until (arr?.length() ?: 0)).mapNotNull { i ->
                val m = arr!!.optJSONObject(i) ?: return@mapNotNull null
                fun strs(k: String) = m.optJSONArray(k)?.let { a -> (0 until a.length()).map { a.optString(it) } }.orEmpty()
                fun intOrNull(k: String) = if (m.has(k) && !m.isNull(k)) m.optInt(k) else null
                WatchMatch(
                    label = m.optString("label"),
                    alliance = m.optString("alliance"),
                    start = m.optLong("start"),
                    partners = strs("partners"),
                    opponents = strs("opponents"),
                    played = m.optBoolean("played", false),
                    redScore = intOrNull("redScore"),
                    blueScore = intOrNull("blueScore"),
                )
            }
            return WatchSummary(false, o.optInt("teamNumber"), o.optString("event").takeIf { it.isNotEmpty() }, list, o.optLong("generatedAt"), o)
        }
    }
}

/** What the phone last sent, plus the hello / bye messages that keep the phone sending. */
object WatchStore {
    private const val FILE = "obsidian_wear"
    private const val JSON = "summary"
    private const val TILE_ON = "tile_on" // the next-match tile, from before there were several tiles
    private const val TILES = "tiles"
    private const val REMINDERS = "reminders"
    private const val COMPLICATIONS = "complications"

    private fun prefs(c: Context) = c.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun summary(c: Context) = WatchSummary.parse(prefs(c).getString(JSON, null))

    fun save(c: Context, json: String) {
        prefs(c).edit().putString(JSON, json).apply()
        WatchAccessGate.apply(c, summary(c))
        redraw(c)
        MatchReminder.schedule(c)
        listener?.invoke()
    }

    /** Set by the open app screen so it redraws when the phone sends something new. */
    @Volatile var listener: (() -> Unit)? = null

    /** Redraws every tile and complication from the stored summary. */
    fun redraw(c: Context) {
        val updater = TileService.getUpdater(c)
        WatchAccessGate.tiles.forEach { (cls, _) -> runCatching { updater.requestUpdate(cls) } }
        WatchAccessGate.complications.forEach { (cls, _) ->
            runCatching { ComplicationDataSourceUpdateRequester.create(c, ComponentName(c, cls)).requestUpdateAll() }
        }
    }

    /** [tile] names the tile ("next", "schedule"); the phone keeps sending while any tile or complication is in use. */
    fun tileAdded(c: Context, tile: String, on: Boolean) {
        val tiles = prefs(c).getStringSet(TILES, emptySet())!!.toMutableSet()
        if (on) tiles += tile else tiles -= tile
        prefs(c).edit().putStringSet(TILES, tiles).remove(TILE_ON).apply()
        sayHelloOrBye(c)
    }

    fun remindersOn(c: Context) = prefs(c).getBoolean(REMINDERS, false)

    fun setReminders(c: Context, on: Boolean) {
        prefs(c).edit().putBoolean(REMINDERS, on).apply()
        MatchReminder.schedule(c)
        sayHelloOrBye(c) // reminders need fresh times from the phone too
    }

    /** Asks the phone to send its latest summary now (the open app's Refresh button). */
    fun requestRefresh(c: Context) {
        val app = c.applicationContext
        Wearable.getNodeClient(app).connectedNodes.addOnSuccessListener { nodes ->
            nodes.forEach { Wearable.getMessageClient(app).sendMessage(it.id, "/obsidianscout/refresh", ByteArray(0)) }
        }
        pullLatest(app)
    }

    /** Whether the phone is connected right now. */
    fun phoneConnected(c: Context, done: (Boolean) -> Unit) {
        Wearable.getNodeClient(c.applicationContext).connectedNodes
            .addOnSuccessListener { done(it.isNotEmpty()) }
            .addOnFailureListener { done(false) }
    }

    fun complication(c: Context, id: Int, on: Boolean) {
        val ids = prefs(c).getStringSet(COMPLICATIONS, emptySet())!!.toMutableSet()
        if (on) ids += "$id" else ids -= "$id"
        prefs(c).edit().putStringSet(COMPLICATIONS, ids).apply()
        sayHelloOrBye(c)
    }

    private fun sayHelloOrBye(c: Context) {
        val p = prefs(c)
        val inUse = p.getBoolean(TILE_ON, false) || p.getStringSet(TILES, emptySet())!!.isNotEmpty() ||
            p.getStringSet(COMPLICATIONS, emptySet())!!.isNotEmpty() || p.getBoolean(REMINDERS, false)
        val path = if (inUse) "/obsidianscout/hello" else "/obsidianscout/bye"
        val app = c.applicationContext
        Wearable.getNodeClient(app).connectedNodes.addOnSuccessListener { nodes ->
            nodes.forEach { Wearable.getMessageClient(app).sendMessage(it.id, path, ByteArray(0)) }
        }
        // Pick up whatever the phone already sent before this watch asked.
        if (inUse) pullLatest(app)
    }

    private fun pullLatest(app: Context) {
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
