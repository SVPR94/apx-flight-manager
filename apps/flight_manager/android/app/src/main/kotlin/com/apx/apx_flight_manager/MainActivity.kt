// SPDX-License-Identifier: CC-BY-NC-4.0
// Copyright (c) 2026 Savita Pawar <savitapawar0402@gmail.com>
// Author: Savita Pawar (SVPR94)
// Created: 2026
package com.apx.apx_flight_manager

import android.content.Intent
import android.os.Bundle
import android.provider.OpenableColumns
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var usbSerial: UsbSerialBridge? = null
    private val io = Executors.newSingleThreadExecutor()

    // "Save as" (apx/files saveAs): file_selector has no save dialog on Android,
    // so this uses the system document picker (ACTION_CREATE_DOCUMENT).
    private var pendingSave: Pair<ByteArray, MethodChannel.Result>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // A ground station must not dim or lock mid-flight.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        usbSerial = UsbSerialBridge(applicationContext, messenger)
        MethodChannel(messenger, "apx/files").setMethodCallHandler { call, result ->
            when (call.method) {
                "saveAs" -> {
                    pendingSave?.second?.success(null)
                    pendingSave = call.argument<ByteArray>("bytes")!! to result
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        .setType(call.argument<String>("mime") ?: "application/octet-stream")
                        .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                    @Suppress("DEPRECATION")
                    startActivityForResult(intent, REQUEST_SAVE)
                }
                else -> result.notImplemented()
            }
        }
    }

    @Deprecated("FlutterActivity is not a ComponentActivity; Activity Result API unavailable")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_SAVE) return
        val (bytes, result) = pendingSave ?: return
        pendingSave = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) return result.success(null)
        io.execute {
            try {
                contentResolver.openOutputStream(uri, "wt")!!.use { it.write(bytes) }
                val name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                    ?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
                runOnUiThread { result.success(name ?: uri.lastPathSegment) }
            } catch (e: Exception) {
                runOnUiThread { result.error("save", e.message ?: e.toString(), null) }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        usbSerial?.dispose()
        usbSerial = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private companion object {
        const val REQUEST_SAVE = 0x5A7E
    }
}
