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
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/**
 * Installs the update [WatchUpdateService] received. The phone opens this on the watch once the APK is checked
 * (obsidianscout-wear://install). Runs in the foreground, so it may open the installer's confirmation screen.
 */
class InstallUpdateActivity : Activity() {
    private lateinit var text: TextView
    private lateinit var retryButton: Button
    private lateinit var settingsButton: Button
    private var committed = false
    /** Set once the install failed or was cancelled: show why rather than starting over on every resume. */
    private var stopped = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState != null) {
            committed = savedInstanceState.getBoolean(STATE_COMMITTED, false)
            stopped = savedInstanceState.getBoolean(STATE_STOPPED, false)
        }
        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(32, 32, 32, 32)
        }
        text = TextView(this).apply {
            gravity = Gravity.CENTER
            textSize = 14f
        }
        retryButton = Button(this).apply {
            setText(R.string.update_retry)
            visibility = View.GONE
            setOnClickListener {
                stopped = false
                committed = false
                hideActions()
                start()
            }
        }
        settingsButton = Button(this).apply {
            setText(R.string.update_open_settings)
            visibility = View.GONE
            setOnClickListener { openInstallSettings() }
        }
        container.addView(text)
        container.addView(retryButton)
        container.addView(settingsButton)
        val scroll = ScrollView(this).apply {
            isFillViewport = true
            addView(container)
        }
        setContentView(scroll)
        // Recreated while a session was running: wait for its status rather than committing another.
        if (intent?.action == ACTION_STATUS) committed = true
        handleStatus(intent)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(STATE_COMMITTED, committed)
        outState.putBoolean(STATE_STOPPED, stopped)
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

    private fun hideActions() {
        retryButton.visibility = View.GONE
        settingsButton.visibility = View.GONE
    }

    private fun openInstallSettings() {
        try {
            startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
        } catch (e: ActivityNotFoundException) {
            text.text = getString(R.string.update_no_permission_screen)
            settingsButton.visibility = View.GONE
        }
    }

    private fun start() {
        val apk = WatchUpdate.apkFile(this)
        if (!apk.isFile) {
            hideActions()
            text.text = getString(R.string.update_none)
            return
        }
        // The check ran when the file arrived; run it again in case the app was updated some other way since.
        val check = WatchUpdate.check(this, apk)
        if (!check.startsWith("ready:")) {
            apk.delete()
            hideActions()
            text.text = if (check.startsWith("up_to_date:")) getString(R.string.update_current) else check.removePrefix("error:")
            return
        }
        hideActions()
        committed = true
        text.text = getString(R.string.update_installing, check.removePrefix("ready:"))
        try {
            commit(apk)
        } catch (e: Exception) {
            committed = false
            stopped = true
            text.text = e.message ?: getString(R.string.update_needs_permission)
            retryButton.visibility = View.VISIBLE
            settingsButton.visibility = View.VISIBLE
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
                val confirm = if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_INTENT)
                }
                if (confirm != null) startActivity(confirm)
            }
            // On success the system restarts us as the new version; this rarely gets to run.
            PackageInstaller.STATUS_SUCCESS -> {
                WatchUpdate.apkFile(this).delete()
                hideActions()
                text.text = getString(R.string.update_done)
            }
            else -> {
                committed = false
                stopped = true
                text.text = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: getString(R.string.update_failed)
                retryButton.visibility = View.VISIBLE
                settingsButton.visibility = if (!packageManager.canRequestPackageInstalls()) View.VISIBLE else View.GONE
            }
        }
    }

    companion object {
        private const val ACTION_STATUS = "com.obsidianscout.obsidianscout_app.wear.INSTALL_STATUS"
        private const val STATE_COMMITTED = "committed"
        private const val STATE_STOPPED = "stopped"
    }
}
