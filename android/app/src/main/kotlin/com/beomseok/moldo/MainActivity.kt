package com.beomseok.moldo

import android.app.UiModeManager
import android.os.Build
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.beomseok.moldo/time_zone",
        ).setMethodCallHandler { call, result ->
            if (call.method == "identifier") {
                result.success(java.util.TimeZone.getDefault().id)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.beomseok.moldo/app_theme",
        ).setMethodCallHandler { call, result ->
            if (call.method != "setApplicationNightMode") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
                result.success(null)
                return@setMethodCallHandler
            }

            val mode = when (call.argument<String>("mode")) {
                "light" -> UiModeManager.MODE_NIGHT_NO
                "dark" -> UiModeManager.MODE_NIGHT_YES
                else -> UiModeManager.MODE_NIGHT_AUTO
            }
            getSystemService(UiModeManager::class.java)
                .setApplicationNightMode(mode)
            result.success(null)
        }
    }
}
