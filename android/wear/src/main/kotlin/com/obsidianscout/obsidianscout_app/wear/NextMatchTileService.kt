package com.obsidianscout.obsidianscout_app.wear

import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.tiles.EventBuilders
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileService

/** Tile: our next match, its countdown, alliance color and the other five teams. Tap opens the app. */
class NextMatchTileService : TileService() {
    private fun layout(): LayoutElementBuilders.LayoutElement {
        val s = WatchStore.summary(this)
        val now = System.currentTimeMillis() / 1000
        val col = LayoutElementBuilders.Column.Builder().setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
        val m = s.next(now)
        when {
            s.signedOut -> col.addContent(TileKit.text("Sign in on your phone", 14f, TileKit.white))
            s.teamNumber == 0 -> col.addContent(TileKit.text("Open Obsidian Scout on your phone", 14f, TileKit.white))
            m == null -> {
                col.addContent(TileKit.text("Team ${s.teamNumber}", 14f, TileKit.muted))
                col.addContent(TileKit.text("No more matches", 16f, TileKit.white, bold = true))
            }
            else -> {
                col.addContent(TileKit.text(s.event ?: "Team ${s.teamNumber}", 12f, TileKit.muted))
                col.addContent(TileKit.text(m.label, 22f, TileKit.allianceColor(m.alliance), bold = true))
                col.addContent(TileKit.text(WatchStore.countdown(m.start, now), 16f, TileKit.white))
                if (m.partners.isNotEmpty()) col.addContent(TileKit.text("With " + m.partners.joinToString(" "), 12f, TileKit.white))
                if (m.opponents.isNotEmpty()) col.addContent(TileKit.text("vs " + m.opponents.joinToString(" "), 12f, TileKit.muted))
            }
        }
        return TileKit.frame(packageName, col.build(), "matches")
    }

    override fun onTileRequest(requestParams: RequestBuilders.TileRequest) = TileKit.tile(layout())
    override fun onTileResourcesRequest(requestParams: RequestBuilders.ResourcesRequest) = TileKit.resources()
    override fun onTileAddEvent(requestParams: EventBuilders.TileAddEvent) = WatchStore.tileAdded(this, "next", true)
    override fun onTileEnterEvent(requestParams: EventBuilders.TileEnterEvent) = WatchStore.tileAdded(this, "next", true)
    override fun onTileRemoveEvent(requestParams: EventBuilders.TileRemoveEvent) = WatchStore.tileAdded(this, "next", false)
}
