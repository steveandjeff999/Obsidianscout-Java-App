package com.obsidianscout.obsidianscout_app.wear

import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import androidx.wear.watchface.complications.datasource.SuspendingComplicationDataSourceService

/**
 * Base for small text complications drawn from one section of the phone's summary. Shows "--" when the user's
 * role doesn't include it (WatchAccessGate normally removes the complication first). Tap opens the app there.
 */
abstract class InfoComplicationService(private val kind: String, private val slot: Int) : SuspendingComplicationDataSourceService() {
    private fun plain(s: String) = PlainComplicationText.Builder(s).build()

    /** Short value, its title, and the long form; from the section, or null for "nothing to show". */
    protected abstract fun values(s: WatchSummary): Triple<String, String, String>?

    protected abstract val preview: Triple<String, String, String>

    private fun build(type: ComplicationType, v: Triple<String, String, String>): ComplicationData? {
        val (short, title, long) = v
        val tap = openAppIntent(this, kind)
        return when (type) {
            ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(plain(short), plain(long)).setTitle(plain(title)).setTapAction(tap).build()
            ComplicationType.LONG_TEXT -> LongTextComplicationData.Builder(plain(long), plain(long)).setTapAction(tap).build()
            else -> null
        }
    }

    override fun getPreviewData(type: ComplicationType) = build(type, preview)

    override suspend fun onComplicationRequest(request: ComplicationRequest): ComplicationData? {
        val s = WatchStore.summary(this)
        val v = if (s.allowed(kind)) values(s) else null
        return build(request.complicationType, v ?: Triple("--", "", "Nothing to show"))
    }

    // Each kind keeps its own ids, so one face's slots never count for another kind.
    override fun onComplicationActivated(complicationInstanceId: Int, type: ComplicationType) =
        WatchStore.complication(this, complicationInstanceId * 8 + slot, true)

    override fun onComplicationDeactivated(complicationInstanceId: Int) =
        WatchStore.complication(this, complicationInstanceId * 8 + slot, false)
}

/** Our rank. */
class RankComplicationService : InfoComplicationService("rankings", 1) {
    override val preview = Triple("#4", "rank", "Rank #4 (8-2-0)")
    override fun values(s: WatchSummary): Triple<String, String, String>? {
        val ours = s.section("rankings")?.optJSONObject("ours") ?: return null
        val rank = ours.optInt("rank").takeIf { it > 0 } ?: return null
        return Triple("#$rank", "rank", "Rank #$rank (${ours.optString("record")})")
    }
}

/** Unread team chat messages. */
class ChatComplicationService : InfoComplicationService("chat", 2) {
    override val preview = Triple("3", "chat", "3 unread, 1 mention")
    override fun values(s: WatchSummary): Triple<String, String, String>? {
        val c = s.section("chat") ?: return null
        val unread = c.optInt("unread")
        val mentions = c.optInt("mentions")
        return Triple("$unread", if (mentions > 0) "@$mentions" else "chat", if (mentions > 0) "$unread unread, $mentions mentions" else "$unread unread")
    }
}

/** Scouting assignments still to do. */
class AssignmentsComplicationService : InfoComplicationService("assignments", 3) {
    override val preview = Triple("2", "to do", "2 assignments, next Q14")
    override fun values(s: WatchSummary): Triple<String, String, String>? {
        val a = s.section("assignments") ?: return null
        val remaining = a.optInt("remaining")
        val next = a.optJSONArray("upcoming").objects().firstOrNull()?.optString("label")?.takeIf { it.isNotEmpty() }
        return Triple("$remaining", "to do", if (next != null) "$remaining assignments, next $next" else "$remaining assignments")
    }
}
