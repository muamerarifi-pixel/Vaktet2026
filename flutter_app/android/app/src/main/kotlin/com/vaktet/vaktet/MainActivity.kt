package com.vaktet.vaktet

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.view.Display
import android.view.Surface
import android.view.SurfaceHolder
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterSurfaceView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val NOTIF_CHANNEL = "com.vaktet.vaktet/notifications"
        private const val REQ_POST_NOTIFICATIONS = 4001
        private const val REQ_SAVE_TEXT = 4002
        private const val REQ_PICK_TEXT = 4003
        private const val MAX_TEXT_BYTES = 8 * 1024 * 1024
    }

    private var pendingPermissionResult: MethodChannel.Result? = null

    /** What a tapped notification asked to open, until the app takes it. */
    private var openTarget: String? = null

    /** The answer the app waits for while the user picks a file, and the text to save in it. */
    private var pendingFile: MethodChannel.Result? = null
    private var textToSave: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        preferFastestRefresh()
        PrayerNotifications.ensureChannel(this)
        // not again when Android brings the app back with its old intent
        val fromRecents = ((intent?.flags ?: 0) and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0
        if (savedInstanceState == null && !fromRecents) {
            openTarget = intent?.getStringExtra(MuhasebeReminder.EXTRA_OPEN)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        intent.getStringExtra(MuhasebeReminder.EXTRA_OPEN)?.let { openTarget = it }
    }

    override fun onResume() {
        super.onResume()
        preferFastestRefresh()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NOTIF_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasPermission" -> {
                        result.success(hasNotificationPermission())
                    }
                    "requestPermission" -> {
                        if (hasNotificationPermission()) {
                            result.success(true)
                        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            pendingPermissionResult?.success(false)
                            pendingPermissionResult = result
                            requestPermissions(
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                REQ_POST_NOTIFICATIONS
                            )
                        } else {
                            result.success(true)
                        }
                    }
                    "schedule" -> {
                        @Suppress("UNCHECKED_CAST")
                        val items = call.argument<List<Map<String, Any>>>("items") ?: emptyList()
                        PrayerNotifications.scheduleAll(this, items)
                        result.success(true)
                    }
                    "cancelAll" -> {
                        PrayerNotifications.cancelAll(this)
                        result.success(true)
                    }
                    "showTest" -> {
                        val title = call.argument<String>("title") ?: "Vaktet"
                        val body = call.argument<String>("body") ?: "Njoftimet e vakteve janë aktive."
                        PrayerNotifications.showNotification(this, 99999, title, body)
                        result.success(true)
                    }
                    "screen" -> result.success(screenState())
                    // while a surah is read, the screen stays on
                    "keepAwake" -> {
                        val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                        if (call.argument<Boolean>("on") == true) window.addFlags(flag) else window.clearFlags(flag)
                        result.success(true)
                    }
                    "updateWidget" -> {
                        @Suppress("UNCHECKED_CAST")
                        val items = call.argument<List<Map<String, Any>>>("items") ?: emptyList()
                        VaktetWidgetProvider.saveScheduleAndRefresh(this, items)
                        result.success(true)
                    }
                    "scheduleMuhasebe" -> {
                        val at = call.argument<List<Number>>("at") ?: emptyList()
                        MuhasebeReminder.schedule(this, at.map { it.toLong() }, call.argument<Boolean>("quiet") ?: false)
                        result.success(true)
                    }
                    "showMuhasebe" -> {
                        MuhasebeReminder.show(this)
                        result.success(true)
                    }
                    "takeOpen" -> {
                        result.success(openTarget)
                        openTarget = null
                    }
                    "saveText" -> {
                        textToSave = call.argument<String>("text")
                        pickFile(
                            Intent(Intent.ACTION_CREATE_DOCUMENT)
                                .setType("application/json")
                                .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name")),
                            REQ_SAVE_TEXT,
                            result
                        )
                    }
                    "pickText" -> pickFile(Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*"), REQ_PICK_TEXT, result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun pickFile(intent: Intent, request: Int, result: MethodChannel.Result) {
        pendingFile?.success(null)
        pendingFile = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent.addCategory(Intent.CATEGORY_OPENABLE), request)
        } catch (_: ActivityNotFoundException) {
            pendingFile = null
            result.error("no_picker", null, null)
        }
    }

    @Deprecated("FlutterActivity still gives results this way")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQ_SAVE_TEXT && requestCode != REQ_PICK_TEXT) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingFile ?: return
        val text = textToSave
        pendingFile = null
        textToSave = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            if (requestCode == REQ_SAVE_TEXT) {
                val out = contentResolver.openOutputStream(uri, "wt") ?: throw java.io.IOException("no stream")
                out.use { it.write(text.orEmpty().toByteArray()) }
                result.success(true)
            } else {
                val bytes = contentResolver.openInputStream(uri)?.use { input ->
                    val buffer = java.io.ByteArrayOutputStream()
                    val part = ByteArray(16 * 1024)
                    while (true) {
                        val n = input.read(part)
                        if (n < 0 || buffer.size() > MAX_TEXT_BYTES) break
                        buffer.write(part, 0, n)
                    }
                    buffer.toByteArray()
                } ?: throw java.io.IOException("no stream")
                // too large to be a copy: an empty text, which the app refuses with a message
                result.success(if (bytes.size > MAX_TEXT_BYTES) "" else String(bytes, Charsets.UTF_8))
            }
        } catch (_: Exception) {
            if (requestCode == REQ_SAVE_TEXT) result.success(false) else result.success("")
        }
    }

    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        if (requestCode == REQ_POST_NOTIFICATIONS) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    /**
     * Asks for the screen's fastest refresh rate at its current resolution, and asks for it steadily: a screen that
     * slows down while little moves has to speed up again just as a finger starts to swipe, and skips pictures there.
     *
     * The owner may have set a limit of their own (96 Hz on a 120 Hz screen). Asking for more than it allows, the
     * phone wavers between the rates it can give, so the fastest within the limit is asked for.
     */
    private fun preferFastestRefresh() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        val screen = currentScreen() ?: return
        val current = screen.mode
        val same =
            screen.supportedModes.filter {
                it.physicalWidth == current.physicalWidth && it.physicalHeight == current.physicalHeight
            }
        val limit = refreshLimit()
        val fastest =
            // a limit between two of the screen's rates says nothing about which one to ask for
            same.filter { limit > 0f && it.refreshRate <= limit + 1f && it.refreshRate >= limit * .9f }
                .ifEmpty { same }
                .maxByOrNull { it.refreshRate } ?: return
        askedRate = fastest.refreshRate
        val params = window.attributes
        if (params.preferredDisplayModeId != fastest.modeId) {
            params.preferredDisplayModeId = fastest.modeId
            window.attributes = params
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) {
            window.isFrameRatePowerSavingsBalanced = false
        }
        steadyRate(skySurface)
    }

    private var askedRate = 0f
    private var skySurface: Surface? = null

    /** The highest rate set by the phone's owner, or 0 when there is none or the phone doesn't say. */
    private fun refreshLimit(): Float =
        try {
            Settings.System.getFloat(contentResolver, "peak_refresh_rate", 0f).takeIf { it >= 30f && it.isFinite() } ?: 0f
        } catch (_: Exception) {
            0f
        }

    private fun steadyRate(surface: Surface?) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R || surface == null || !surface.isValid || askedRate <= 0f) return
        try {
            surface.setFrameRate(askedRate, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT)
        } catch (_: Exception) {
            // only a wish: without it the app is drawn at the rate the phone picks
        }
    }

    override fun onFlutterSurfaceViewCreated(flutterSurfaceView: FlutterSurfaceView) {
        super.onFlutterSurfaceViewCreated(flutterSurfaceView)
        flutterSurfaceView.holder.addCallback(
            object : SurfaceHolder.Callback {
                override fun surfaceCreated(holder: SurfaceHolder) {
                    skySurface = holder.surface
                    steadyRate(holder.surface)
                }

                override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) =
                    steadyRate(holder.surface)

                override fun surfaceDestroyed(holder: SurfaceHolder) {
                    skySurface = null
                }
            }
        )
    }

    /** What the screen does now, for the smoothness report. */
    private fun screenState(): Map<String, Any?> {
        val screen = currentScreen()
        val saver = (getSystemService(POWER_SERVICE) as? PowerManager)?.isPowerSaveMode
        val version = runCatching { packageManager.getPackageInfo(packageName, 0).versionName }.getOrNull()
        return mapOf(
            "rate" to screen?.refreshRate?.toDouble(),
            "asked" to askedRate.toDouble(),
            "limit" to refreshLimit().toDouble(),
            "saver" to saver,
            "version" to version
        )
    }

    @Suppress("DEPRECATION")
    private fun currentScreen(): Display? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) display else windowManager.defaultDisplay
}
