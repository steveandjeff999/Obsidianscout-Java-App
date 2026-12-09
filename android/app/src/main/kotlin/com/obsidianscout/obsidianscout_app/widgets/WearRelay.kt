package com.obsidianscout.obsidianscout_app.widgets

import android.content.Context
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService
import org.json.JSONArray
import org.json.JSONObject

/**
 * Wear OS relay (#49). The watch never talks to the server: the phone sends it a summary of the widget snapshot
 * through the Wear Data Layer, and the watch app, tiles and complications draw from that.
 *
 * Role locking: the server leaves out of the snapshot every section the user's role may not see, and this relay
 * also sends only the sections whose widget the snapshot allows (`allowed`), so the watch shows exactly what the
 * phone widgets would. The scouting form goes only to users who may open the Scout page; the watch hides
 * everything else and turns off the tiles and complications the user may not have.
 *
 * The watch says "hello" when a tile, complication or reminder is in use, which keeps the phone's widget refresh
 * running even with no home-screen widget placed, and "bye" when none is.
 */
object WearRelay {
    const val PATH = "/obsidianscout/next-matches"
    const val HELLO = "/obsidianscout/hello"
    const val BYE = "/obsidianscout/bye"
    /** The watch app's Refresh button: send the summary now, even with no tile or complication in use. */
    const val REFRESH = "/obsidianscout/refresh"
    const val SCOUT_REMOTE_STATE = "/obsidianscout/scout-remote/state"
    const val SCOUT_REMOTE_ACTION = "/obsidianscout/scout-remote/action"
    const val NOTIFY_PATH = "/obsidianscout/notify"
    private const val ACTIVE = "wear_relay_active"
    private const val LAST = "wear_relay_last"
    /** The match scouting form the app wrote for the watch (lib/services/watch_scout_bridge.dart). */
    const val SCOUT_FORM = "watch_scout_form_v1"

    @Volatile
    var onScoutRemoteAction: ((String) -> Unit)? = null

    /** Sends a fire-and-forget message to all connected watches. */
    fun sendMessageToWatches(context: Context, path: String, payload: String) {
        val app = context.applicationContext
        val bytes = payload.toByteArray()
        runCatching {
            Wearable.getNodeClient(app).connectedNodes.addOnSuccessListener { nodes ->
                val messages = Wearable.getMessageClient(app)
                nodes.forEach { node -> messages.sendMessage(node.id, path, bytes) }
            }
        }
    }

    /** Widget kinds the watch has a tile or screen for, in the snapshot's `widgets` names. */
    private val KINDS = listOf("next_match", "schedule", "predictor", "assignments", "battery", "checklist", "rankings", "chat")

    fun active(context: Context) = WidgetPrefs.of(context).getBoolean(ACTIVE, false)

    fun setActive(context: Context, on: Boolean) {
        WidgetPrefs.of(context).edit().putBoolean(ACTIVE, on).apply()
    }

    private fun label(ref: WMatchRef) = matchLabel(ref.compLevel, ref.set, ref.number, ref.label)

    private fun matchLabel(compLevel: String?, set: Int?, number: Int?, fallback: String): String {
        val n = number ?: return fallback
        return when ((compLevel ?: "").lowercase()) {
            "qm", "q", "qual", "qualification" -> "Q$n"
            "p", "pr", "pm", "practice" -> "P$n"
            "qf" -> "QF${set ?: 1}-$n"
            "sf" -> "SF${set ?: 1}-$n"
            "f" -> "F$n"
            "playoff", "playoffs" -> "M${set ?: n}"
            else -> fallback.ifEmpty { "${compLevel.orEmpty().uppercase()} $n" }
        }
    }

    private fun num(k: String) = k.removePrefix("frc").removePrefix("ftc")

    /** Whether the user may open [page]: the server snapshot's answer, or the app's own until one arrives. */
    private fun page(snapshot: Snapshot, local: LocalState, page: String) =
        if (snapshot.present) snapshot.page(page) else local.signedIn && local.pages[page] == true

    /** Whether the user may have the [kind] widget (and so the watch tile or screen for it). */
    private fun allowed(snapshot: Snapshot, local: LocalState, kind: String) =
        if (snapshot.present) snapshot.allowed(kind) else local.signedIn && local.widgets[kind] == true

