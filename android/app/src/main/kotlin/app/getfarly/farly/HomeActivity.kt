package app.getfarly.farly

import android.Manifest
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.wifi.WifiManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// The launcher opens this through the aliases in the manifest, one per icon.
class HomeActivity : FlutterActivity() {
    private var christmasIcon: Boolean? = null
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
                if (call.method == "setChristmasIcon") {
                    christmasIcon = call.arguments as Boolean
                    return@setMethodCallHandler result.success(null)
                }
                if (call.method == "wishNewYear") {
                    val year = call.arguments as Int?
                    if (year != null && Build.VERSION.SDK_INT >= 33) {
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 0)
                    }
                    NewYearReceiver.schedule(this, year)
                    return@setMethodCallHandler result.success(null)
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
        // Only now: Android may close the app when its launcher entry changes.
        christmasIcon?.let(::applyIcon)
        christmasIcon = null
        super.onStop()
    }

    private fun applyIcon(christmas: Boolean) {
        fun set(alias: String, on: Boolean) = packageManager.setComponentEnabledSetting(
            ComponentName(packageName, "app.getfarly.farly.$alias"),
            if (on) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
            PackageManager.DONT_KILL_APP
        )
        // The new icon first, so the launcher never sees an app without one.
        set(if (christmas) "ChristmasActivity" else "MainActivity", true)
        set(if (christmas) "MainActivity" else "ChristmasActivity", false)
    }
}
