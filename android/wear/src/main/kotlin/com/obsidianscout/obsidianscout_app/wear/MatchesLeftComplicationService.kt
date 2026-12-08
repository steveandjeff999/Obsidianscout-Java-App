package com.obsidianscout.obsidianscout_app.wear

import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import androidx.wear.watchface.complications.datasource.SuspendingComplicationDataSourceService

/**
 * Complication: how many of our matches the phone knows are still to come, and which alliance we're on next.
 * The phone sends up to three, so "3+" means three or more.
 */
class MatchesLeftComplicationService : SuspendingComplicationDataSourceService() {
    private fun plain(s: String) = PlainComplicationText.Builder(s).build()

    private fun build(type: ComplicationType, count: String, alliance: String): ComplicationData? {
        val desc = plain("$count matches left")
        val tap = openAppIntent(this, "schedule")
        return when (type) {
            ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(plain(count), desc)
                .setTitle(plain("left")).setTapAction(tap).build()
            ComplicationType.LONG_TEXT -> LongTextComplicationData.Builder(
                plain(if (alliance.isEmpty()) "$count matches left" else "$count left, next on $alliance"), desc,
            ).setTapAction(tap).build()
            else -> null
        }
    }

    override fun getPreviewData(type: ComplicationType) = build(type, "3+", "Red")

    override suspend fun onComplicationRequest(request: ComplicationRequest): ComplicationData? {
        val s = WatchStore.summary(this)
        val now = System.currentTimeMillis() / 1000
        if (s.signedOut || s.teamNumber == 0) return build(request.complicationType, "--", "")
        val left = s.matches.count { it.start == 0L || it.start + 180 > now }
        val alliance = when (s.next(now)?.alliance) { "red" -> "Red"; "blue" -> "Blue"; else -> "" }
        return build(request.complicationType, if (left >= 3) "3+" else "$left", alliance)
    }

    override fun onComplicationActivated(complicationInstanceId: Int, type: ComplicationType) =
        WatchStore.complication(this, -complicationInstanceId - 1, true)

    override fun onComplicationDeactivated(complicationInstanceId: Int) =
        WatchStore.complication(this, -complicationInstanceId - 1, false)
}
