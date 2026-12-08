package com.obsidianscout.obsidianscout_app.wear

import androidx.wear.protolayout.ColorBuilders.argb
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.tiles.EventBuilders
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileService
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.roundToInt

internal fun JSONArray?.objects(): List<JSONObject> = if (this == null) emptyList() else (0 until length()).mapNotNull { optJSONObject(it) }
internal fun JSONArray?.strings(): List<String> = if (this == null) emptyList() else (0 until length()).map { optString(it) }

/**
 * Base for the info tiles: each draws one section of the phone's summary, and says so when the user's role doesn't
 * include it (WatchAccessGate normally removes such a tile first). Tap opens the app at that section.
 */
abstract class InfoTileService(private val kind: String, private val title: String) : TileService() {
    protected val green = argb(0xFF46A758.toInt())
    protected val amber = argb(0xFFF5A524.toInt())

    protected fun col() = LayoutElementBuilders.Column.Builder().setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
    protected fun gap(h: Float = 4f) = LayoutElementBuilders.Spacer.Builder().setHeight(dp(h)).build()

    /** Draws [section] into [c]. */
    protected abstract fun body(c: LayoutElementBuilders.Column.Builder, section: JSONObject, s: WatchSummary, now: Long)

    private fun layout(): LayoutElementBuilders.LayoutElement {
        val s = WatchStore.summary(this)
        val now = System.currentTimeMillis() / 1000
        val c = col()
        c.addContent(TileKit.text(title, 12f, TileKit.muted, maxLines = 1))
        val section = s.section(kind)
        when {
            s.signedOut -> c.addContent(TileKit.text("Sign in on your phone", 14f, TileKit.white))
            s.teamNumber == 0 -> c.addContent(TileKit.text("Open Obsidian Scout on your phone", 14f, TileKit.white))
            !s.allowed(kind) -> c.addContent(TileKit.text("Not available for your role", 14f, TileKit.white))
            section == null -> c.addContent(TileKit.text("Nothing yet", 15f, TileKit.white))
            else -> body(c, section, s, now)
        }
        return TileKit.frame(packageName, c.build(), kind)
    }

    override fun onTileRequest(requestParams: RequestBuilders.TileRequest) = TileKit.tile(layout())
    override fun onTileResourcesRequest(requestParams: RequestBuilders.ResourcesRequest) = TileKit.resources()
    override fun onTileAddEvent(requestParams: EventBuilders.TileAddEvent) = WatchStore.tileAdded(this, kind, true)
    override fun onTileEnterEvent(requestParams: EventBuilders.TileEnterEvent) = WatchStore.tileAdded(this, kind, true)
    override fun onTileRemoveEvent(requestParams: EventBuilders.TileRemoveEvent) = WatchStore.tileAdded(this, kind, false)
}

/** Predicted score of the match that's up, and our chance of winning. */
class PredictorTileService : InfoTileService("predictor", "Predictor") {
    override fun body(c: LayoutElementBuilders.Column.Builder, section: JSONObject, s: WatchSummary, now: Long) {
        c.addContent(TileKit.text(section.optString("label"), 16f, TileKit.white, bold = true, maxLines = 1))
        c.addContent(gap())
        c.addContent(
            LayoutElementBuilders.Row.Builder()
                .addContent(TileKit.text("${section.optDouble("red", 0.0).roundToInt()}", 26f, TileKit.red, bold = true, maxLines = 1))
                .addContent(LayoutElementBuilders.Spacer.Builder().setWidth(dp(10f)).build())
                .addContent(TileKit.text("${section.optDouble("blue", 0.0).roundToInt()}", 26f, TileKit.blue, bold = true, maxLines = 1))
                .build()
        )
        Predict.winChance(section)?.let { (pct, color) -> c.addContent(TileKit.text("$pct% to win", 14f, if (color) green else amber)) }
    }
}

/** Shared predictor math for the tile and the app screen. */
internal object Predict {
    /** Our win chance in percent and whether it's at least even; null when the phone didn't say. */
    fun winChance(p: JSONObject): Pair<Int, Boolean>? {
        if (p.isNull("redWinProb") || !p.has("redWinProb")) return null
        val red = p.optDouble("redWinProb")
        val ours = when (p.optString("alliance")) {
            "red" -> red
            "blue" -> 1 - red
            else -> return null
        }
        val pct = (ours * 100).roundToInt()
        return pct to (pct >= 50)
    }
}

