package com.obsidianscout.obsidianscout_app.wear

import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationText
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.CountDownTimeReference
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.RangedValueComplicationData
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.data.TimeDifferenceComplicationText
import androidx.wear.watchface.complications.data.TimeDifferenceStyle
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import androidx.wear.watchface.complications.datasource.SuspendingComplicationDataSourceService
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import java.time.Instant

/** Tap action for every complication: opens the app. */
internal fun openAppIntent(c: Context, section: String? = null): PendingIntent = PendingIntent.getActivity(
    c, section?.hashCode() ?: 0,
    Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK).apply { section?.let { putExtra(MainActivity.EXTRA_SECTION, it) } },
    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
)

/** Complication: next match label, with a live countdown the watch face keeps ticking on its own. */
class NextMatchComplicationService : SuspendingComplicationDataSourceService() {
    private fun plain(s: String) = PlainComplicationText.Builder(s).build()

    private fun build(type: ComplicationType, label: String, start: Long, opponents: String): ComplicationData? {
        val countdown: ComplicationText = if (start > 0)
            TimeDifferenceComplicationText.Builder(TimeDifferenceStyle.SHORT_SINGLE_UNIT, CountDownTimeReference(Instant.ofEpochSecond(start))).build()
        else plain("")
        val desc = plain("Next match $label")
        val tap = openAppIntent(this, "matches")
        return when (type) {
            ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(plain(label), desc).setTitle(countdown).setTapAction(tap).build()
            ComplicationType.LONG_TEXT -> LongTextComplicationData.Builder(plain(if (opponents.isEmpty()) label else "$label vs $opponents"), desc)
                .setTitle(countdown).setTapAction(tap).build()
            // The ring fills over the last hour before the match. It's set when drawn; the watch asks again every
            // 5 minutes (UPDATE_PERIOD_SECONDS), so it moves in 5-minute steps.
            ComplicationType.RANGED_VALUE -> {
                val minsLeft = if (start > 0) ((start - System.currentTimeMillis() / 1000) / 60f).coerceIn(0f, 60f) else 60f
                RangedValueComplicationData.Builder(60f - minsLeft, 0f, 60f, desc)
                    .setText(plain(label)).setTitle(countdown).setTapAction(tap).build()
            }
            else -> null
        }
    }

    override fun getPreviewData(type: ComplicationType) = build(type, "Q12", 0, "254 1678 118")

    override suspend fun onComplicationRequest(request: ComplicationRequest): ComplicationData? {
        val s = WatchStore.summary(this)
        val m = s.next(System.currentTimeMillis() / 1000)
        return when {
            s.signedOut || s.teamNumber == 0 -> build(request.complicationType, "--", 0, "")
            m == null -> build(request.complicationType, "Done", 0, "")
            else -> build(request.complicationType, m.label, m.start, m.opponents.joinToString(" "))
        }
    }

    override fun onComplicationActivated(complicationInstanceId: Int, type: ComplicationType) =
        WatchStore.complication(this, complicationInstanceId, true)

    override fun onComplicationDeactivated(complicationInstanceId: Int) =
        WatchStore.complication(this, complicationInstanceId, false)
}
