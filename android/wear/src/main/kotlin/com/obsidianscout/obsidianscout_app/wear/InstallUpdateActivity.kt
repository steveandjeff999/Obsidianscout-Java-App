package com.obsidianscout.obsidianscout_app.wear

import android.app.Activity
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.Gravity
import android.widget.TextView

/**
 * Installs the update [WatchUpdateService] received. The phone opens this on the watch once the APK is checked
 * (obsidianscout-wear://install). Runs in the foreground, so it may open the installer's confirmation screen.
 */
class InstallUpdateActivity : Activity() {
    private lateinit var text: TextView
    private var askedPermission = false
    private var committed = false
    /** Set once the install failed or was cancelled: show why rather than starting over on every resume. */
    private var stopped = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        text = TextView(this).apply {
            gravity = Gravity.CENTER
            setPadding(32, 32, 32, 32)
            textSize = 14f
        }
        setContentView(text)
        // Recreated while a session was running: wait for its status rather than committing another.
        if (intent?.action == ACTION_STATUS) committed = true
        handleStatus(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleStatus(intent)
    }

    override fun onResume() {
        super.onResume()
        if (!committed && !stopped) start()
    }

    private fun start() {
        val apk = WatchUpdate.apkFile(this)
        if (!apk.isFile) {
            text.text = getString(R.string.update_none)
            return
        }
        // The check ran when the file arrived; run it again in case the app was updated some other way since.
        val check = WatchUpdate.check(this, apk)
        if (!check.startsWith("ready:")) {
            apk.delete()
            text.text = if (check.startsWith("up_to_date:")) getString(R.string.update_current) else check.removePrefix("error:")
            return
        }
        if (!packageManager.canRequestPackageInstalls()) {
            if (askedPermission) {
                text.text = getString(R.string.update_needs_permission)
                return
            }
            askedPermission = true
            text.text = getString(R.string.update_needs_permission)
            try {
                startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
            } catch (e: ActivityNotFoundException) {
                text.text = getString(R.string.update_no_permission_screen)
            }
            return
        }
        committed = true
        text.text = getString(R.string.update_installing, check.removePrefix("ready:"))
        try {
            commit(apk)
        } catch (e: Exception) {
            committed = false
            text.text = e.message ?: getString(R.string.update_failed)
        }
    }

    private fun commit(apk: java.io.File) {
        val installer = packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
            setAppPackageName(packageName)
            if (Build.VERSION.SDK_INT >= 31) setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_REQUIRED)
        }
        val id = installer.createSession(params)
        installer.openSession(id).use { session ->
            session.openWrite("base.apk", 0, apk.length()).use { out ->
                apk.inputStream().use { it.copyTo(out) }
                session.fsync(out)
            }
            val status = PendingIntent.getActivity(
                this, id,
                Intent(this, InstallUpdateActivity::class.java).setAction(ACTION_STATUS),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
            )
            session.commit(status.intentSender)
        }
    }

    private fun handleStatus(intent: Intent?) {
        if (intent?.action != ACTION_STATUS) return
        when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                @Suppress("DEPRECATION")
                val confirm = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                if (confirm != null) startActivity(confirm)
            }
            // On success the system restarts us as the new version; this rarely gets to run.
            PackageInstaller.STATUS_SUCCESS -> {
                WatchUpdate.apkFile(this).delete()
                text.text = getString(R.string.update_done)
            }
            else -> {
                committed = false
                stopped = true
                text.text = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: getString(R.string.update_failed)
            }
        }
    }

    companion object {
        private const val ACTION_STATUS = "com.obsidianscout.obsidianscout_app.wear.INSTALL_STATUS"
    }
}
