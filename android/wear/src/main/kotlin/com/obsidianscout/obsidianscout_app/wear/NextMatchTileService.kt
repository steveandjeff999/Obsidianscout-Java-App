package com.obsidianscout.obsidianscout_app.wear

import androidx.wear.protolayout.ColorBuilders.argb
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.DimensionBuilders.sp
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import androidx.wear.tiles.EventBuilders
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.tiles.TileService
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture

/** Tile: our next match, its countdown, alliance color and the other five teams. */
class NextMatchTileService : TileService() {
    private val white = argb(0xFFFFFFFF.toInt())
    private val muted = argb(0xFFB0B0B0.toInt())
    private val red = argb(0xFFE5484D.toInt())
    private val blue = argb(0xFF3E8EF7.toInt())

    private fun text(s: String, size: Float, color: androidx.wear.protolayout.ColorBuilders.ColorProp, bold: Boolean = false) =
        LayoutElementBuilders.Text.Builder()
            .setText(s)
            .setMaxLines(2)
            .setFontStyle(
                LayoutElementBuilders.FontStyle.Builder()
                    .setSize(sp(size))
                    .setColor(color)
                    .setWeight(if (bold) LayoutElementBuilders.FONT_WEIGHT_BOLD else LayoutElementBuilders.FONT_WEIGHT_NORMAL)
                    .build()
            )
            .build()

    private fun layout(): LayoutElementBuilders.LayoutElement {
        val s = WatchStore.summary(this)
        val now = System.currentTimeMillis() / 1000
        val col = LayoutElementBuilders.Column.Builder().setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
        val m = s.next(now)
        when {
            s.signedOut -> col.addContent(text("Sign in on your phone", 14f, white))
            s.teamNumber == 0 -> col.addContent(text("Open Obsidian Scout on your phone", 14f, white))
            m == null -> {
                col.addContent(text("Team ${s.teamNumber}", 14f, muted))
                col.addContent(text("No more matches", 16f, white, bold = true))
            }
            else -> {
                col.addContent(text(s.event ?: "Team ${s.teamNumber}", 12f, muted))
                col.addContent(text(m.label, 22f, if (m.alliance == "blue") blue else red, bold = true))
                col.addContent(text(WatchStore.countdown(m.start, now), 16f, white))
                if (m.partners.isNotEmpty()) col.addContent(text("With " + m.partners.joinToString(" "), 12f, white))
                if (m.opponents.isNotEmpty()) col.addContent(text("vs " + m.opponents.joinToString(" "), 12f, muted))
            }
        }
        return LayoutElementBuilders.Box.Builder()
            .setWidth(expand())
            .setHeight(expand())
            .addContent(
                LayoutElementBuilders.Box.Builder()
                    .setModifiers(
                        androidx.wear.protolayout.ModifiersBuilders.Modifiers.Builder()
                            .setPadding(androidx.wear.protolayout.ModifiersBuilders.Padding.Builder().setAll(dp(12f)).build())
                            .build()
                    )
                    .addContent(col.build())
                    .build()
            )
            .build()
    }

    override fun onTileRequest(requestParams: RequestBuilders.TileRequest): ListenableFuture<TileBuilders.Tile> =
        Futures.immediateFuture(
            TileBuilders.Tile.Builder()
                .setResourcesVersion("1")
                // The countdown is worked out when drawn, so redraw every minute while the tile is visible.
                .setFreshnessIntervalMillis(60_000)
                .setTileTimeline(TimelineBuilders.Timeline.fromLayoutElement(layout()))
                .build()
        )

    override fun onTileResourcesRequest(requestParams: RequestBuilders.ResourcesRequest): ListenableFuture<ResourceBuilders.Resources> =
        Futures.immediateFuture(ResourceBuilders.Resources.Builder().setVersion("1").build())

    override fun onTileAddEvent(requestParams: EventBuilders.TileAddEvent) = WatchStore.tileAdded(this, true)
    override fun onTileEnterEvent(requestParams: EventBuilders.TileEnterEvent) = WatchStore.tileAdded(this, true)
    override fun onTileRemoveEvent(requestParams: EventBuilders.TileRemoveEvent) = WatchStore.tileAdded(this, false)
}
