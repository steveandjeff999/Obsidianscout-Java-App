package com.obsidianscout.obsidianscout_app.wear

import android.app.Activity
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.VibratorManager
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.view.InputDeviceCompat
import androidx.core.view.MotionEventCompat

/**
 * Live phone-accessory controller for Match Scouting on Wear OS.
 *
 * - Giant center tap box for the active element (tap = +1 / toggle / next option, hold = -1 / prev option).
 * - Rotating bezel / crown (`AXIS_SCROLL`): adjusts value in Value mode, or switches fields in Field mode.
 * - Phase switcher pill, field prev/next arrows, Undo button, and 2-tap Submit.
 */
class ScoutActivity : Activity() {
    private enum class BezelMode { VALUE, FIELD, SCROLL }

    private lateinit var ui: WearUi
    private var state = RemoteScoutState()
    private var bezelMode = BezelMode.VALUE
    private var rotaryAccum = 0f
    private var submitArmed = false
    private val handler = Handler(Looper.getMainLooper())
    private val disarmSubmit = Runnable {
        submitArmed = false
        render()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        ui = WearUi(this)
        ui.install()
        state = WatchScoutRemote.current
        render()
    }

    override fun onResume() {
        super.onResume()
        ui.scroll.requestFocus()
        WatchScoutRemote.listener = { newState ->
            runOnUiThread {
                state = newState
                render()
            }
        }
        WatchScoutRemote.sendAction(this, "sync")
    }

    override fun onPause() {
        super.onPause()
        WatchScoutRemote.listener = null
        handler.removeCallbacks(disarmSubmit)
    }

    override fun dispatchGenericMotionEvent(event: MotionEvent): Boolean {
        if (state.active &&
            bezelMode != BezelMode.SCROLL &&
            event.action == MotionEvent.ACTION_SCROLL &&
            event.isFromSource(InputDeviceCompat.SOURCE_ROTARY_ENCODER)
        ) {
            val axis = event.getAxisValue(MotionEventCompat.AXIS_SCROLL)
            val raw = if (axis != 0f) axis else event.getAxisValue(MotionEvent.AXIS_SCROLL)
            val delta = -raw
            rotaryAccum += delta
            if (rotaryAccum >= 0.5f) {
                rotaryAccum = 0f
                onRotaryStep(clockwise = true)
            } else if (rotaryAccum <= -0.5f) {
                rotaryAccum = 0f
                onRotaryStep(clockwise = false)
            }
            return true
        }
        return super.dispatchGenericMotionEvent(event)
    }

    private fun onRotaryStep(clockwise: Boolean) {
        if (!state.active) return
        val field = state.currentField ?: return
        buzz(light = true)
        if (bezelMode == BezelMode.FIELD) {
            WatchScoutRemote.sendAction(this, if (clockwise) "next_field" else "prev_field")
        } else {
            val action = when {
                field.isBool() -> "toggle"
                field.isChoice() -> if (clockwise) "cycle" else "prev_option"
                else -> if (clockwise) "increment" else "decrement"
            }
            WatchScoutRemote.sendAction(this, action, field.id)
        }
    }

    private fun render() {
        ui.clear()
        val s = state
        if (!s.active || s.currentField == null) {
            ui.body.addView(ui.text("Scout Accessory", 16f, bold = true))
            ui.body.addView(ui.space(6))
            ui.body.addView(
                ui.text(
                    "Open Match Scout on your phone to use the watch as a live controller.",
                    13f,
                    WearUi.MUTED,
                ),
            )
            ui.body.addView(ui.space(8))
            ui.body.addView(ui.button("Connect to phone", WearUi.ACCENT) {
                buzz(light = true)
                WatchScoutRemote.sendAction(this, "sync")
            })
            return
        }

        val field = s.currentField!!
        val header = buildString {
            if (s.match.isNotEmpty()) append(s.match)
            if (s.team > 0) {
                if (isNotEmpty()) append(" · ")
                append("Team ${s.team}")
            }
        }.ifEmpty { "Live Scouting" }
        ui.body.addView(ui.text(header, 12f, WearUi.MUTED).apply { maxLines = 1 })

        // Phase pill (tap to advance phase)
        val phaseLabel = s.phase.uppercase()
        val phasePill = TextView(this).apply {
            text = "PHASE: $phaseLabel ↻"
            textSize = 11f
            setTextColor(WearUi.ACCENT)
            gravity = Gravity.CENTER
            setPadding(ui.dp(10), ui.dp(4), ui.dp(10), ui.dp(4))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#1E2433"))
                setStroke(ui.dp(1), WearUi.ACCENT)
                cornerRadius = ui.dp(12).toFloat()
            }
            setOnClickListener {
                buzz(light = true)
                WatchScoutRemote.sendAction(this@ScoutActivity, "next_phase")
            }
        }
        val pillWrap = LinearLayout(this).apply {
            gravity = Gravity.CENTER
            setPadding(0, ui.dp(4), 0, ui.dp(6))
            addView(phasePill)
        }
        ui.body.addView(pillWrap)

