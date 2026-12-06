package com.obsidianscout.obsidianscout_app.wear

import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.WearableListenerService

/** Stores each summary the phone sends and redraws the tile and complications. */
class PhoneDataListenerService : WearableListenerService() {
    override fun onDataChanged(events: DataEventBuffer) {
        events.forEach { e ->
            if (e.type == DataEvent.TYPE_CHANGED && e.dataItem.uri.path == "/obsidianscout/next-matches") {
                DataMapItem.fromDataItem(e.dataItem).dataMap.getString("json")?.let { WatchStore.save(this, it) }
            }
        }
    }
}