    /** The summary the watch shows. Pure apart from its arguments; times are epoch seconds. */
    internal fun summary(snapshot: Snapshot, local: LocalState, scoutForm: String?, now: Long): JSONObject {
        val o = JSONObject().put("v", 2)
        if (!snapshot.present && !local.signedIn) return o.put("signedOut", true)
        if (snapshot.signedOut) return o.put("signedOut", true)
        val access = JSONObject()
        KINDS.forEach { access.put(it, allowed(snapshot, local, it)) }
        // The app writes its own answer for the Scout page (ApiService.hasPageAccess) with every account change, so
        // it wins; the snapshot's answer covers an app version that didn't write one.
        val canScout = local.signedIn && (local.pages["scout"] ?: page(snapshot, local, "scout"))
        access.put("scout", canScout)
        o.put("allowed", access)
        o.put("teamNumber", snapshot.teamNumber)
        snapshot.eventName?.let { o.put("event", it) }
        o.put("generatedAt", snapshot.generatedAt)
        o.put("pendingUploads", local.pendingUploads)

        val us = "frc${snapshot.teamNumber}"
        if (access.optBoolean("next_match") || access.optBoolean("schedule")) {
            val ours = snapshot.matches.filter { it.alliance != null }
            val chosen = if (ours.isNotEmpty()) {
                val up = snapshot.ourUpcoming(now)
                val past = ours.filter { m -> up.none { it.key == m.key } }
                (up + past).take(25)
            } else {
                snapshot.eventUpcoming(now).ifEmpty { snapshot.matches }.take(20)
            }
            val arr = JSONArray()
            for (m in chosen) {
                val oursList = if (m.alliance == "blue") m.blue else m.red
                val theirsList = if (m.alliance == "blue") m.red else m.blue
                val item = JSONObject()
                    .put("label", m.label)
                    .put("alliance", m.alliance ?: "")
                    .put("start", m.start ?: 0L)
                    .put("played", m.played)
                    .put("partners", JSONArray(oursList.filter { it != us && num(it) != "${snapshot.teamNumber}" }.map(::num)))
                    .put("opponents", JSONArray(theirsList.map(::num)))
                m.redScore?.let { item.put("redScore", it) }
                m.blueScore?.let { item.put("blueScore", it) }
                arr.put(item)
            }
            o.put("matches", arr)
        }

        if (access.optBoolean("predictor")) {
            snapshot.prediction(now)?.let { p ->
                o.put(
                    "prediction", JSONObject()
                        .put("label", p.match?.let(::label) ?: p.label)
                        .put("alliance", p.alliance ?: "")
                        .put("red", p.red)
                        .put("blue", p.blue)
                        .put("redWinProb", p.redWinProb ?: JSONObject.NULL)
                )
            }
        }

        if (access.optBoolean("assignments") && snapshot.hasAssignments) {
            val arr = JSONArray()
            snapshot.assignmentsUpcoming(now).take(5).forEach { a ->
                arr.put(
                    JSONObject()
                        .put("type", a.type)
                        .put("label", if (a.type == "PIT") "Pit" else matchLabel(a.compLevel, null, a.number, ""))
                        .put("matchKey", a.matchKey ?: "")
                        .put("team", a.team ?: 0)
                        .put("alliance", a.alliance ?: "")
                        .put("start", a.predicted ?: 0L)
                )
            }
            o.put(
                "assignments", JSONObject()
                    .put("remaining", snapshot.assignmentsRemaining)
                    .put("pitOpen", snapshot.pitOpen)
                    .put("upcoming", arr)
            )
        }

        if (access.optBoolean("battery") && snapshot.hasBattery) {
            val arr = JSONArray()
            snapshot.batterySlots.filter { snapshot.isUpOrAhead(it.match, now) }.take(4).forEach { s ->
                arr.put(JSONObject().put("label", label(s.match)).put("battery", s.battery ?: "").put("start", s.match.predicted ?: 0L))
            }
            o.put("battery", JSONObject().put("count", snapshot.batteryCount).put("slots", arr))
        }

        if (access.optBoolean("checklist") && snapshot.hasChecklist) {
            val (match, lists) = snapshot.checklistNow(now)
            val arr = JSONArray()
            lists.filter { it.due }.take(4).forEach { l ->
                arr.put(
                    JSONObject()
                        .put("title", l.title)
                        .put("done", l.done)
                        .put("total", l.items.size)
                        .put("todo", JSONArray(l.items.filter { !it.checked }.take(8).map { it.text.take(80) }))
                )
            }
            o.put("checklist", JSONObject().put("match", match?.let(::label) ?: "").put("lists", arr))
        }

        if (access.optBoolean("rankings")) {
            snapshot.rankings?.let { r ->
                fun row(x: WRankRow) = JSONObject()
                    .put("team", x.team)
                    .put("rank", x.rank ?: 0)
                    .put("projected", x.projectedRank ?: 0)
                    .put("record", "${x.wins}-${x.losses}-${x.ties}")
                    .put("rp", x.rp)
                o.put(
                    "rankings", JSONObject()
                        .put("ours", r.ours?.let(::row) ?: JSONObject.NULL)
                        .put("probTopSeeds", r.probTopSeeds ?: JSONObject.NULL)
                        .put("top", JSONArray(r.top.map(::row)))
                        .put("qualsComplete", r.qualsComplete)
                        .put("official", r.official)
                )
            }
        }

        if (access.optBoolean("chat")) {
            snapshot.chat?.let { c ->
                o.put(
                    "chat", JSONObject()
                        .put("unread", c.unread)
                        .put("mentions", c.mentions)
                        .put("groups", JSONArray(c.groups.filter { it.unread > 0 }.take(6).map {
                            JSONObject().put("group", it.group).put("unread", it.unread).put("mentions", it.mentions)
                        }))
                )
            }
        }

        if (canScout) {
            scoutForm?.let { runCatching { JSONObject(it) }.getOrNull() }?.takeIf { it.has("fields") }?.let { o.put("scout", it) }
        }
        return o
    }

