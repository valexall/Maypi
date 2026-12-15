package com.irissoft.maypi

import android.Manifest
import android.app.NotificationManager
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var notificationRequest: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Flutter draws the same crest. Avoid a second system fade over it.
            splashScreen.setOnExitAnimationListener { it.remove() }
        }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "maypi/operator")
            .setMethodCallHandler { call, result ->
                when {
                    call.method != "requestNotifications" -> result.notImplemented()
                    getSystemService(NotificationManager::class.java).areNotificationsEnabled() ->
                        result.success(true)
                    Build.VERSION.SDK_INT < 33 ||
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                        PackageManager.PERMISSION_GRANTED -> result.success(false)
                    notificationRequest != null -> result.success(false)
                    else -> {
                        notificationRequest = result
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 81)
                    }
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 81) {
            notificationRequest?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            notificationRequest = null
        }
    }
}
