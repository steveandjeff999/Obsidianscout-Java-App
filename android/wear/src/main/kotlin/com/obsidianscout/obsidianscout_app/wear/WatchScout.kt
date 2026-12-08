package com.obsidianscout.obsidianscout_app.wear

import android.content.Context
import com.google.android.gms.wearable.Wearable
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/** A field of the team's match scouting form, as the phone sends it (ScoutingFieldModel.toJson in the app). */
data class FormField(
    val id: String,
    val label: String,
    val type: String,
    val phase: String,
    val required: Boolean,
    val default: Any?,
    val min: Int?,
    val max: Int?,
    val step: Int?,
    val options: List<Pair<String, String>>,
    val mode: String?,
) {
    val kind: String get() = type.lowercase()

    /** Layout-only entries that hold no value. */
    val isDecoration get() = kind in setOf("section", "header", "divider", "static_text", "label", "info")

    /** The starting value, by the same rules as the phone's form (_resetFormData in match_scout_screen.dart). */
    fun initialValue(): Any? = when (kind) {
        "counter", "number", "stepper", "slider", "range" -> (default as? Number)?.toInt() ?: (default as? String)?.toIntOrNull() ?: min ?: 0
        "rating", "stars" -> (default as? Number)?.toInt() ?: min ?: 1
        "boolean", "toggle", "checkbox" -> default == true || default == "true"
        "select", "dropdown", "radio", "choice" -> if (options.isEmpty()) default?.toString() ?: "" else default?.toString() ?: options.first().second
        "multiselect", "multi-select" -> JSONArray()
        else -> default?.toString() ?: ""
    }

    companion object {
        fun parse(o: JSONObject): FormField {
            fun intOrNull(k: String) = if (!o.has(k) || o.isNull(k)) null else o.optInt(k)
            return FormField(
                id = o.optString("id"),
                label = o.optString("label"),
                type = o.optString("type", "text"),
                phase = o.optString("phase").ifEmpty { "teleop" },
                required = o.optBoolean("required", false),
                default = if (o.has("defaultValue") && !o.isNull("defaultValue")) o.get("defaultValue") else null,
                min = intOrNull("min"),
                max = intOrNull("max"),
                step = intOrNull("step"),
                options = o.optJSONArray("options").objects().map { it.optString("label") to it.optString("value", it.optString("label")) },
                mode = o.optString("mode").takeIf { it.isNotEmpty() },
            )
        }
    }
}

data class FormMatch(val key: String, val number: Int, val label: String, val time: Long, val red: List<String>, val blue: List<String>)

data class ScoutForm(val eventKey: String, val title: String, val fields: List<FormField>, val matches: List<FormMatch>) {
    companion object {
        fun parse(o: JSONObject?): ScoutForm? {
            o ?: return null
            val fields = o.optJSONArray("fields").objects().map(FormField::parse).filter { it.id.isNotEmpty() || it.isDecoration }
            if (fields.none { !it.isDecoration }) return null
            return ScoutForm(
                eventKey = o.optString("eventKey"),
                title = o.optString("title", "Match scouting"),
                fields = fields,
                matches = o.optJSONArray("matches").objects().map {
                    FormMatch(it.optString("key"), it.optInt("number"), it.optString("label"), it.optLong("time"), it.optJSONArray("red").strings(), it.optJSONArray("blue").strings())
                },
            )
        }
    }
}

/**
 * Entries scouted on the watch, kept here until the phone says it has them (WatchScoutInbox.kt on the phone, which
 * hands them to the app's upload path). Sent again whenever the app opens or the phone sends new data.
 */
object WatchScout {
    const val ENTRY_PATH = "/obsidianscout/scout-entry"
    const val ACK_PATH = "/obsidianscout/scout-entry/ack"
    private const val OUTBOX = "scout_outbox"
    private const val SENT_TOTAL = "scout_sent_total"
    private val lock = Any()

    private fun prefs(c: Context) = c.getSharedPreferences("obsidian_wear", Context.MODE_PRIVATE)

    private fun read(c: Context): JSONArray = runCatching { JSONArray(prefs(c).getString(OUTBOX, null) ?: "[]") }.getOrDefault(JSONArray())

    fun form(c: Context): ScoutForm? {
        val s = WatchStore.summary(c)
        return if (s.allowed("scout")) ScoutForm.parse(s.raw?.optJSONObject("scout")) else null
    }

    /** Entries not yet confirmed by the phone. */
    fun waiting(c: Context): Int = synchronized(lock) { read(c).length() }

    /** Entries the phone has confirmed since the app was installed. */
    fun sentTotal(c: Context): Int = prefs(c).getInt(SENT_TOTAL, 0)

    /** Last refusal from the phone ("denied" when the user may not scout), shown on the app screen. */
    fun lastProblem(c: Context): String? = prefs(c).getString("scout_problem", null)

    fun add(c: Context, eventKey: String, match: FormMatch, team: Int, data: JSONObject) {
        val entry = JSONObject()
            .put("id", UUID.randomUUID().toString())
            .put("eventKey", eventKey)
            .put("matchKey", match.key)
            .put("matchNumber", match.number)
            .put("targetTeamNumber", team)
            .put("data", data)
            .put("scoutedAt", System.currentTimeMillis() / 1000)
        synchronized(lock) {
            val list = read(c)
            list.put(entry)
            prefs(c).edit().putString(OUTBOX, list.toString()).commit()
        }
        flush(c)
    }

    /** Sends every waiting entry to the phone. Safe to call often. */
    fun flush(c: Context) {
        val app = c.applicationContext
        val entries = synchronized(lock) { read(app).objects() }
        if (entries.isEmpty()) return
        Wearable.getNodeClient(app).connectedNodes.addOnSuccessListener { nodes ->
            val msg = Wearable.getMessageClient(app)
            nodes.forEach { node -> entries.forEach { e -> msg.sendMessage(node.id, ENTRY_PATH, e.toString().toByteArray()) } }
        }
    }

    /** The phone's reply: "<id>:queued" removes the entry; "<id>:denied" keeps it and notes why. */
    fun ack(c: Context, reply: String) {
        val id = reply.substringBefore(':')
        val status = reply.substringAfter(':', "")
        if (status == "queued" || status == "bad") {
            synchronized(lock) {
                val list = read(c)
                val kept = JSONArray()
                var removed = false
                list.objects().forEach { if (it.optString("id") == id) removed = true else kept.put(it) }
                if (removed) {
                    prefs(c).edit()
                        .putString(OUTBOX, kept.toString())
                        .putInt(SENT_TOTAL, sentTotal(c) + if (status == "queued") 1 else 0)
                        .remove("scout_problem")
                        .commit()
                }
            }
        } else {
            prefs(c).edit().putString(
                "scout_problem",
                when (status) {
                    "denied" -> "The phone refused: your role can't scout, or you're signed out."
                    "full" -> "The phone has too many entries waiting. Open the app on the phone."
                    else -> "The phone couldn't take an entry."
                },
            ).apply()
        }
        WatchStore.listener?.invoke()
    }
}
