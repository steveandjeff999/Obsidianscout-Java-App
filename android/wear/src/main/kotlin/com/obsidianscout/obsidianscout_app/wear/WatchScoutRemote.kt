package com.obsidianscout.obsidianscout_app.wear

import android.content.Context
import com.google.android.gms.wearable.Wearable
import org.json.JSONObject

data class RemoteOption(val label: String, val value: String)

data class RemoteField(
    val id: String,
    val label: String,
    val type: String,
    val value: Any?,
    val min: Int?,
    val max: Int?,
    val step: Int,
    val options: List<RemoteOption>,
) {
    val kind: String get() = type.lowercase()

    fun isBool(): Boolean = kind in setOf("boolean", "toggle", "checkbox")

    fun isChoice(): Boolean = kind in setOf("select", "dropdown", "radio", "choice") && options.isNotEmpty()

    fun displayValue(): String = when {
        isBool() -> if (value == true || value == 1 || value == "true") "YES" else "NO"
        isChoice() -> {
            val cur = value?.toString().orEmpty()
            options.firstOrNull { it.value == cur }?.label ?: cur.ifEmpty { options.first().label }
        }
        value is Number -> value.toInt().toString()
        else -> (value?.toString()?.takeIf { it.isNotEmpty() && it != "null" }) ?: (min ?: 0).toString()
    }

    fun hintText(): String = when {
        isBool() -> "Tap or rotate to toggle"
        isChoice() -> "Tap next · Hold prev"
        else -> "Tap +$step · Hold -$step"
    }
}

data class RemoteScoutState(
    val active: Boolean = false,
    val match: String = "",
    val team: Int = 0,
    val phase: String = "auto",
    val phases: List<String> = listOf("auto", "teleop", "endgame", "postmatch"),
    val fieldIndex: Int = 0,
    val canUndo: Boolean = false,
    val fields: List<RemoteField> = emptyList(),
) {
    val currentField: RemoteField?
        get() = if (fields.isEmpty()) null else fields[fieldIndex.coerceIn(0, fields.lastIndex)]

    companion object {
        fun parse(raw: String?): RemoteScoutState {
            val o = runCatching { JSONObject(raw ?: return RemoteScoutState()) }.getOrNull()
                ?: return RemoteScoutState()
            if (!o.optBoolean("active", false)) return RemoteScoutState(active = false)

            val phasesArr = o.optJSONArray("phases")
            val phases = if (phasesArr != null && phasesArr.length() > 0) {
                (0 until phasesArr.length()).map { phasesArr.optString(it) }.filter { it.isNotEmpty() }
            } else {
                listOf("auto", "teleop", "endgame", "postmatch")
            }

            val fieldsArr = o.optJSONArray("fields")
            val fields = (0 until (fieldsArr?.length() ?: 0)).mapNotNull { i ->
                val f = fieldsArr!!.optJSONObject(i) ?: return@mapNotNull null
                val id = f.optString("id")
                if (id.isEmpty()) return@mapNotNull null
                val optsArr = f.optJSONArray("options")
                val opts = (0 until (optsArr?.length() ?: 0)).mapNotNull { j ->
                    val opt = optsArr!!.optJSONObject(j) ?: return@mapNotNull null
                    val lbl = opt.optString("label")
                    val v = opt.optString("value", lbl)
                    RemoteOption(lbl, v)
                }
                RemoteField(
                    id = id,
                    label = f.optString("label", id),
                    type = f.optString("type", "counter"),
                    value = if (f.has("value") && !f.isNull("value")) f.get("value") else null,
                    min = if (f.has("min") && !f.isNull("min")) f.optInt("min") else null,
                    max = if (f.has("max") && !f.isNull("max")) f.optInt("max") else null,
                    step = f.optInt("step", 1).coerceAtLeast(1),
                    options = opts,
                )
            }

            return RemoteScoutState(
                active = true,
                match = o.optString("match"),
                team = o.optInt("team", 0),
                phase = o.optString("phase", "auto"),
                phases = phases,
                fieldIndex = o.optInt("fieldIndex", 0),
                canUndo = o.optBoolean("canUndo", false),
                fields = fields,
            )
        }
    }
}

/**
 * Live phone-accessory bridge for Match Scouting.
 */
object WatchScoutRemote {
    const val STATE_PATH = "/obsidianscout/scout-remote/state"
    const val ACTION_PATH = "/obsidianscout/scout-remote/action"

    @Volatile
    var current: RemoteScoutState = RemoteScoutState()
        private set

    @Volatile
    var listener: ((RemoteScoutState) -> Unit)? = null

    fun onState(context: Context, rawJson: String) {
        val parsed = RemoteScoutState.parse(rawJson)
        current = parsed
        listener?.invoke(parsed)
    }

    fun sendAction(context: Context, action: String, fieldId: String? = null) {
        val app = context.applicationContext
        val payload = JSONObject().put("action", action)
        if (!fieldId.isNullOrEmpty()) payload.put("fieldId", fieldId)
        val bytes = payload.toString().toByteArray()
        runCatching {
            Wearable.getNodeClient(app).connectedNodes.addOnSuccessListener { nodes ->
                val messages = Wearable.getMessageClient(app)
                nodes.forEach { node -> messages.sendMessage(node.id, ACTION_PATH, bytes) }
            }
        }
    }
}
