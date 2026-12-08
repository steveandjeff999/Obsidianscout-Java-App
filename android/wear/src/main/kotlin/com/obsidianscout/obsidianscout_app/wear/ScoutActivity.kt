package com.obsidianscout.obsidianscout_app.wear

import android.app.Activity
import android.graphics.Color
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.text.Editable
import android.text.InputType
import android.text.TextWatcher
import android.view.View
import android.widget.EditText
import android.widget.TextView
import android.widget.Toast
import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale

/**
 * Match scouting on the watch: pick a match (assigned ones first), pick a team, fill in the team's form, send.
 * Only for users whose role may open the Scout page: the phone sends the form only to them, and this screen closes
 * without it. Entries go to the phone (WatchScout), which uploads them through the app like its own form does.
 */
class ScoutActivity : Activity() {
    private lateinit var ui: WearUi
    private var form: ScoutForm? = null
    private var match: FormMatch? = null
    private var team: Int = 0
    private val values = HashMap<String, Any?>()
    private val fieldViews = HashMap<String, View>()
    private val handler = Handler(Looper.getMainLooper())
    private val tickers = mutableListOf<() -> Unit>()
    private var lastBack = 0L

    private enum class Step { MATCH, TEAM, FORM, DONE }
    private var step = Step.MATCH

