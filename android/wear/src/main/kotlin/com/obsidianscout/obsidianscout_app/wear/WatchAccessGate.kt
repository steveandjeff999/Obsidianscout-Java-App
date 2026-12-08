package com.obsidianscout.obsidianscout_app.wear

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager

/**
 * Role locking on the watch, the same way the phone does it for home-screen widgets (WidgetAccessGate): each tile
 * and complication is a manifest component, and this turns it on or off to match what the user's role allows (the
 * `allowed` map the phone sends). A turned-off tile or complication leaves the watch's picker, and one already
 * added goes away. The app screen hides the same sections.
 */
object WatchAccessGate {
    /** Tile services and the widget each needs. */
    val tiles: List<Pair<Class<out androidx.wear.tiles.TileService>, String>> = listOf(
        NextMatchTileService::class.java to "next_match",
        ScheduleTileService::class.java to "schedule",
        PredictorTileService::class.java to "predictor",
        AssignmentsTileService::class.java to "assignments",
        BatteryTileService::class.java to "battery",
        ChecklistTileService::class.java to "checklist",
        RankingsTileService::class.java to "rankings",
        ChatTileService::class.java to "chat",
    )

    /** Complication services and the widget each needs. */
    val complications: List<Pair<Class<*>, String>> = listOf(
        NextMatchComplicationService::class.java to "next_match",
        MatchesLeftComplicationService::class.java to "schedule",
        RankComplicationService::class.java to "rankings",
        ChatComplicationService::class.java to "chat",
        AssignmentsComplicationService::class.java to "assignments",
    )

    /** Signing out leaves things as they are (they say "sign in"); the next account's access decides what stays. */
    fun apply(context: Context, summary: WatchSummary) {
        if (summary.signedOut || summary.teamNumber == 0) return
        val pm = context.packageManager
        for ((cls, kind) in tiles.map { it.first as Class<*> to it.second } + complications) {
            val component = ComponentName(context, cls)
            val want = if (summary.allowed(kind)) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            val current = pm.getComponentEnabledSetting(component)
            // DEFAULT means "as the manifest says": compare against what that is.
            val isOn = when (current) {
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
                PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> runCatching {
                    pm.getServiceInfo(component, PackageManager.MATCH_DISABLED_COMPONENTS).enabled
                }.getOrDefault(false)
                else -> false
            }
            val wantOn = want == PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            if (isOn != wantOn) runCatching { pm.setComponentEnabledSetting(component, want, PackageManager.DONT_KILL_APP) }
        }
    }
}
