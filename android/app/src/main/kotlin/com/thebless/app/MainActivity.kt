package com.thebless.app

import android.os.Build
import android.os.PowerManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.thebless.app/system")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Aplikasi dikecualikan dari penghematan baterai?
                    "isIgnoringBatteryOptimizations" -> {
                        val pm = getSystemService(POWER_SERVICE) as PowerManager
                        result.success(pm.isIgnoringBatteryOptimizations(packageName))
                    }
                    // Nama pabrikan (huruf kecil) untuk panduan per merek.
                    "manufacturer" -> result.success(Build.MANUFACTURER.lowercase())
                    else -> result.notImplemented()
                }
            }
    }
}
