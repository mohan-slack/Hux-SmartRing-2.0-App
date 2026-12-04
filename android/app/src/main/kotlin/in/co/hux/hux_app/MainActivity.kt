package `in`.co.hux.hux_app

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.view.WindowManager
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