/** My scouting assignments: how many are left and the next few. */
class AssignmentsTileService : InfoTileService("assignments", "My assignments") {
    override fun body(c: LayoutElementBuilders.Column.Builder, section: JSONObject, s: WatchSummary, now: Long) {
        val remaining = section.optInt("remaining")
        c.addContent(TileKit.text(if (remaining == 1) "1 left" else "$remaining left", 18f, TileKit.white, bold = true))
        section.optJSONArray("upcoming").objects().take(3).forEach { a ->
            c.addContent(gap(2f))
            val team = a.optInt("team").takeIf { it > 0 }?.let { " · $it" }.orEmpty()
            val color = when (a.optString("alliance")) { "red" -> TileKit.red; "blue" -> TileKit.blue; else -> TileKit.white }
            c.addContent(TileKit.text(a.optString("label") + team, 14f, color, maxLines = 1))
        }
        val pit = section.optInt("pitOpen")
        if (pit > 0) c.addContent(TileKit.text("$pit pit to do", 12f, TileKit.muted))
    }
}

/** Which battery goes in for the next matches. */
class BatteryTileService : InfoTileService("battery", "Batteries") {
    override fun body(c: LayoutElementBuilders.Column.Builder, section: JSONObject, s: WatchSummary, now: Long) {
        val slots = section.optJSONArray("slots").objects()
        if (slots.isEmpty()) {
            c.addContent(TileKit.text("No matches to plan", 14f, TileKit.white))
            return
        }
        val first = slots.first()
        c.addContent(TileKit.text(first.optString("label"), 13f, TileKit.muted, maxLines = 1))
        c.addContent(TileKit.text(first.optString("battery").ifEmpty { "Not set" }, 24f, TileKit.white, bold = true, maxLines = 1))
        slots.drop(1).take(2).forEach {
            c.addContent(TileKit.text("${it.optString("label")}: ${it.optString("battery").ifEmpty { "-" }}", 13f, TileKit.muted, maxLines = 1))
        }
    }
}

/** The match checklist that's due now: progress per list. */
class ChecklistTileService : InfoTileService("checklist", "Checklist") {
    override fun body(c: LayoutElementBuilders.Column.Builder, section: JSONObject, s: WatchSummary, now: Long) {
        section.optString("match").takeIf { it.isNotEmpty() }?.let { c.addContent(TileKit.text(it, 14f, TileKit.white, bold = true, maxLines = 1)) }
        val lists = section.optJSONArray("lists").objects()
        if (lists.isEmpty()) c.addContent(TileKit.text("Nothing due", 14f, TileKit.white))
        lists.take(3).forEach { l ->
            val done = l.optInt("done")
            val total = l.optInt("total")
            c.addContent(gap(2f))
            c.addContent(TileKit.text("${l.optString("title")}  $done/$total", 13f, if (total > 0 && done >= total) green else TileKit.white, maxLines = 1))
        }
    }
}

/** Our rank (and projected rank) and record. */
class RankingsTileService : InfoTileService("rankings", "Rankings") {
    override fun body(c: LayoutElementBuilders.Column.Builder, section: JSONObject, s: WatchSummary, now: Long) {
        val ours = section.optJSONObject("ours")
        if (ours == null) {
            c.addContent(TileKit.text("Not ranked yet", 14f, TileKit.white))
            return
        }
        val rank = ours.optInt("rank")
        c.addContent(TileKit.text(if (rank > 0) "#$rank" else "-", 30f, TileKit.white, bold = true, maxLines = 1))
        val projected = ours.optInt("projected")
        if (projected > 0 && !section.optBoolean("qualsComplete")) c.addContent(TileKit.text("Projected #$projected", 13f, TileKit.muted))
        c.addContent(TileKit.text("${ours.optString("record")}  ·  ${"%.1f".format(ours.optDouble("rp", 0.0))} RP", 13f, TileKit.white, maxLines = 1))
        if (!section.optBoolean("official")) c.addContent(TileKit.text("Unofficial", 11f, TileKit.muted, maxLines = 1))
    }
}

/** Unread team chat. */
class ChatTileService : InfoTileService("chat", "Team chat") {
    override fun body(c: LayoutElementBuilders.Column.Builder, section: JSONObject, s: WatchSummary, now: Long) {
        val unread = section.optInt("unread")
        c.addContent(TileKit.text(if (unread == 0) "All read" else "$unread unread", 20f, TileKit.white, bold = true))
        val mentions = section.optInt("mentions")
        if (mentions > 0) c.addContent(TileKit.text(if (mentions == 1) "1 mention" else "$mentions mentions", 13f, amber))
        section.optJSONArray("groups").objects().take(3).forEach {
            c.addContent(TileKit.text("${it.optString("group")}  ${it.optInt("unread")}", 12f, TileKit.muted, maxLines = 1))
        }
    }
}
