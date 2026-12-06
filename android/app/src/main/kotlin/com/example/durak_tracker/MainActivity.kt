package com.example.durak_tracker

import android.Manifest
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        GameStore.init(applicationContext)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "durak/native")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "getState" -> result.success(GameStore.json())
                        "newGame" -> {
                            val d = call.argument<Int>("deckSize") ?: 36
                            val t = call.argument<Int>("trump") ?: 0
                            result.success(GameStore.newGame(d, t)?.toJson())
                        }
                        "toggle" -> result.success(
                            GameStore.toggle(call.argument<Int>("id") ?: -1)?.toJson())
                        "undo" -> result.success(GameStore.undo()?.toJson())
                        "reset" -> result.success(GameStore.reset()?.toJson())

                        "hasOverlayPermission" -> result.success(Settings.canDrawOverlays(this))
                        "requestOverlayPermission" -> {
                            startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                Uri.parse("package:$packageName")))
                            result.success(null)
                        }
                        "startOverlay" -> {
                            if (!Settings.canDrawOverlays(this)) {
                                result.error("NO_PERMISSION",
                                    "Нет разрешения «Поверх других приложений»", null)
                            } else {
                                askNotificationPermission()
                                val i = Intent(this, OverlayService::class.java)
                                if (Build.VERSION.SDK_INT >= 26) startForegroundService(i)
                                else startService(i)
                                result.success(null)
                            }
                        }
                        "stopOverlay" -> {
                            stopService(Intent(this, OverlayService::class.java))
                            result.success(null)
                        }
                        "isOverlayRunning" -> result.success(OverlayService.running)

                        "openAutostart" -> { openAutostart(); result.success(null) }
                        "openBatterySettings" -> { openBattery(); result.success(null) }
                        "openAppSettings" -> { openAppSettings(); result.success(null) }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("NATIVE_ERROR", e.message, null)
                }
            }
    }

    private fun askNotificationPermission() {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 10)
        }
    }

    private fun openAppSettings() {
        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.parse("package:$packageName")))
    }

    private fun openBattery() {
        try {
            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        } catch (e: Exception) {
            openAppSettings()
        }
    }

    /** Экран автозапуска MIUI/HyperOS; при неудаче — обычные настройки приложения. */
    private fun openAutostart() {
        val candidates = listOf(
            ComponentName("com.miui.securitycenter",
                "com.miui.permcenter.autostart.AutoStartManagementActivity")
        )
        for (c in candidates) {
            try {
                startActivity(Intent().setComponent(c))
                return
            } catch (e: Exception) { }
        }
        openAppSettings()
    }
}