    private val tick = object : Runnable {
        override fun run() {
            tickers.forEach { it() }
            handler.postDelayed(this, 200)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ui = WearUi(this)
        ui.install()
        form = WatchScout.form(this)
        if (form == null) {
            Toast.makeText(this, "Scouting isn't available for your role, or the phone hasn't sent the form yet.", Toast.LENGTH_LONG).show()
            finish()
            return
        }
        showMatches()
    }

    override fun onResume() {
        super.onResume()
        ui.scroll.requestFocus()
        handler.post(tick)
    }

    override fun onPause() {
        super.onPause()
        handler.removeCallbacks(tick)
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        when (step) {
            Step.FORM -> {
                val now = SystemClock.elapsedRealtime()
                if (now - lastBack < 2500) showTeams() else {
                    lastBack = now
                    Toast.makeText(this, "Press back again to discard this entry", Toast.LENGTH_SHORT).show()
                }
            }
            Step.TEAM -> showMatches()
            else -> @Suppress("DEPRECATION") super.onBackPressed()
        }
    }

    private fun showMatches() {
        step = Step.MATCH
        val f = form ?: return
        ui.clear()
        ui.body.addView(ui.text(f.title, 14f, bold = true))
        ui.body.addView(ui.text("Pick a match", 12f, WearUi.MUTED))

        // Assigned matches first, straight to the form with the team already picked.
        val assigned = WatchStore.summary(this).section("assignments")?.optJSONArray("upcoming").objects()
            .filter { it.optString("type") != "PIT" && it.optInt("team") > 0 }
        assigned.forEach { a ->
            val m = f.matches.firstOrNull { it.key == a.optString("matchKey") } ?: return@forEach
            val t = a.optInt("team")
            ui.body.addView(ui.button("${m.label} · $t (assigned)", WearUi.ACCENT) { startForm(m, t) })
        }
        if (f.matches.isEmpty()) {
            ui.body.addView(ui.text("No upcoming matches. Open the app on the phone so it can send the schedule.", 13f, WearUi.MUTED))
        }
        val now = System.currentTimeMillis() / 1000
        f.matches.forEach { m ->
            val whenText = if (m.time > 0) " · " + WatchStore.countdown(m.time, now) else ""
            ui.body.addView(ui.button(m.label + whenText) { match = m; showTeams() })
        }
        ui.scroll.scrollTo(0, 0)
    }

    private fun showTeams() {
        step = Step.TEAM
        val m = match ?: return showMatches()
        ui.clear()
        ui.body.addView(ui.text(m.label, 16f, bold = true))
        ui.body.addView(ui.text("Pick a team", 12f, WearUi.MUTED))
        if (m.red.isEmpty() && m.blue.isEmpty()) {
            ui.body.addView(ui.text("This match has no teams yet. Scout it on the phone.", 13f, WearUi.MUTED))
        }
        (m.red.map { it to WearUi.RED } + m.blue.map { it to WearUi.BLUE }).forEach { (t, color) ->
            val n = t.toIntOrNull() ?: return@forEach
            ui.body.addView(ui.button(t, color) { startForm(m, n) })
        }
        ui.scroll.scrollTo(0, 0)
    }

    private fun startForm(m: FormMatch, t: Int) {
        match = m
        team = t
        values.clear()
        form?.fields?.filter { !it.isDecoration }?.forEach { values[it.id] = it.initialValue() }
        showForm()
    }

    private val phaseTitles = mapOf("auto" to "Auto", "teleop" to "Teleop", "endgame" to "Endgame", "postmatch" to "Post-match")

    private fun showForm() {
        step = Step.FORM
        val f = form ?: return
        val m = match ?: return
        ui.clear()
        fieldViews.clear()
        tickers.clear()
        ui.body.addView(ui.text("${m.label} · Team $team", 15f, bold = true))
        var phase: String? = null
        f.fields.forEach { field ->
            if (field.phase != phase) {
                phase = field.phase
                ui.body.addView(ui.space(8))
                ui.body.addView(ui.text(phaseTitles[phase] ?: phase!!.replaceFirstChar { it.titlecase(Locale.ROOT) }, 13f, WearUi.AMBER, bold = true))
            }
            addField(field)
        }
        ui.body.addView(ui.space(10))
        ui.body.addView(ui.button("Send to phone", WearUi.GREEN) { submit() })
        ui.scroll.scrollTo(0, 0)
    }

    private fun label(field: FormField) = ui.text(field.label + if (field.required) " *" else "", 13f, center = false).apply {
        setPadding(0, ui.dp(8), 0, 0)
    }

    private fun addField(field: FormField) {
        when (field.kind) {
            "section", "header" -> ui.body.addView(ui.text(field.label, 13f, WearUi.MUTED, bold = true))
            "divider" -> ui.body.addView(ui.space(6))
            "static_text", "label", "info" -> ui.body.addView(ui.text(field.label, 12f, WearUi.MUTED))
            "counter", "number", "stepper", "slider", "range" -> counter(field)
            "rating", "stars" -> rating(field)
            "boolean", "toggle", "checkbox" -> toggle(field)
            "select", "dropdown", "radio", "choice" -> choice(field, multi = false)
            "multiselect", "multi-select" -> choice(field, multi = true)
            "timer", "stopwatch" -> timer(field)
            else -> textInput(field)
        }
    }

    private fun counter(field: FormField) {
        val step = (field.step ?: 1).coerceAtLeast(1)
        val min = field.min ?: 0
        val max = field.max ?: Int.MAX_VALUE
        val label = label(field)
        ui.body.addView(label)
        val value = ui.text("", 20f, bold = true).apply {
            layoutParams = android.widget.LinearLayout.LayoutParams(0, android.widget.LinearLayout.LayoutParams.WRAP_CONTENT, 1.2f)
        }
        fun current() = (values[field.id] as? Number)?.toInt() ?: min
        fun show() { value.text = current().toString() }
        val minus = ui.smallButton("−") { values[field.id] = (current() - step).coerceIn(min, max); show() }
        val plus = ui.smallButton("+", WearUi.ACCENT) { values[field.id] = (current() + step).coerceIn(min, max); show() }
        show()
        ui.body.addView(ui.row(minus, value, plus))
        fieldViews[field.id] = label
    }

    private fun rating(field: FormField) {
        val min = field.min ?: 1
        val max = (field.max ?: 5).coerceIn(min, min + 9)
        val label = label(field)
        ui.body.addView(label)
        val buttons = mutableListOf<Pair<Int, android.widget.Button>>()
        fun show() {
            val v = (values[field.id] as? Number)?.toInt() ?: min
            buttons.forEach { (n, b) -> (b.background as? android.graphics.drawable.GradientDrawable)?.setColor(if (n <= v) WearUi.AMBER else WearUi.BUTTON) }
        }
        // Up to five per row so they stay tappable.
        (min..max).chunked(5).forEach { chunk ->
            val views = chunk.map { n -> ui.smallButton("$n") { values[field.id] = n; show() }.also { buttons += n to it } }
            ui.body.addView(ui.row(*views.toTypedArray()))
        }
        show()
        fieldViews[field.id] = label
    }

    private fun toggle(field: FormField) {
        lateinit var b: android.widget.Button
        fun show() {
            val on = values[field.id] == true
            b.text = field.label + if (on) ": Yes" else ": No"
            (b.background as? android.graphics.drawable.GradientDrawable)?.setColor(if (on) WearUi.GREEN else WearUi.BUTTON)
        }
        b = ui.button(field.label) { values[field.id] = values[field.id] != true; show() }
        show()
        ui.body.addView(b)
        fieldViews[field.id] = b
    }

    private fun choice(field: FormField, multi: Boolean) {
        val label = label(field)
        ui.body.addView(label)
        if (field.options.isEmpty()) {
            ui.body.addView(ui.text("No options set up", 12f, WearUi.MUTED))
            return
        }
        val buttons = mutableListOf<Pair<String, android.widget.Button>>()
        fun selected(): Set<String> = if (multi) {
            (values[field.id] as? JSONArray)?.strings()?.toSet().orEmpty()
        } else setOfNotNull(values[field.id]?.toString()?.takeIf { it.isNotEmpty() })
        fun show() {
            val sel = selected()
            buttons.forEach { (v, b) -> (b.background as? android.graphics.drawable.GradientDrawable)?.setColor(if (v in sel) WearUi.ACCENT else WearUi.BUTTON) }
        }
        field.options.forEach { (text, value) ->
            val b = ui.button(text) {
                if (multi) {
                    val sel = selected().toMutableSet()
                    if (!sel.remove(value)) sel += value
                    // Keep the form's option order.
                    values[field.id] = JSONArray(field.options.map { it.second }.filter { it in sel })
                } else {
                    values[field.id] = value
                }
                show()
            }
            buttons += value to b
            ui.body.addView(b)
        }
        show()
        fieldViews[field.id] = label
    }

    /** Stopwatch: total seconds. Cycle mode: Lap records each cycle; the value is the average lap. Tenths, like the phone. */
    private fun timer(field: FormField) {
        val cycle = field.mode == "cycle"
        val label = label(field)
        ui.body.addView(label)
        var runningSince = 0L
        var banked = 0L
        var lapStart = 0L
        val laps = mutableListOf<Long>()
        val display = ui.text("0.0 s", 18f, bold = true)
        fun elapsed() = banked + if (runningSince > 0) SystemClock.elapsedRealtime() - runningSince else 0
        fun store() {
            values[field.id] = if (cycle) {
                if (laps.isEmpty()) "" else Math.round(laps.average() / 100.0) / 10.0
            } else {
                elapsed().takeIf { it > 0 }?.let { Math.round(it / 100.0) / 10.0 } ?: ""
            }
        }
        fun show() {
            val secs = elapsed() / 1000.0
            display.text = if (cycle) {
                val avg = if (laps.isEmpty()) "-" else String.format(Locale.ROOT, "%.1f", laps.average() / 1000.0)
                String.format(Locale.ROOT, "%.1f s · %d laps · avg %s", secs, laps.size, avg)
            } else String.format(Locale.ROOT, "%.1f s", secs)
        }
        lateinit var startStop: android.widget.Button
        startStop = ui.smallButton("Start", WearUi.GREEN) {
            if (runningSince > 0) {
                banked = elapsed(); runningSince = 0; startStop.text = "Start"
            } else {
                runningSince = SystemClock.elapsedRealtime(); if (lapStart == 0L) lapStart = banked; startStop.text = "Stop"
            }
            store(); show()
        }
        val second = if (cycle) ui.smallButton("Lap") {
            val now = elapsed()
            if (now > lapStart) { laps += now - lapStart; lapStart = now }
            store(); show()
        } else ui.smallButton("Reset") {
            runningSince = 0; banked = 0; startStop.text = "Start"; store(); show()
        }
        ui.body.addView(display)
        ui.body.addView(ui.row(startStop, second))
        tickers += { if (runningSince > 0) { show(); if (!cycle) store() } }
        show()
        fieldViews[field.id] = label
    }

    private fun textInput(field: FormField) {
        val label = label(field)
        ui.body.addView(label)
        val edit = EditText(this).apply {
            setText(values[field.id]?.toString().orEmpty())
            setTextColor(Color.WHITE)
            setHintTextColor(WearUi.MUTED)
            hint = "Tap to type or speak"
            textSize = 14f
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_CAP_SENTENCES or
                if (field.kind == "textarea") InputType.TYPE_TEXT_FLAG_MULTI_LINE else 0
            addTextChangedListener(object : TextWatcher {
                override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
                override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
                override fun afterTextChanged(s: Editable?) { values[field.id] = s?.toString().orEmpty() }
            })
        }
        ui.body.addView(edit)
        fieldViews[field.id] = label
    }

    private fun isEmpty(v: Any?) = v == null || v == "" || (v is JSONArray && v.length() == 0)

    private fun submit() {
        val f = form ?: return
        val m = match ?: return
        val missing = f.fields.firstOrNull { !it.isDecoration && it.required && it.kind != "text" && isEmpty(values[it.id]) }
        if (missing != null) {
            Toast.makeText(this, "Fill in \"${missing.label}\" first", Toast.LENGTH_SHORT).show()
            fieldViews[missing.id]?.let { v -> ui.scroll.post { ui.scroll.smoothScrollTo(0, (v.top - ui.dp(40)).coerceAtLeast(0)) } }
            (fieldViews[missing.id] as? TextView)?.setTextColor(WearUi.RED)
            return
        }
        val data = JSONObject()
        f.fields.filter { !it.isDecoration }.forEach { field -> data.put(field.id, values[field.id] ?: JSONObject.NULL) }
        WatchScout.add(this, f.eventKey, m, team, data)
        showDone()
    }

    private fun showDone() {
        step = Step.DONE
        tickers.clear()
        ui.clear()
        ui.body.addView(ui.space(10))
        ui.body.addView(ui.text("Saved", 20f, bold = true))
        ui.body.addView(ui.text("Sent to the phone, which uploads it (or keeps it until it's online).", 13f, WearUi.MUTED))
        val waiting = WatchScout.waiting(this)
        if (waiting > 0) ui.body.addView(ui.text("$waiting waiting for the phone", 12f, WearUi.AMBER))
        ui.body.addView(ui.button("Scout another", WearUi.ACCENT) { match = null; showMatches() })
        ui.body.addView(ui.button("Done") { finish() })
        ui.scroll.scrollTo(0, 0)
    }
}
