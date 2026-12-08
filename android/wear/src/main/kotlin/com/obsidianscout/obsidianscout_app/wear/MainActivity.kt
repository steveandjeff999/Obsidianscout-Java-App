package com.obsidianscout.obsidianscout_app.wear

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.format.DateUtils
import android.widget.LinearLayout
import org.json.JSONObject
import java.util.Locale
import kotlin.math.roundToInt

/**
 * The watch app, opened from the app list, a tile or a complication. Home shows our next match and a button per
 * section the user's role allows: Scout a match, Matches, Assignments, Predictor, Batteries, Checklist, Rankings,
 * Team chat. Sections the role doesn't include aren't shown (the phone doesn't even send them). Also: refresh from
 * the phone, match reminders, and installing a waiting watch-app update.
 */
class MainActivity : Activity() {
    companion object {
        /** Opens straight at a section ("matches", "schedule", "predictor", ...). */
        const val EXTRA_SECTION = "section"
    }

    private lateinit var ui: WearUi
    private val handler = Handler(Looper.getMainLooper())
    private var phoneConnected: Boolean? = null
    private var refreshing = false
    /** The section on screen, or null for home. */
    private var section: String? = null

    private val tick = object : Runnable {
        override fun run() {
            render()
            handler.postDelayed(this, 30_000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ui = WearUi(this)
        ui.install()
        section = intent?.getStringExtra(EXTRA_SECTION)?.let { if (it == "schedule" || it == "next_match") "matches" else it }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        section = intent.getStringExtra(EXTRA_SECTION)?.let { if (it == "schedule" || it == "next_match") "matches" else it }
        render()
    }

    override fun onResume() {
        super.onResume()
        ui.scroll.requestFocus()
        WatchStore.listener = { runOnUiThread { refreshing = false; render() } }
        WatchStore.phoneConnected(this) { phoneConnected = it; render() }
        WatchScout.flush(this)
        handler.post(tick)
    }

    override fun onPause() {
        super.onPause()
        WatchStore.listener = null
        handler.removeCallbacks(tick)
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (section != null) {
            section = null
            render()
            ui.scroll.scrollTo(0, 0)
        } else {
            @Suppress("DEPRECATION") super.onBackPressed()
        }
    }

    private fun open(s: String) {
        section = s
        render()
        ui.scroll.scrollTo(0, 0)
    }

    private fun render() {
        val s = WatchStore.summary(this)
        val now = System.currentTimeMillis() / 1000
        ui.clear()
        val current = section
        // A section the role no longer includes falls back to home.
        if (current != null && !sectionAllowed(s, current)) section = null
        when (section) {
            null -> home(s, now)
            "matches" -> matches(s, now)
            "assignments" -> s.section("assignments")?.let { assignments(it) } ?: nothing("My assignments")
            "predictor" -> s.section("predictor")?.let { predictor(it) } ?: nothing("Predictor")
            "battery" -> s.section("battery")?.let { battery(it, now) } ?: nothing("Batteries")
            "checklist" -> s.section("checklist")?.let { checklist(it) } ?: nothing("Checklist")
            "rankings" -> s.section("rankings")?.let { rankings(it, s) } ?: nothing("Rankings")
            "chat" -> s.section("chat")?.let { chat(it) } ?: nothing("Team chat")
            else -> home(s, now)
        }
    }

    private fun sectionAllowed(s: WatchSummary, section: String) =
        if (section == "matches") s.allowed("schedule") || s.allowed("next_match") else s.allowed(section)

    private fun nothing(title: String) {
        ui.body.addView(ui.text(title, 15f, bold = true))
        ui.body.addView(ui.text("Nothing from the phone yet.", 13f, WearUi.MUTED))
    }

    private fun upcoming(s: WatchSummary, now: Long) = s.upcoming(now)

    // ---- Home ----

    private fun home(s: WatchSummary, now: Long) {
        when {
            s.signedOut -> {
                ui.body.addView(ui.text("Obsidian Scout", 16f, bold = true))
                ui.body.addView(ui.text("Sign in on your phone to use the watch app.", 13f, WearUi.MUTED))
            }
            s.teamNumber == 0 -> {
                ui.body.addView(ui.text("Obsidian Scout", 16f, bold = true))
                ui.body.addView(ui.text("Nothing from the phone yet. Open Obsidian Scout on your phone, then tap Refresh.", 13f, WearUi.MUTED))
            }
            else -> {
                ui.body.addView(ui.text(s.event ?: "Team ${s.teamNumber}", 12f, WearUi.MUTED))
                if (s.event != null) ui.body.addView(ui.text("Team ${s.teamNumber}", 12f, WearUi.MUTED))
                if (s.allowed("next_match") || s.allowed("schedule")) {
                    val next = upcoming(s, now).firstOrNull()
                    if (next == null) ui.body.addView(ui.text("No more matches", 16f, bold = true))
                    else nextCard(next, now, compact = true)
                }
                menu(s, now)
            }
        }

        ui.body.addView(ui.space(10))
        ui.body.addView(ui.button(if (refreshing) "Asking the phone…" else "Refresh from phone") {
            refreshing = true
            render()
            WatchStore.requestRefresh(this)
            WatchScout.flush(this)
            // The phone may have nothing new to send; stop showing "asking" after a while either way.
            handler.postDelayed({ if (refreshing) { refreshing = false; render() } }, 8_000)
        })

        if (s.allowed("next_match") || s.allowed("schedule")) {
            val on = WatchStore.remindersOn(this)
            ui.body.addView(ui.button(if (on) "Reminders: on" else "Reminders: off", if (on) WearUi.GREEN else WearUi.BUTTON) { toggleReminders(!on) })
            ui.body.addView(ui.text("Buzz 5 minutes before each of our matches", 11f, WearUi.MUTED))
        }

        if (WatchUpdate.apkFile(this).isFile) {
            ui.body.addView(ui.button("Install watch app update", WearUi.ACCENT) {
                startActivity(Intent(this, InstallUpdateActivity::class.java))
            })
        }

        ui.body.addView(ui.space(12))
        val lines = mutableListOf<String>()
        when (phoneConnected) {
            true -> lines += "Phone connected"
            false -> lines += "Phone not connected"
            null -> {}
        }
        s.generatedAt.takeIf { it > 0 }?.let {
            lines += "Updated " + DateUtils.getRelativeTimeSpanString(it * 1000, now * 1000, DateUtils.MINUTE_IN_MILLIS)
        }
        lines.forEach { ui.body.addView(ui.text(it, 11f, WearUi.MUTED)) }
        runCatching { packageManager.getPackageInfo(packageName, 0).versionName }.getOrNull()?.let {
            ui.body.addView(ui.text("Watch app $it", 11f, WearUi.MUTED))
        }
    }

    /** One button per section the role allows, with a hint of what's inside. */
    private fun menu(s: WatchSummary, now: Long) {
        ui.body.addView(ui.space(6))
        if (s.allowed("scout")) {
            val hasForm = WatchScout.form(this) != null
            ui.body.addView(ui.button("Scout a match", WearUi.ACCENT, enabled = hasForm) {
                startActivity(Intent(this, ScoutActivity::class.java))
            })
            if (!hasForm) ui.body.addView(ui.text("Open Scout on the phone once so it can send the form.", 11f, WearUi.MUTED))
            val waiting = WatchScout.waiting(this)
            if (waiting > 0) ui.body.addView(ui.text("$waiting entr${if (waiting == 1) "y" else "ies"} waiting for the phone", 11f, WearUi.AMBER))
            WatchScout.lastProblem(this)?.let { ui.body.addView(ui.text(it, 11f, WearUi.RED)) }
        }
        if (s.allowed("schedule") || s.allowed("next_match")) {
            val up = upcoming(s, now).size
            val count = if (up > 0) up else s.matches.size
            ui.body.addView(ui.button("Matches · $count") { open("matches") })
        }
        s.section("assignments")?.let { ui.body.addView(ui.button("My assignments · ${it.optInt("remaining")}") { open("assignments") }) }
        s.section("predictor")?.let { p ->
            val hint = Predict.winChance(p)?.let { " · ${it.first}%" }.orEmpty()
            ui.body.addView(ui.button("Predictor$hint") { open("predictor") })
        }
        s.section("battery")?.let { b ->
            val next = b.optJSONArray("slots").objects().firstOrNull()?.optString("battery")?.takeIf { it.isNotEmpty() }
            ui.body.addView(ui.button("Batteries" + (next?.let { " · $it" } ?: "")) { open("battery") })
        }
        s.section("checklist")?.let { c ->
            val lists = c.optJSONArray("lists").objects()
            val done = lists.sumOf { it.optInt("done") }
            val total = lists.sumOf { it.optInt("total") }
            ui.body.addView(ui.button("Checklist" + if (total > 0) " · $done/$total" else "") { open("checklist") })
        }
        s.section("rankings")?.let { r ->
            val rank = r.optJSONObject("ours")?.optInt("rank")?.takeIf { it > 0 }
            ui.body.addView(ui.button("Rankings" + (rank?.let { " · #$it" } ?: "")) { open("rankings") })
        }
        s.section("chat")?.let { c ->
            val unread = c.optInt("unread")
            ui.body.addView(ui.button("Team chat" + if (unread > 0) " · $unread" else "") { open("chat") })
        }
    }

    private fun nextCard(next: WatchMatch, now: Long, compact: Boolean) {
        val color = WearUi.allianceColor(next.alliance)
        val box = ui.card(color)
        box.addView(ui.text("Next match", 11f, WearUi.MUTED))
        box.addView(ui.text(next.label, if (compact) 22f else 26f, color, bold = true))
        WatchStore.countdown(next.start, now).takeIf { it.isNotEmpty() }?.let { box.addView(ui.text(it, 15f)) }
        if (!compact && next.start > 0) {
            box.addView(ui.text(DateUtils.formatDateTime(this, next.start * 1000, DateUtils.FORMAT_SHOW_TIME), 12f, WearUi.MUTED))
        }
        when (next.alliance) { "red" -> "Red alliance"; "blue" -> "Blue alliance"; else -> null }?.let { box.addView(ui.text(it, 12f, color)) }
        if (next.partners.isNotEmpty()) box.addView(ui.text("With " + next.partners.joinToString("  "), 13f))
        if (next.opponents.isNotEmpty()) box.addView(ui.text("vs " + next.opponents.joinToString("  "), 13f, WearUi.MUTED))
        ui.body.addView(box)
    }

    // ---- Sections ----

    private fun matches(s: WatchSummary, now: Long) {
        ui.body.addView(ui.text("Matches", 15f, bold = true))
        val up = upcoming(s, now)
        val played = s.matches.filter { it !in up }
        if (up.isEmpty() && played.isEmpty()) {
            ui.body.addView(ui.text("No matches synced yet.", 14f, WearUi.MUTED))
            return
        }
        if (up.isNotEmpty()) {
            nextCard(up.first(), now, compact = false)
            val later = up.drop(1)
            if (later.isNotEmpty()) {
                ui.body.addView(ui.space(8))
                ui.body.addView(ui.text("Coming up", 12f, WearUi.MUTED))
                later.forEach { m ->
                    val left = ui.text(m.label, 15f, WearUi.allianceColor(m.alliance), bold = true, center = false).apply {
                        layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
                    }
                    val right = ui.text(WatchStore.countdown(m.start, now), 13f, center = false).apply {
                        layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
                    }
                    ui.body.addView(ui.row(left, right))
                    if (m.partners.isNotEmpty() || m.opponents.isNotEmpty()) {
                        val teams = listOfNotNull(
                            m.partners.takeIf { it.isNotEmpty() }?.let { "with " + it.joinToString(" ") },
                            m.opponents.takeIf { it.isNotEmpty() }?.let { "vs " + it.joinToString(" ") },
                        ).joinToString("  ")
                        ui.body.addView(ui.text(teams, 11f, WearUi.MUTED, center = false))
                    }
                }
            }
        }
        if (played.isNotEmpty()) {
            ui.body.addView(ui.space(8))
            ui.body.addView(ui.text("Played", 12f, WearUi.MUTED))
            played.forEach { m ->
                val left = ui.text(m.label, 15f, WearUi.allianceColor(m.alliance), bold = true, center = false).apply {
                    layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
                }
                val score = if (m.redScore != null && m.blueScore != null) "${m.redScore}-${m.blueScore}" else "Played"
                val right = ui.text(score, 13f, WearUi.MUTED, center = false).apply {
                    layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
                }
                ui.body.addView(ui.row(left, right))
                if (m.partners.isNotEmpty() || m.opponents.isNotEmpty()) {
                    val teams = listOfNotNull(
                        m.partners.takeIf { it.isNotEmpty() }?.let { "with " + it.joinToString(" ") },
                        m.opponents.takeIf { it.isNotEmpty() }?.let { "vs " + it.joinToString(" ") },
                    ).joinToString("  ")
                    ui.body.addView(ui.text(teams, 11f, WearUi.MUTED, center = false))
                }
            }
        }
    }

    private fun assignments(a: JSONObject) {
        ui.body.addView(ui.text("My assignments", 15f, bold = true))
        val remaining = a.optInt("remaining")
        ui.body.addView(ui.text(if (remaining == 1) "1 left" else "$remaining left", 14f))
        val now = System.currentTimeMillis() / 1000
        a.optJSONArray("upcoming").objects().forEach { x ->
            val card = ui.card(WearUi.allianceColor(x.optString("alliance").takeIf { it.isNotEmpty() }))
            val team = x.optInt("team").takeIf { it > 0 }
            card.addView(ui.text(x.optString("label").ifEmpty { "Assignment" } + (team?.let { " · Team $it" } ?: ""), 14f, bold = true))
            x.optLong("start").takeIf { it > 0 }?.let { card.addView(ui.text(WatchStore.countdown(it, now), 12f, WearUi.MUTED)) }
            ui.body.addView(card)
        }
        val pit = a.optInt("pitOpen")
        if (pit > 0) ui.body.addView(ui.text("$pit pit scouting to do", 12f, WearUi.MUTED))
        if (WatchStore.summary(this).allowed("scout") && WatchScout.form(this) != null) {
            ui.body.addView(ui.button("Scout a match", WearUi.ACCENT) { startActivity(Intent(this, ScoutActivity::class.java)) })
        }
    }

    private fun predictor(p: JSONObject) {
        ui.body.addView(ui.text("Predictor", 15f, bold = true))
        ui.body.addView(ui.text(p.optString("label"), 14f, WearUi.MUTED))
        val red = ui.text("${p.optDouble("red", 0.0).roundToInt()}", 30f, WearUi.RED, bold = true).apply {
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }
        val blue = ui.text("${p.optDouble("blue", 0.0).roundToInt()}", 30f, WearUi.BLUE, bold = true).apply {
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }
        ui.body.addView(ui.row(red, blue))
        Predict.winChance(p)?.let { (pct, even) ->
            ui.body.addView(ui.text("$pct% chance we win", 14f, if (even) WearUi.GREEN else WearUi.AMBER, bold = true))
        }
        when (p.optString("alliance")) { "red" -> "We're red"; "blue" -> "We're blue"; else -> null }?.let { ui.body.addView(ui.text(it, 12f, WearUi.MUTED)) }
    }

    private fun battery(b: JSONObject, now: Long) {
        ui.body.addView(ui.text("Batteries", 15f, bold = true))
        ui.body.addView(ui.text("${b.optInt("count")} in rotation", 12f, WearUi.MUTED))
        val slots = b.optJSONArray("slots").objects()
        if (slots.isEmpty()) ui.body.addView(ui.text("No matches to plan", 13f, WearUi.MUTED))
        slots.forEachIndexed { i, slot ->
            val card = ui.card(if (i == 0) WearUi.AMBER else null)
            card.addView(ui.text(slot.optString("label"), 12f, WearUi.MUTED))
            card.addView(ui.text(slot.optString("battery").ifEmpty { "Not set" }, if (i == 0) 22f else 16f, bold = true))
            slot.optLong("start").takeIf { it > 0 }?.let { card.addView(ui.text(WatchStore.countdown(it, now), 11f, WearUi.MUTED)) }
            ui.body.addView(card)
        }
    }

    private fun checklist(c: JSONObject) {
        ui.body.addView(ui.text("Checklist", 15f, bold = true))
        c.optString("match").takeIf { it.isNotEmpty() }?.let { ui.body.addView(ui.text(it, 13f, WearUi.MUTED)) }
        val lists = c.optJSONArray("lists").objects()
        if (lists.isEmpty()) ui.body.addView(ui.text("Nothing due", 13f, WearUi.MUTED))
        lists.forEach { l ->
            val done = l.optInt("done")
            val total = l.optInt("total")
            val card = ui.card(if (total > 0 && done >= total) WearUi.GREEN else null)
            card.addView(ui.text("${l.optString("title")}  $done/$total", 14f, bold = true))
            l.optJSONArray("todo").strings().forEach { card.addView(ui.text("• $it", 12f, center = false)) }
            ui.body.addView(card)
        }
        ui.body.addView(ui.text("Tick items off on the phone.", 11f, WearUi.MUTED))
    }

    private fun rankings(r: JSONObject, s: WatchSummary) {
        ui.body.addView(ui.text("Rankings", 15f, bold = true))
        r.optJSONObject("ours")?.let { o ->
            val card = ui.card(WearUi.AMBER)
            card.addView(ui.text(o.optInt("rank").takeIf { it > 0 }?.let { "#$it" } ?: "Not ranked", 26f, bold = true))
            val projected = o.optInt("projected")
            if (projected > 0 && !r.optBoolean("qualsComplete")) card.addView(ui.text("Projected #$projected", 12f, WearUi.MUTED))
            card.addView(ui.text("${o.optString("record")} · ${String.format(Locale.ROOT, "%.1f", o.optDouble("rp", 0.0))} RP", 13f))
            // Older phones don't say; their ranks are the server's own standings.
            card.addView(ui.text(if (r.optBoolean("official")) "Official ranking" else "Unofficial (from played matches)", 11f, WearUi.MUTED))
            if (!r.isNull("probTopSeeds") && r.has("probTopSeeds")) {
                card.addView(ui.text("${(r.optDouble("probTopSeeds") * 100).roundToInt()}% to be a top seed", 12f, WearUi.MUTED))
            }
            ui.body.addView(card)
        }
        val top = r.optJSONArray("top").objects()
        if (top.isNotEmpty()) {
            ui.body.addView(ui.space(6))
            ui.body.addView(ui.text("All rankings (${top.size})", 12f, WearUi.MUTED))
            top.forEach { t ->
                val us = t.optInt("team") == s.teamNumber
                val rankStr = t.optInt("rank").takeIf { it > 0 }?.let { "$it." } ?: "–"
                val left = ui.text("$rankStr ${t.optInt("team")}", 14f, if (us) WearUi.AMBER else android.graphics.Color.WHITE, bold = us, center = false).apply {
                    layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
                }
                val right = ui.text(t.optString("record"), 12f, WearUi.MUTED, center = false).apply {
                    layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
                }
                ui.body.addView(ui.row(left, right))
            }
        }
    }

    private fun chat(c: JSONObject) {
        ui.body.addView(ui.text("Team chat", 15f, bold = true))
        val unread = c.optInt("unread")
        ui.body.addView(ui.text(if (unread == 0) "All read" else "$unread unread", 18f, bold = true))
        val mentions = c.optInt("mentions")
        if (mentions > 0) ui.body.addView(ui.text(if (mentions == 1) "1 mention" else "$mentions mentions", 13f, WearUi.AMBER))
        c.optJSONArray("groups").objects().forEach { g ->
            val left = ui.text(g.optString("group"), 14f, center = false).apply {
                layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
            }
            val right = ui.text("${g.optInt("unread")}" + if (g.optInt("mentions") > 0) " @" else "", 13f, WearUi.MUTED, center = false).apply {
                layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
            }
            ui.body.addView(ui.row(left, right))
        }
        ui.body.addView(ui.text("Read and reply on the phone.", 11f, WearUi.MUTED))
    }

    private fun toggleReminders(on: Boolean) {
        if (on && Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            // Reminders still buzz without it; the permission adds the notification that says which match.
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
        }
        WatchStore.setReminders(this, on)
        render()
    }
}