    /** Sends the summary when it changed since the last send. [force] sends even when no tile or complication is in use. */
    fun push(context: Context, force: Boolean = false) {
        if (!force && !active(context)) return
        val app = context.applicationContext
        val prefs = WidgetPrefs.of(app)
        val json = summary(
            WidgetPrefs.snapshot(app), WidgetPrefs.local(app), prefs.getString(SCOUT_FORM, null), System.currentTimeMillis() / 1000,
        ).toString()
        if (prefs.getString(LAST, null) == json) return
        runCatching {
            val req = PutDataMapRequest.create(PATH).apply {
                dataMap.putString("json", json)
                dataMap.putLong("sentAt", System.currentTimeMillis())
            }.asPutDataRequest().setUrgent()
            Wearable.getDataClient(app).putDataItem(req).addOnSuccessListener {
                prefs.edit().putString(LAST, json).apply()
            }
        }
    }
}

/** Receives the watch's hello / bye / refresh and scouting entries. Declared with the Wear MESSAGE_RECEIVED filter. */
class WearRelayListenerService : WearableListenerService() {
    override fun onMessageReceived(event: MessageEvent) {
        when (event.path) {
            WearRelay.HELLO -> {
                WearRelay.setActive(this, true)
                // Send even an unchanged summary: the watch may be new or reset.
                WidgetPrefs.of(this).edit().remove("wear_relay_last").apply()
                WearRelay.push(this)
                WidgetScheduler.ensurePeriodic(this)
                WidgetPollReceiver.triggerNow(this, force = true)
            }
            WearRelay.REFRESH -> {
                WidgetPrefs.of(this).edit().remove("wear_relay_last").apply()
                WearRelay.push(this, force = true)
                // Fetch fresh data too; when it lands, it reaches the watch even if the phone screen is off.
                WidgetPollReceiver.triggerNow(this, force = true)
            }
            WearRelay.BYE -> {
                WearRelay.setActive(this, false)
                WidgetScheduler.stopIfUnused(this)
            }
            WatchScoutInbox.ENTRY_PATH -> {
                val result = WatchScoutInbox.receive(this, String(event.data))
                runCatching {
                    Tasks.await(Wearable.getMessageClient(this).sendMessage(event.sourceNodeId, WatchScoutInbox.ACK_PATH, result.toByteArray()))
                }
            }
            WearRelay.SCOUT_REMOTE_ACTION -> {
                WearRelay.onScoutRemoteAction?.invoke(String(event.data))
            }
        }
    }
}
