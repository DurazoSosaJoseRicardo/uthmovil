package com.example.uthmovil

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Nivel de API de Android: algunos permisos (Wi-Fi cercano, Bluetooth)
        // solo existen en versiones recientes y en las anteriores van por ubicación.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "uthmovil/device")
            .setMethodCallHandler { call, result ->
                if (call.method == "sdkInt") result.success(Build.VERSION.SDK_INT)
                else result.notImplemented()
            }
    }
}
