package com.obsidianscout.obsidianscout_app.wear

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.format.DateUtils
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/**
 * The app screen opened from the watch's app list, a tile or a complication: our next match, the rest of the
 * schedule the phone sent, and a few actions (refresh from the phone, match reminders, install a waiting update).
 * Built from plain views to keep the watch app small.
 */
class MainActivity : Activity() {
    private val red = Color.parseColor("#E5484D")
    private val blue = Color.parseColor("#3E8EF7")
    private val muted = Color.parseColor("#B0B0B0")
    private val card = Color.parseColor("#1F1F23")

    private lateinit var scroll: ScrollView
    private lateinit var body: LinearLayout
    private val handler = Handler(Looper.getMainLooper())
    private var phoneConnected: Boolean? = null
    private var refreshing = false

    private val tick = object : Runnable {
        override fun run() {
            render()
            handler.postDelayed(this, 30_000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val w = resources.displayMetrics.widthPixels
        body = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            // Round screens: keep text off the curved edges, and let the first and last rows scroll to the middle.
            setPadding((w * 0.12).toInt(), (w * 0.14).toInt(), (w * 0.12).toInt(), (w * 0.22).toInt())
        }
        scroll = ScrollView(this).apply {
            isVerticalScrollBarEnabled = true
            isFocusableInTouchMode = true // so the crown / rotating bezel scrolls it
            addView(body)
        }
        setContentView(scroll)
    }

    override fun onResume() {
        super.onResume()
        scroll.requestFocus()
        WatchStore.listener = { runOnUiThread { refreshing = false; render() } }
        WatchStore.phoneConnected(this) { phoneConnected = it; render() }
        handler.post(tick)
    }

    override fun onPause() {
        super.onPause()
        WatchStore.listener = null
        handler.removeCallbacks(tick)
    }

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    private fun text(s: String, sizeSp: Float, color: Int = Color.WHITE, bold: Boolean = false, center: Boolean = true) =
        TextView(this).apply {
            text = s
            textSize = sizeSp
            setTextColor(color)
            if (bold) setTypeface(typeface, Typeface.BOLD)
            gravity = if (center) Gravity.CENTER_HORIZONTAL else Gravity.START
            layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        }

    private fun button(label: String, accent: Int = Color.parseColor("#2C2C33"), onClick: () -> Unit) =
        Button(this).apply {
            text = label
            isAllCaps = false
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply { cornerRadius = dp(24).toFloat(); setColor(accent) }
            minHeight = dp(44)
            layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
                .apply { topMargin = dp(8) }
            setOnClickListener { onClick() }
        }

    private fun space(h: Int) = View(this).apply { layoutParams = LinearLayout.LayoutParams(1, dp(h)) }

    private fun allianceColor(m: WatchMatch) = if (m.alliance == "blue") blue else red

    private fun render() {
        val s = WatchStore.summary(this)
        val now = System.currentTimeMillis() / 1000
        body.removeAllViews()

        when {
            s.signedOut -> {
                body.addView(text("Obsidian Scout", 16f, bold = true))
                body.addView(text("Sign in on your phone to see your matches here.", 13f, muted))
            }
            s.teamNumber == 0 -> {
                body.addView(text("Obsidian Scout", 16f, bold = true))
                body.addView(text("Nothing from the phone yet. Open Obsidian Scout on your phone, then tap Refresh.", 13f, muted))
            }
            else -> renderSchedule(s, now)
        }

        body.addView(space(10))
        body.addView(button(if (refreshing) "Asking the phone…" else "Refresh from phone") {
            refreshing = true
            render()
            WatchStore.requestRefresh(this)
            // The phone may have nothing new to send; stop showing "asking" after a while either way.
            handler.postDelayed({ if (refreshing) { refreshing = false; render() } }, 8_000)
        })

        val on = WatchStore.remindersOn(this)
        body.addView(button(if (on) "Reminders: on" else "Reminders: off", if (on) Color.parseColor("#2E6B3F") else Color.parseColor("#2C2C33")) {
            toggleReminders(!on)
        })
        body.addView(text("Buzz 5 minutes before each of our matches", 11f, muted))

        if (WatchUpdate.apkFile(this).isFile) {
            body.addView(button("Install watch app update", Color.parseColor("#5B3FD1")) {
                startActivity(Intent(this, InstallUpdateActivity::class.java))
            })
        }

        body.addView(space(12))
        val status = when (phoneConnected) {
            true -> "Phone connected"
            false -> "Phone not connected"
            null -> ""
        }
        val updated = s.generatedAt.takeIf { it > 0 }?.let {
            "Updated " + DateUtils.getRelativeTimeSpanString(it * 1000, now * 1000, DateUtils.MINUTE_IN_MILLIS)
        }
        listOfNotNull(status.ifEmpty { null }, updated).forEach { body.addView(text(it, 11f, muted)) }
        val version = runCatching { packageManager.getPackageInfo(packageName, 0).versionName }.getOrNull()
        if (version != null) body.addView(text("Watch app $version", 11f, muted))
    }

    private fun renderSchedule(s: WatchSummary, now: Long) {
        body.addView(text(s.event ?: "Team ${s.teamNumber}", 12f, muted))
        if (s.event != null) body.addView(text("Team ${s.teamNumber}", 12f, muted))
        val upcoming = s.matches.filter { it.start == 0L || it.start + 180 > now }
        val next = upcoming.firstOrNull()
        if (next == null) {
            body.addView(space(6))
            body.addView(text("No more matches", 18f, bold = true))
            return
        }

        // The next match, on a card edged in our alliance color.
        val box = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(10), dp(8), dp(10), dp(10))
            background = GradientDrawable().apply {
                cornerRadius = dp(16).toFloat()
                setColor(card)
                setStroke(dp(2), allianceColor(next))
            }
            layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
                .apply { topMargin = dp(6) }
        }
        box.addView(text("Next match", 11f, muted))
        box.addView(text(next.label, 26f, allianceColor(next), bold = true))
        WatchStore.countdown(next.start, now).takeIf { it.isNotEmpty() }?.let { box.addView(text(it, 16f)) }
        if (next.start > 0) {
            box.addView(text(DateUtils.formatDateTime(this, next.start * 1000, DateUtils.FORMAT_SHOW_TIME), 12f, muted))
        }
        val side = when (next.alliance) { "red" -> "Red alliance"; "blue" -> "Blue alliance"; else -> null }
        side?.let { box.addView(text(it, 12f, allianceColor(next))) }
        if (next.partners.isNotEmpty()) box.addView(text("With " + next.partners.joinToString("  "), 13f))
        if (next.opponents.isNotEmpty()) box.addView(text("vs " + next.opponents.joinToString("  "), 13f, muted))
        body.addView(box)

        val later = upcoming.drop(1)
        if (later.isNotEmpty()) {
            body.addView(space(8))
            body.addView(text("Coming up", 12f, muted))
            later.forEach { m ->
                val row = LinearLayout(this).apply {
                    orientation = LinearLayout.HORIZONTAL
                    gravity = Gravity.CENTER_VERTICAL
                    setPadding(0, dp(4), 0, dp(4))
                }
                row.addView(text(m.label, 15f, allianceColor(m), bold = true, center = false).apply {
                    layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
                })
                row.addView(text(WatchStore.countdown(m.start, now), 13f, center = false).apply {
                    layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
                })
                body.addView(row)
            }
        }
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
