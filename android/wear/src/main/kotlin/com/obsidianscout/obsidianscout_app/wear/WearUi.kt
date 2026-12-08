package com.obsidianscout.obsidianscout_app.wear

import android.app.Activity
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** Plain-view building blocks for the watch screens, sized for round displays. */
class WearUi(private val a: Activity) {
    companion object {
        val RED = Color.parseColor("#E5484D")
        val BLUE = Color.parseColor("#3E8EF7")
        val GREEN = Color.parseColor("#2E6B3F")
        val AMBER = Color.parseColor("#F5A524")
        val MUTED = Color.parseColor("#B0B0B0")
        val CARD = Color.parseColor("#1F1F23")
        val BUTTON = Color.parseColor("#2C2C33")
        val ACCENT = Color.parseColor("#5B3FD1")

        fun allianceColor(alliance: String?) = when (alliance) { "blue" -> BLUE; "red" -> RED; else -> Color.WHITE }
    }

    lateinit var scroll: ScrollView
    lateinit var body: LinearLayout

    fun dp(v: Int) = (v * a.resources.displayMetrics.density).toInt()

    /** Sets up a scrolling column as the activity's content. */
    fun install() {
        val w = a.resources.displayMetrics.widthPixels
        body = LinearLayout(a).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            // Keep text off the curved edges, and let the first and last rows scroll to the middle.
            setPadding((w * 0.12).toInt(), (w * 0.14).toInt(), (w * 0.12).toInt(), (w * 0.22).toInt())
        }
        scroll = ScrollView(a).apply {
            isVerticalScrollBarEnabled = true
            isFocusableInTouchMode = true // so the crown / rotating bezel scrolls it
            addView(body)
        }
        a.setContentView(scroll)
    }

    fun clear() = body.removeAllViews()

    fun text(s: String, sizeSp: Float, color: Int = Color.WHITE, bold: Boolean = false, center: Boolean = true) =
        TextView(a).apply {
            text = s
            textSize = sizeSp
            setTextColor(color)
            if (bold) setTypeface(typeface, Typeface.BOLD)
            gravity = if (center) Gravity.CENTER_HORIZONTAL else Gravity.START
            layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        }

    fun button(label: String, color: Int = BUTTON, textColor: Int = Color.WHITE, enabled: Boolean = true, onClick: () -> Unit) =
        Button(a).apply {
            text = label
            isAllCaps = false
            setTextColor(textColor)
            isEnabled = enabled
            alpha = if (enabled) 1f else 0.5f
            background = GradientDrawable().apply { cornerRadius = dp(24).toFloat(); setColor(color) }
            minHeight = dp(44)
            minimumHeight = dp(44)
            layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
                .apply { topMargin = dp(6) }
            setOnClickListener { onClick() }
        }

    /** A small square button for rows (counters, ratings). */
    fun smallButton(label: String, color: Int = BUTTON, onClick: () -> Unit) =
        Button(a).apply {
            text = label
            isAllCaps = false
            textSize = 16f
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply { cornerRadius = dp(20).toFloat(); setColor(color) }
            minWidth = 0
            minimumWidth = 0
            minHeight = dp(40)
            minimumHeight = dp(40)
            setPadding(0, 0, 0, 0)
            layoutParams = LinearLayout.LayoutParams(0, dp(40), 1f).apply { marginStart = dp(2); marginEnd = dp(2) }
            setOnClickListener { onClick() }
        }

    fun row(vararg views: View) = LinearLayout(a).apply {
        orientation = LinearLayout.HORIZONTAL
        gravity = Gravity.CENTER_VERTICAL
        layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
            .apply { topMargin = dp(4) }
        views.forEach { addView(it) }
    }

    fun card(edge: Int? = null) = LinearLayout(a).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(dp(10), dp(8), dp(10), dp(10))
        background = GradientDrawable().apply {
            cornerRadius = dp(16).toFloat()
            setColor(CARD)
            if (edge != null) setStroke(dp(2), edge)
        }
        layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
            .apply { topMargin = dp(6) }
    }

    fun space(h: Int) = View(a).apply { layoutParams = LinearLayout.LayoutParams(1, dp(h)) }
}
