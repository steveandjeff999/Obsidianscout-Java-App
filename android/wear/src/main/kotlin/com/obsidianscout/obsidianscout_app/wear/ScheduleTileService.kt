package com.obsidianscout.obsidianscout_app.wear

import androidx.wear.protolayout.ActionBuilders
import androidx.wear.protolayout.ColorBuilders.ColorProp
import androidx.wear.protolayout.ColorBuilders.argb
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.DimensionBuilders.sp
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.ModifiersBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import androidx.wear.tiles.EventBuilders
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.tiles.TileService
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture

/** Shared look for the tiles: colors, text, and a tap that opens the app. */
internal object TileKit {
    val white = argb(0xFFFFFFFF.toInt())
    val muted = argb(0xFFB0B0B0.toInt())
    val red = argb(0xFFE5484D.toInt())
    val blue = argb(0xFF3E8EF7.toInt())

    fun allianceColor(alliance: String) = if (alliance == "blue") blue else red

    fun text(s: String, size: Float, color: ColorProp, bold: Boolean = false, maxLines: Int = 2) =
        LayoutElementBuilders.Text.Builder()
            .setText(s)
            .setMaxLines(maxLines)
            .setFontStyle(
                LayoutElementBuilders.FontStyle.Builder()
                    .setSize(sp(size))
                    .setColor(color)
                    .setWeight(if (bold) LayoutElementBuilders.FONT_WEIGHT_BOLD else LayoutElementBuilders.FONT_WEIGHT_NORMAL)
                    .build()
            )
            .build()

    /** Pads [content], fills the tile, and opens the app (at [section], if given) when tapped. */
    fun frame(packageName: String, content: LayoutElementBuilders.LayoutElement, section: String? = null): LayoutElementBuilders.LayoutElement {
        val open = ModifiersBuilders.Clickable.Builder()
            .setId("open_${section ?: "home"}")
            .setOnClick(
                ActionBuilders.LaunchAction.Builder()
                    .setAndroidActivity(
                        ActionBuilders.AndroidActivity.Builder()
                            .setPackageName(packageName)
                            .setClassName(MainActivity::class.java.name)
                            .apply { if (section != null) addKeyToExtraMapping(MainActivity.EXTRA_SECTION, ActionBuilders.AndroidStringExtra.Builder().setValue(section).build()) }
                            .build()
                    )
                    .build()
            )
            .build()
        return LayoutElementBuilders.Box.Builder()
            .setWidth(expand())
            .setHeight(expand())
            .setModifiers(ModifiersBuilders.Modifiers.Builder().setClickable(open).build())
            .addContent(
                LayoutElementBuilders.Box.Builder()
                    .setModifiers(
                        ModifiersBuilders.Modifiers.Builder()
                            .setPadding(ModifiersBuilders.Padding.Builder().setAll(dp(14f)).build())
                            .build()
                    )
                    .addContent(content)
                    .build()
            )
            .build()
    }

    fun tile(layout: LayoutElementBuilders.LayoutElement): ListenableFuture<TileBuilders.Tile> =
        Futures.immediateFuture(
            TileBuilders.Tile.Builder()
                .setResourcesVersion("1")
                // Countdowns are worked out when drawn, so redraw every minute while the tile is visible.
                .setFreshnessIntervalMillis(60_000)
                .setTileTimeline(TimelineBuilders.Timeline.fromLayoutElement(layout))
                .build()
        )

    fun resources(): ListenableFuture<ResourceBuilders.Resources> =
        Futures.immediateFuture(ResourceBuilders.Resources.Builder().setVersion("1").build())
}

/** Tile: our next three matches, each with its alliance color and countdown. */
class ScheduleTileService : TileService() {
    private fun layout(): LayoutElementBuilders.LayoutElement {
        val s = WatchStore.summary(this)
        val now = System.currentTimeMillis() / 1000
        val col = LayoutElementBuilders.Column.Builder().setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
        val upcoming = s.matches.filter { it.start == 0L || it.start + 180 > now }.take(3)
        when {
            s.signedOut -> col.addContent(TileKit.text("Sign in on your phone", 14f, TileKit.white))
            s.teamNumber == 0 -> col.addContent(TileKit.text("Open Obsidian Scout on your phone", 14f, TileKit.white))
            upcoming.isEmpty() -> {
                col.addContent(TileKit.text("Team ${s.teamNumber}", 13f, TileKit.muted))
                col.addContent(TileKit.text("No more matches", 16f, TileKit.white, bold = true))
            }
            else -> {
                col.addContent(TileKit.text("Team ${s.teamNumber} schedule", 12f, TileKit.muted, maxLines = 1))
                upcoming.forEach { m ->
                    col.addContent(
                        LayoutElementBuilders.Spacer.Builder().setHeight(dp(4f)).build()
                    )
                    col.addContent(
                        LayoutElementBuilders.Row.Builder()
                            .setVerticalAlignment(LayoutElementBuilders.VERTICAL_ALIGN_CENTER)
                            .addContent(TileKit.text(m.label, 16f, TileKit.allianceColor(m.alliance), bold = true, maxLines = 1))
                            .addContent(LayoutElementBuilders.Spacer.Builder().setWidth(dp(8f)).build())
                            .addContent(TileKit.text(WatchStore.countdown(m.start, now), 14f, TileKit.white, maxLines = 1))
                            .build()
                    )
                }
            }
        }
        return TileKit.frame(packageName, col.build(), "schedule")
    }

    override fun onTileRequest(requestParams: RequestBuilders.TileRequest) = TileKit.tile(layout())
    override fun onTileResourcesRequest(requestParams: RequestBuilders.ResourcesRequest) = TileKit.resources()
    override fun onTileAddEvent(requestParams: EventBuilders.TileAddEvent) = WatchStore.tileAdded(this, "schedule", true)
    override fun onTileEnterEvent(requestParams: EventBuilders.TileEnterEvent) = WatchStore.tileAdded(this, "schedule", true)
    override fun onTileRemoveEvent(requestParams: EventBuilders.TileRemoveEvent) = WatchStore.tileAdded(this, "schedule", false)
}
