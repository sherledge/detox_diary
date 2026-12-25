package com.poctafio.detoxdiary

import android.Manifest
import android.app.Activity
import android.app.AppOpsManager
import android.app.KeyguardManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    /** The one Android dialog the app is waiting on, and the text to save, if any. */
    private var waiting: MethodChannel.Result? = null
    private var textToSave: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "detox/native")
            .setMethodCallHandler { call, result -> handle(call, result) }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "usageAllowed" -> result.success(usageAllowed())
            "openUsageSettings" -> {
                val direct = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS, Uri.parse("package:$packageName"))
                try {
                    startActivity(direct)
                } catch (_: Exception) {
                    startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                }
                result.success(null)
            }
            "usage" -> inBackground(result) {
                usage(call.argument<Number>("from")!!.toLong(), call.argument<Number>("to")!!.toLong())
            }
            "apps" -> inBackground(result) { launchableApps() }

            "notifyAllowed" -> result.success(Alarms.allowed(this))
            "askNotify" -> askNotify(result)
            "setReminder" -> {
                Alarms.setReminder(this, call.argument<Int>("minute")!!)
                result.success(null)
            }
            "focusStart" -> {
                Alarms.startFocus(this, call.argument<Number>("end")!!.toLong(), call.argument<String>("name")!!)
                result.success(null)
            }
            "focusStop" -> {
                Alarms.stopFocus(this)
                result.success(null)
            }
            "widget" -> {
                BalanceWidget.save(
                    this, call.argument<Int>("day")!!, call.argument<Int>("score")!!, call.argument<String>("word")!!,
                )
                result.success(null)
            }

            "saveFile" -> waitFor(result) {
                textToSave = call.argument<String>("text")
                startActivityForResult(
                    Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                        .setType("application/json").putExtra(Intent.EXTRA_TITLE, call.argument<String>("name")),
                    SAVE,
                )
            }
            "openFile" -> waitFor(result) {
                startActivityForResult(
                    Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"), OPEN,
                )
            }

            "canLock" -> result.success(getSystemService(KeyguardManager::class.java).isDeviceSecure)
            "unlock" -> {
                @Suppress("DEPRECATION")
                val ask = getSystemService(KeyguardManager::class.java)
                    .createConfirmDeviceCredentialIntent("Detox Diary", "Unlock your diary")
                // The phone no longer has a screen lock, so there is nothing to ask for.
                if (ask == null) result.success(true) else waitFor(result) { startActivityForResult(ask, UNLOCK) }
            }
            "secure" -> {
                val flag = WindowManager.LayoutParams.FLAG_SECURE
                if (call.arguments as Boolean) window.addFlags(flag) else window.clearFlags(flag)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun waitFor(result: MethodChannel.Result, start: () -> Unit) {
        if (waiting != null) {
            result.error("busy", "Another window is already open.", null)
            return
        }
        waiting = result
        try {
            start()
        } catch (e: Exception) {
            waiting = null
            textToSave = null
            result.error("unavailable", e.message, null)
        }
    }

    private fun inBackground(result: MethodChannel.Result, work: () -> Any?) {
        thread {
            val outcome = runCatching(work)
            Handler(Looper.getMainLooper()).post {
                outcome.fold({ result.success(it) }, { result.error("failed", it.message, null) })
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != SAVE && requestCode != OPEN && requestCode != UNLOCK) return
        val result = waiting ?: return
        val text = textToSave
        waiting = null
        textToSave = null
        val ok = resultCode == Activity.RESULT_OK
        val file = data?.data
        when (requestCode) {
            UNLOCK -> result.success(ok)
            SAVE -> if (!ok || file == null || text == null) result.success(false) else inBackground(result) {
                contentResolver.openOutputStream(file, "wt")!!.use { it.write(text.toByteArray()) }
                true
            }
            OPEN -> if (!ok || file == null) result.success(null) else inBackground(result) {
                contentResolver.openInputStream(file)!!.use { it.readBytes().toString(Charsets.UTF_8) }
            }
        }
    }

    // ---- Notifications ----

    private fun askNotify(result: MethodChannel.Result) {
        if (Alarms.allowed(this)) return result.success(true)
        if (Build.VERSION.SDK_INT < 33) return result.success(false)
        waitFor(result) { requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFY) }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != NOTIFY) return
        waiting?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        waiting = null
    }

    // ---- Screen time ----

    private fun usageAllowed(): Boolean {
        val ops = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        @Suppress("DEPRECATION")
        val mode = ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName)
        return mode == AppOpsManager.MODE_ALLOWED
    }

    private fun launchable() = packageManager
        .queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
        .filter { it.activityInfo.packageName != packageName }
        .associate { it.activityInfo.packageName to it.loadLabel(packageManager).toString() }

    private fun launchableApps() = launchable().map { mapOf("id" to it.key, "name" to it.value) }

    /** Minutes each app was on screen between two moments, most used first. */
    private fun usage(from: Long, to: Long): List<Map<String, Any>> {
        val names = launchable()
        val time = HashMap<String, Long>()
        var app: String? = null
        var screen: String? = null
        var since = 0L
        fun close(at: Long) {
            app?.let { a ->
                val spent = minOf(at, to) - maxOf(since, from)
                if (spent > 0) time[a] = (time[a] ?: 0) + spent
            }
            app = null
        }
        // Start a little early to catch an app that was already open at midnight.
        val events = getSystemService(UsageStatsManager::class.java).queryEvents(from - 3 * 3600_000L, to)
        val e = UsageEvents.Event()
        while (events.hasNextEvent()) {
            events.getNextEvent(e)
            when (e.eventType) {
                1 -> { // An app's screen came to the front.
                    close(e.timeStamp)
                    app = e.packageName
                    screen = e.className
                    since = e.timeStamp
                }
                2 -> if (e.packageName == app && e.className == screen) close(e.timeStamp)
                16, 17, 26 -> close(e.timeStamp) // Display off, phone locked, shut down.
            }
        }
        close(minOf(to, System.currentTimeMillis()))
        return time.filter { it.key in names && it.value >= 60_000 }.toList().sortedByDescending { it.second }
            .map { mapOf("id" to it.first, "name" to names[it.first]!!, "minutes" to (it.second / 60_000).toInt()) }
    }

    private companion object {
        const val SAVE = 7001
        const val OPEN = 7002
        const val UNLOCK = 7003
        const val NOTIFY = 7004
    }
}