        // Giant Tap Box
        val tapBox = ui.card(WearUi.ACCENT).apply {
            minimumHeight = ui.dp(104)
            gravity = Gravity.CENTER
            isClickable = true
            isFocusable = true
            addView(ui.text(field.label, 13f, Color.WHITE, bold = true).apply { maxLines = 2 })
            addView(ui.text(field.displayValue(), 34f, WearUi.AMBER, bold = true).apply { maxLines = 1 })
            addView(ui.text(field.hintText(), 11f, WearUi.MUTED).apply { maxLines = 1 })

            setOnClickListener {
                buzz(light = true)
                val action = when {
                    field.isBool() -> "toggle"
                    field.isChoice() -> "cycle"
                    else -> "increment"
                }
                WatchScoutRemote.sendAction(this@ScoutActivity, action, field.id)
            }
            setOnLongClickListener {
                buzz(light = false)
                val action = when {
                    field.isBool() -> "toggle"
                    field.isChoice() -> "prev_option"
                    else -> "decrement"
                }
                WatchScoutRemote.sendAction(this@ScoutActivity, action, field.id)
                true
            }
        }
        ui.body.addView(tapBox)

        // Field switcher row: <  2 / 5  >
        val prevBtn = ui.button("‹") {
            buzz(light = true)
            WatchScoutRemote.sendAction(this, "prev_field")
        }.apply {
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }
        val posText = ui.text("${s.fieldIndex + 1} / ${s.fields.size}", 12f, WearUi.MUTED).apply {
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }
        val nextBtn = ui.button("›") {
            buzz(light = true)
            WatchScoutRemote.sendAction(this, "next_field")
        }.apply {
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }
        ui.body.addView(ui.row(prevBtn, posText, nextBtn))

        // Bezel mode toggle + Undo
        val bezelLabel = when (bezelMode) {
            BezelMode.VALUE -> "Bezel: Value"
            BezelMode.FIELD -> "Bezel: Field"
            BezelMode.SCROLL -> "Bezel: Scroll"
        }
        val bezelBtn = ui.button(bezelLabel, WearUi.BUTTON) {
            buzz(light = true)
            bezelMode = when (bezelMode) {
                BezelMode.VALUE -> BezelMode.FIELD
                BezelMode.FIELD -> BezelMode.SCROLL
                BezelMode.SCROLL -> BezelMode.VALUE
            }
            render()
        }
        ui.body.addView(bezelBtn)

        val undoBtn = ui.button("Undo", WearUi.BUTTON, enabled = s.canUndo) {
            buzz(light = false)
            WatchScoutRemote.sendAction(this, "undo")
        }
        ui.body.addView(undoBtn)

        // Two-tap Submit
        val submitBtn = ui.button(
            if (submitArmed) "Tap again to submit" else "Submit match",
            if (submitArmed) WearUi.GREEN else WearUi.ACCENT,
        ) {
            if (!submitArmed) {
                submitArmed = true
                buzz(light = true)
                handler.removeCallbacks(disarmSubmit)
                handler.postDelayed(disarmSubmit, 3_000L)
                render()
            } else {
                submitArmed = false
                handler.removeCallbacks(disarmSubmit)
                buzz(light = false)
                WatchScoutRemote.sendAction(this, "submit")
            }
        }
        ui.body.addView(submitBtn)
    }

    private fun buzz(light: Boolean) {
        runCatching {
            val vib = getSystemService(VibratorManager::class.java)?.defaultVibrator ?: return
            val effect = if (light) {
                VibrationEffect.createOneShot(22L, VibrationEffect.DEFAULT_AMPLITUDE)
            } else {
                VibrationEffect.createWaveform(longArrayOf(0L, 30L, 40L, 30L), -1)
            }
            vib.vibrate(effect)
        }
    }
}
