package app.getfarly.farly

import android.content.Context
import android.content.Intent
import android.net.wifi.WifiManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var multicastLock: WifiManager.MulticastLock? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.getfarly.farly/store")
            .setMethodCallHandler { call, result ->
                if (call.method == "appVersion") {
                    return@setMethodCallHandler result.success(
                        packageManager.getPackageInfo(packageName, 0).versionName
                    )
                }
                if (call.method != "share") return@setMethodCallHandler result.notImplemented()
                val send = Intent(Intent.ACTION_SEND).apply {
                    type = "text/plain"
                    putExtra(Intent.EXTRA_TEXT, call.arguments as? String ?: "")
                }
                startActivity(Intent.createChooser(send, null))
                result.success(null)
            }
    }

    override fun onStart() {
        super.onStart()
        val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        multicastLock = wifi.createMulticastLock("farly-scan").apply {
            setReferenceCounted(false)
            if (!isHeld) acquire()
        }
    }

    override fun onStop() {
        multicastLock?.takeIf { it.isHeld }?.release()
        multicastLock = null
        super.onStop()
    }
}
