package `in`.co.hux.hux_app

import android.Manifest
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.CalendarContract
import android.provider.CalendarContract.Instances
import android.provider.Settings
import android.provider.OpenableColumns
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID

// FlutterFragmentActivity, not FlutterActivity: the `health` package's
// dev-only Health-Store adapter (HUX_SOURCE=health) needs
// registerForActivityResult when requesting Health Connect permissions
// on Android 14+, which requires casting this Activity to
// ComponentActivity.
class MainActivity : FlutterFragmentActivity() {
    // hux/incoming: PDFs and photos shared into HUX (lib/core/vault/incoming_files.dart).
    // Each is copied into the app's private cache; Dart takes the paths,
    // reads them on the phone and deletes the copies.
    private var incoming: MethodChannel? = null
    private val pending = mutableListOf<String>()

    // hux/calendar: busy times for Today's verdict (lib/core/calendar/free_busy.dart).
    private var calendarAsk: MethodChannel.Result? = null
    private val calendarRequest = 4711

    private fun calendarAllowed() =
        ContextCompat.checkSelfPermission(this, Manifest.permission.READ_CALENDAR) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == calendarRequest) {
            calendarAsk?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            calendarAsk = null
        }
    }

    // Start and end times only. The projection never names TITLE,
    // EVENT_LOCATION, DESCRIPTION or attendee columns, so no event
    // details ever leave the calendar provider.
    private fun busyTimes(from: Long, to: Long): List<List<Long>> {
        val builder = Instances.CONTENT_URI.buildUpon()
        ContentUris.appendId(builder, from)
        ContentUris.appendId(builder, to)
        val cols = arrayOf(
            Instances.BEGIN, Instances.END, Instances.ALL_DAY,
            Instances.AVAILABILITY, Instances.STATUS, Instances.SELF_ATTENDEE_STATUS,
        )
        val out = mutableListOf<List<Long>>()
        try {
            contentResolver.query(builder.build(), cols, null, null, "${Instances.BEGIN} ASC")?.use { c ->
                while (c.moveToNext()) {
                    if (c.getInt(2) == 1) continue // all-day
                    if (c.getInt(3) == Instances.AVAILABILITY_FREE) continue
                    if (c.getInt(4) == Instances.STATUS_CANCELED) continue
                    if (c.getInt(5) == CalendarContract.Attendees.ATTENDEE_STATUS_DECLINED) continue
                    out.add(listOf(c.getLong(0), c.getLong(1)))
                }
            }
        } catch (e: SecurityException) {
            // Access was taken back: no busy times.
        }
        return out
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (acceptShared(intent)) incoming?.invokeMethod("arrived", null)
    }

    private fun acceptShared(intent: Intent?): Boolean {
        if (intent?.action != Intent.ACTION_SEND) return false
        val uri: Uri = (if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }) ?: return false
        val type = contentResolver.getType(uri) ?: intent.type ?: ""
        val ext = when {
            type == "application/pdf" -> "pdf"
            type == "image/jpeg" -> "jpg"
            type == "image/png" -> "png"
            type == "image/webp" -> "webp"
            else -> return false
        }
        // Skip files over 25 MB (the same limit as the PDF picker).
        val size = contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { c ->
            if (c.moveToFirst() && !c.isNull(0)) c.getLong(0) else -1L
        } ?: -1L
        if (size > 25L * 1024 * 1024) return false
        return try {
            val dir = File(cacheDir, "hux-incoming").apply { mkdirs() }
            val dest = File(dir, "${UUID.randomUUID()}.$ext")
            contentResolver.openInputStream(uri)?.use { input -> dest.outputStream().use { input.copyTo(it) } }
                ?: return false
            pending.add(dest.absolutePath)
            // Handled: a later configuration change must not copy it again.
            intent.action = Intent.ACTION_MAIN
            true
        } catch (e: Exception) {
            false
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // hux/device: phone maker and battery-saver state, so Reminder check can
        // show the right steps to keep medicine reminders alive
        // (lib/core/nudges/battery_guide.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hux/device").setMethodCallHandler { call, result ->
            when (call.method) {
                "manufacturer" -> result.success(Build.MANUFACTURER ?: "")
                "ignoringBatteryOptimizations" -> {
                    val pm = getSystemService(POWER_SERVICE) as PowerManager
                    result.success(pm.isIgnoringBatteryOptimizations(packageName))
                }
                "openBatterySettings" -> {
                    // The system list of battery-optimised apps; no special permission needed.
                    try {
                        startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                        result.success(true)
                    } catch (e: Exception) {
                        try {
                            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                            result.success(true)
                        } catch (e2: Exception) {
                            result.success(false)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
        incoming = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hux/incoming").also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "take" -> {
                        acceptShared(intent)
                        result.success(pending.toList())
                        pending.clear()
                    }
                    else -> result.notImplemented()
                }
            }
        }
        // Health Vault screens: block screenshots, screen recording and
        // the app-switcher preview while they are open (FLAG_SECURE).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hux/calendar").setMethodCallHandler { call, result ->
            when (call.method) {
                "ready" -> when {
                    calendarAllowed() -> result.success(true)
                    call.argument<Boolean>("ask") == true && calendarAsk == null -> {
                        calendarAsk = result
                        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.READ_CALENDAR), calendarRequest)
                    }
                    else -> result.success(false)
                }
                "busy" -> {
                    val from = call.argument<Number>("from")?.toLong()
                    val to = call.argument<Number>("to")?.toLong()
                    if (!calendarAllowed() || from == null || to == null || to <= from) {
                        result.success(emptyList<List<Long>>())
                    } else {
                        result.success(busyTimes(from, to))
                    }
                }
                else -> result.notImplemented()
            }
        }
        // hux/widget: the home-screen widget's snapshot (HuxWidgetProvider).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hux/widget").setMethodCallHandler { call, result ->
            if (call.method == "update" && call.arguments is String) {
                HuxWidgetProvider.save(applicationContext, call.arguments as String)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hux/secure").setMethodCallHandler { call, result ->
            when (call.method) {
                "setSecure" -> {
                    if (call.arguments == true) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}
