package com.obsidianscout.obsidianscout_app

import android.content.Intent
import android.content.IntentFilter
import android.hardware.input.InputManager
import android.os.BatteryManager
import android.os.StatFs
import android.os.Handler
import android.view.KeyEvent
import android.view.MotionEvent
import com.obsidianscout.obsidianscout_app.widgets.WidgetAccessGate
import com.obsidianscout.obsidianscout_app.widgets.WidgetScheduler
import com.obsidianscout.obsidianscout_app.widgets.WidgetUpdater
import com.obsidianscout.obsidianscout_app.widgets.WearRelay
import com.obsidianscout.obsidianscout_app.widgets.WatchScoutInbox
import com.obsidianscout.obsidianscout_app.widgets.WidgetPrefs
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.flame_engine.gamepads_android.GamepadsCompatibleActivity

class MainActivity : FlutterFragmentActivity(), GamepadsCompatibleActivity {
    private var keyListener: ((KeyEvent) -> Boolean)? = null
    private var motionListener: ((MotionEvent) -> Boolean)? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Home-screen widgets: the app tells native code which widgets this user may have (lib/services/home_widget_service.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "obsidianscout/widgets").setMethodCallHandler { call, result ->
            when (call.method) {
                "applyAccess" -> {
                    @Suppress("UNCHECKED_CAST")
                    val widgets = (call.argument<Map<String, Any?>>("widgets") ?: emptyMap()).mapValues { it.value == true }
                    WidgetAccessGate.apply(applicationContext, widgets, onlyEnable = call.argument<Boolean>("onlyEnable") == true)
                    if (WidgetUpdater.anyPlaced(applicationContext)) {
                        WidgetScheduler.ensurePeriodic(applicationContext)
                        WidgetScheduler.armClock(applicationContext)
                        WidgetScheduler.armPoll(applicationContext)
                    } else {
                        WidgetScheduler.stopIfUnused(applicationContext)
                    }
                    result.success(true)
                }
                // The app wrote a new snapshot: pass it on to a paired watch (#49).
                "wearSync" -> {
                    WearRelay.push(applicationContext, force = true)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        // Scouting on the watch (lib/services/watch_scout_bridge.dart): the form it shows, and the entries it sends.
        val watchScout = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "obsidianscout/watch_scout")
        // Entries arriving while the app runs: tell the app to upload them now.
        WatchScoutInbox.onArrived = { runOnUiThread { watchScout.invokeMethod("entriesArrived", null) } }
        WearRelay.onScoutRemoteAction = { json -> runOnUiThread { watchScout.invokeMethod("remoteAction", json) } }
        watchScout.setMethodCallHandler { call, result ->
            when (call.method) {
                // The match scouting form for the watch; null clears it.
                "setForm" -> {
                    val json = call.argument<String>("json")
                    WidgetPrefs.of(applicationContext).edit().apply {
                        if (json.isNullOrEmpty()) remove(WearRelay.SCOUT_FORM) else putString(WearRelay.SCOUT_FORM, json)
                    }.commit()
                    WearRelay.push(applicationContext, force = true)
                    result.success(true)
                }
                "sendRemoteState" -> {
                    val json = call.argument<String>("json")
                    if (json != null) {
                        WearRelay.sendMessageToWatches(applicationContext, WearRelay.SCOUT_REMOTE_STATE, json)
                    }
                    result.success(true)
                }
                "notifyWatch" -> {
                    val json = call.argument<String>("json")
                    if (json != null) {
                        WearRelay.sendMessageToWatches(applicationContext, WearRelay.NOTIFY_PATH, json)
                    }
                    result.success(true)
                }
                "takeEntries" -> result.success(WatchScoutInbox.pending(applicationContext))
                "ackEntries" -> {
                    WatchScoutInbox.remove(applicationContext, call.argument<List<String>>("ids").orEmpty())
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        // Battery and free storage for the low-battery / low-storage warning (#76, lib/services/device_status_service.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "obsidianscout/device").setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> {
                    val battery = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
                    val level = battery?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
                    val scale = battery?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
                    val status = battery?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
                    val pct = if (level >= 0 && scale > 0) (level * 100 / scale) else null
                    val charging = status == BatteryManager.BATTERY_STATUS_CHARGING || status == BatteryManager.BATTERY_STATUS_FULL
                    val freeMb = try {
                        val stat = StatFs(filesDir.absolutePath)
                        (stat.availableBytes / (1024L * 1024L)).toInt()
                    } catch (e: Exception) {
                        null
                    }
                    result.success(mapOf("batteryPct" to pct, "charging" to charging, "freeStorageMb" to freeMb))
                }
                else -> result.notImplemented()
            }
        }
        // Self-updates for APKs installed from GitHub releases (lib/services/app_update_io.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "obsidianscout/app_update").setMethodCallHandler { call, result ->
            when (call.method) {
                "installerPackage" -> result.success(AppUpdater.installerPackage(applicationContext))
                "installApk" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("bad_args", "path is required", null)
                    } else {
                        try {
                            result.success(AppUpdater.installApk(this, path))
                        } catch (e: Exception) {
                            result.error("install_failed", e.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
        // Sends watch-app updates to a paired Wear OS watch (lib/services/watch_install_service.dart).
        val watchInstall = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "obsidianscout/watch_install")
        watchInstall.setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> Thread {
                    val status = WatchInstaller.status(applicationContext)
                    runOnUiThread { result.success(status) }
                }.start()
                "send" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("bad_args", "path is required", null)
                    } else {
                        Thread {
                            val sent = try {
                                WatchInstaller.send(applicationContext, path) { stage, sentBytes, totalBytes ->
                                    runOnUiThread {
                                        watchInstall.invokeMethod(
                                            "progress",
                                            mapOf("stage" to stage, "sent" to sentBytes, "total" to totalBytes),
                                        )
                                    }
                                }
                            } catch (e: Exception) {
                                mapOf("status" to "error", "message" to (e.message ?: "Couldn't send to the watch."))
                            }
                            runOnUiThread { result.success(sent) }
                        }.start()
                    }
                }
                else -> result.notImplemented()
            }
        }
        // Saves app downloads to the shared Downloads folder (lib/services/file_download_io.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "obsidianscout/downloads").setMethodCallHandler { call, result ->
            when (call.method) {
                "saveToDownloads" -> {
                    val filename = call.argument<String>("filename")
                    val mimeType = call.argument<String>("mimeType")
                    val bytes = call.argument<ByteArray>("bytes")
                    if (filename == null || mimeType == null || bytes == null) {
                        result.error("bad_args", "filename, mimeType and bytes are required", null)
                    } else {
                        Thread {
                            try {
                                val saved = DownloadsSaver.save(applicationContext, filename, mimeType, bytes)
                                runOnUiThread { result.success(saved) }
                            } catch (e: DownloadsSaver.NeedsPermission) {
                                runOnUiThread { result.error("needs_permission", e.message, null) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("save_failed", e.message, null) }
                            }
                        }.start()
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        WatchScoutInbox.onArrived = null
        WearRelay.onScoutRemoteAction = null
        super.onDestroy()
    }

    override fun dispatchGenericMotionEvent(motionEvent: MotionEvent): Boolean {
        if (motionListener?.invoke(motionEvent) == true) {
            return true
        }
        return super.dispatchGenericMotionEvent(motionEvent)
    }

    override fun dispatchKeyEvent(keyEvent: KeyEvent): Boolean {
        // Let gamepads plugin process the key event; do not block system back navigation
        val handledByGamepad = if (keyEvent.keyCode != KeyEvent.KEYCODE_BACK) {
            keyListener?.invoke(keyEvent) == true
        } else {
            keyListener?.invoke(keyEvent)
            false
        }
        if (handledByGamepad) {
            return true
        }
        return super.dispatchKeyEvent(keyEvent)
    }

    override fun registerInputDeviceListener(listener: InputManager.InputDeviceListener, handler: Handler?) {
        val inputManager = getSystemService(INPUT_SERVICE) as InputManager
        inputManager.registerInputDeviceListener(listener, handler)
    }

    override fun registerKeyEventHandler(handler: (KeyEvent) -> Boolean) {
        keyListener = handler
    }

    override fun registerMotionEventHandler(handler: (MotionEvent) -> Boolean) {
        motionListener = handler
    }
}

