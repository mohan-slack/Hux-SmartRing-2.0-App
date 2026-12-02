package `in`.co.hux.hux_app

import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity, not FlutterActivity: the `health` package's
// dev-only Health-Store adapter (HUX_SOURCE=health) needs
// registerForActivityResult when requesting Health Connect permissions
// on Android 14+, which requires casting this Activity to
// ComponentActivity.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
