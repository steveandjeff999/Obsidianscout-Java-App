package com.obsidianscout.obsidianscout_app.wear

import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.WearableListenerService

/** Stores each summary the phone sends and redraws the tiles and complications; takes the phone's scouting replies. */
class PhoneDataListenerService : WearableListenerService() {
    override fun onDataChanged(events: DataEventBuffer) {
        events.forEach { e ->
            if (e.type == DataEvent.TYPE_CHANGED && e.dataItem.uri.path == "/obsidianscout/next-matches") {
                DataMapItem.fromDataItem(e.dataItem).dataMap.getString("json")?.let { WatchStore.save(this, it) }
            }
        }
        // The phone is reachable: send any scouting entries it hasn't confirmed yet.
        WatchScout.flush(this)
    }

    override fun onMessageReceived(event: MessageEvent) {
        when (event.path) {
            WatchScout.ACK_PATH -> WatchScout.ack(this, String(event.data))
            WatchScoutRemote.STATE_PATH -> WatchScoutRemote.onState(this, String(event.data))
            WatchNotify.PATH -> WatchNotify.show(this, String(event.data))
        }
    }
}
