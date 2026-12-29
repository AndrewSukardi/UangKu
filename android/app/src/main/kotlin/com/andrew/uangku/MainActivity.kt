package com.andrew.uangku

import android.app.UiModeManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.util.TypedValue
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel


class MainActivity : FlutterActivity() {
    private val backups = BackupFiles(this)

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        pendingRequests.remove(requestCode)
        if (!backups.onResult(requestCode, resultCode, data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    private var privacyView: View? = null
    private val privacyPreferences by lazy { getSharedPreferences("privacy", MODE_PRIVATE) }
    private var privacyEnabled = false
    private val pendingRequests = mutableMapOf<Int, String?>()
    private var resumed = false
    private var launchComplete = false

    // A translucent picker owns focus. On launchers that signal Home or
    // Overview, cover our part of the live task behind that picker as well.
    private val navigationReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (!privacyEnabled || resumed) return
            when (intent.getStringExtra("reason")) {
                "recentapps", "homekey" -> {
                    protectPausedWindow(true)
                    showPrivacyScreen()
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The old alias may be the only enabled launcher after an upgrade.
        if (isIconEnabled("glass")) setLauncherIcon("aqua")
        applyPrivacy(privacyPreferences.getBoolean("enabled", false))
    }

    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()
        if (!launchComplete) {
            // Flutter hides its surface when Files covers the activity. Don't
            // expose the launch artwork between that surface and the picker.
            window.setBackgroundDrawableResource(R.drawable.background)
            launchComplete = true
        }
    }

    private fun applyPrivacy(enabled: Boolean) {
        privacyEnabled = enabled
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            // Protect the system snapshot independently of the live cover, even
            // when a document or photo picker is in front of our activity.
            setRecentsScreenshotEnabled(!enabled)
        }
        protectPausedWindow(enabled && !resumed)
        if (!enabled) hidePrivacyScreen()
    }

    private val launcherComponents by lazy {
        mapOf(
            "aqua" to ComponentName(this, "com.andrew.uangku.LauncherAqua"),
            // Preserve the enabled launcher alias across upgrades from Lavender.
            "white" to ComponentName(this, "com.andrew.uangku.LauncherLavender"),
            "midnight" to ComponentName(this, "com.andrew.uangku.LauncherMidnight"),
            "glass" to ComponentName(this, "com.andrew.uangku.LauncherGlass"),
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.andrew.uangku/backups")
            .setMethodCallHandler(backups)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.andrew.uangku/appearance")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getPrivacyScreen" -> result.success(privacyEnabled)
                    "setPrivacyScreen" -> {
                        val enabled = call.arguments as? Boolean
                        if (enabled == null) {
                            result.error("invalid_privacy", "Expected a boolean", null)
                        } else {
                            applyPrivacy(enabled)
                            privacyPreferences.edit().putBoolean("enabled", enabled).apply()
                            result.success(null)
                        }
                    }
                    "getLaunchArtwork" -> {
                        // Let Resources resolve the same density and night mode as LaunchTheme.
                        val systemSplash = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
                        val id = if (systemSplash) R.drawable.android12splash else R.drawable.splash
                        val value = TypedValue()
                        val png = resources.openRawResource(id, value).use { it.readBytes() }
                        result.success(mapOf(
                            "png" to png,
                            "scale" to value.density / 160.0,
                            "systemSplash" to systemSplash,
                        ))
                    }
                    "setTheme" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            val mode = when (call.arguments as? String) {
                                "light" -> UiModeManager.MODE_NIGHT_NO
                                "dark" -> UiModeManager.MODE_NIGHT_YES
                                // The app override becomes undefined and follows the device.
                                else -> UiModeManager.MODE_NIGHT_AUTO
                            }
                            getSystemService(UiModeManager::class.java).setApplicationNightMode(mode)
                        }
                        result.success(null)
                    }
                    "getIcon" -> result.success(launcherComponents.keys.firstOrNull(::isIconEnabled))
                    "setIcon" -> {
                        val icon = call.arguments as? String
                        if (icon == null || icon == "glass" || icon !in launcherComponents) {
                            result.error("invalid_icon", "Unknown launcher icon", null)
                        } else {
                            setLauncherIcon(icon)
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun isIconEnabled(icon: String): Boolean =
        when (packageManager.getComponentEnabledSetting(launcherComponents.getValue(icon))) {
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> icon == "aqua"
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            else -> false
        }

    private fun setLauncherIcon(icon: String) {
        val changes = launcherComponents.keys
            .filter { isIconEnabled(it) != (it == icon) }
            .sortedBy { it != icon }
        if (changes.isEmpty()) return

        val flags = PackageManager.DONT_KILL_APP
        fun stateFor(name: String) = if (name == icon) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        } else {
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.setComponentEnabledSettings(changes.map { name ->
                PackageManager.ComponentEnabledSetting(
                    launcherComponents.getValue(name), stateFor(name), flags,
                )
            })
        } else {
            // Enable the new launcher first so a partial switch still leaves an entry point.
            for (name in changes) {
                packageManager.setComponentEnabledSetting(
                    launcherComponents.getValue(name), stateFor(name), flags,
                )
            }
        }
    }

    private fun showPrivacyScreen() {
        if (privacyView != null) return

        val root = findViewById<FrameLayout>(android.R.id.content)

        val view = View(this)
        view.setBackgroundResource(R.drawable.privacy_background)

        root.addView(
            view,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        )

        privacyView = view
    }

    private fun hidePrivacyScreen() {
        privacyView?.let { view ->
            val root = findViewById<FrameLayout>(android.R.id.content)
            root.removeView(view)
        }

        privacyView = null
    }

    // Both overloads of startActivityForResult come through here, including
    // Flutter plugins using the system file and photo pickers. Pair launches
    // with their results because a second picker can open before onResume.
    override fun startActivityForResult(intent: Intent, requestCode: Int, options: Bundle?) {
        if (requestCode < 0) {
            super.startActivityForResult(intent, requestCode, options)
            return
        }
        pendingRequests[requestCode] = intent.action
        hidePrivacyScreen()
        try {
            super.startActivityForResult(intent, requestCode, options)
        } catch (error: RuntimeException) {
            pendingRequests.remove(requestCode)
            throw error
        }
    }

    // A picker can be the top activity in a snapshot, so the Recents-only
    // setting on MainActivity alone cannot protect the content beneath it.
    private fun protectPausedWindow(protect: Boolean) {
        if (protect) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    @Suppress("DEPRECATION") // Only receive system notifications, never send them.
    override fun onStart() {
        super.onStart()
        ContextCompat.registerReceiver(
            this, navigationReceiver, IntentFilter(Intent.ACTION_CLOSE_SYSTEM_DIALOGS),
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
    }

    override fun onPause() {
        resumed = false
        // Avoid changing the window surface mid-animation for full-screen
        // Files. Translucent pickers (including Photos) still need protection.
        val openingFiles = pendingRequests.values.any {
            it == Intent.ACTION_CREATE_DOCUMENT || it == Intent.ACTION_OPEN_DOCUMENT ||
                it == Intent.ACTION_OPEN_DOCUMENT_TREE
        }
        if (privacyEnabled && !openingFiles) protectPausedWindow(true)
        super.onPause()
    }

    override fun onStop() {
        unregisterReceiver(navigationReceiver)
        if (privacyEnabled) {
            protectPausedWindow(true)
            if (pendingRequests.isEmpty()) showPrivacyScreen()
        }
        super.onStop()
    }

    override fun onResume() {
        super.onResume()
        resumed = true
        if (privacyEnabled) protectPausedWindow(false)
        hidePrivacyScreen()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        // Gesture navigation can show a live Recents tile without pausing.
        // A permission activity pauses us first and leaves us visible.
        if (hasFocus) {
            hidePrivacyScreen()
        } else if (privacyEnabled && resumed && pendingRequests.isEmpty()) {
            showPrivacyScreen()
        }
    }
}
