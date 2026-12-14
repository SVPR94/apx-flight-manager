// SPDX-License-Identifier: CC-BY-NC-4.0
// Copyright (c) 2026 Savita Pawar <savitapawar0402@gmail.com>
// Author: Savita Pawar (SVPR94)
// Created: 2026
package com.apx.apx_flight_manager

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbManager
import android.os.Handler
import android.os.Looper
import android.os.Process
import com.hoho.android.usbserial.driver.UsbSerialPort
import com.hoho.android.usbserial.driver.UsbSerialProber
import com.hoho.android.usbserial.util.SerialInputOutputManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * USB-OTG serial for the Dart SerialPortAdapter (lib/connect/android_serial.dart).
 *
 * Method channel `apx/usb_serial`: list, open {port, baudRate}, write (bytes), close.
 * Event channel `apx/usb_serial/input`: received bytes; an error when the port
 * fails; end of stream when the device is unplugged.
 *
 * A port name is the UsbDevice name (`/dev/bus/usb/001/002`), with `#n` for
 * port n > 0 of a multi-port adapter. One port is open at a time.
 * Reads run on the library's I/O thread and writes on a single worker thread,
 * so the UI thread never blocks on USB.
 */
class UsbSerialBridge(private val context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler, SerialInputOutputManager.Listener {

    private val usb = context.getSystemService(Context.USB_SERVICE) as UsbManager
    private val main = Handler(Looper.getMainLooper())
    private val writer = Executors.newSingleThreadExecutor()
    private val methods = MethodChannel(messenger, "apx/usb_serial")
    private val events = EventChannel(messenger, "apx/usb_serial/input")

    private var sink: EventChannel.EventSink? = null
    private var port: UsbSerialPort? = null
    private var io: SerialInputOutputManager? = null
    private var pendingOpen: (() -> Unit)? = null
    private var pendingResult: MethodChannel.Result? = null

    private val permissionAction = "${context.packageName}.USB_PERMISSION"

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context, intent: Intent) {
            when (intent.action) {
                permissionAction -> {
                    val granted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
                    val open = pendingOpen
                    val result = pendingResult
                    pendingOpen = null
                    pendingResult = null
                    if (granted) open?.invoke()
                    else result?.error("permission", "USB permission denied", null)
                }
                UsbManager.ACTION_USB_DEVICE_DETACHED -> {
                    val dev = intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
                    if (dev != null && dev.deviceName == port?.device?.deviceName) {
                        closePort()
                        sink?.endOfStream()
                    }
                }
            }
        }
    }

    init {
        methods.setMethodCallHandler(this)
        events.setStreamHandler(this)
        val filter = IntentFilter().apply {
            addAction(permissionAction)
            addAction(UsbManager.ACTION_USB_DEVICE_DETACHED)
        }
        context.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
    }

    fun dispose() {
        closePort()
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
        runCatching { context.unregisterReceiver(receiver) }
        writer.shutdown()
    }

    // ---------------------------------------------------------------- methods

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "list" -> result.success(listPorts())
            "open" -> open(call.argument<String>("port")!!, call.argument<Int>("baudRate") ?: 115200, result)
            "write" -> write(call.arguments as ByteArray, result)
            "close" -> { closePort(); result.success(null) }
            else -> result.notImplemented()
        }
    }

    private fun listPorts(): List<Map<String, Any?>> =
        UsbSerialProber.getDefaultProber().findAllDrivers(usb).flatMap { driver ->
            val dev = driver.device
            val product = runCatching { dev.productName }.getOrNull()
            val maker = runCatching { dev.manufacturerName }.getOrNull()
            val kind = driver.javaClass.simpleName.removeSuffix("SerialDriver")
            driver.ports.indices.map { i ->
                mapOf(
                    "name" to if (i == 0) dev.deviceName else "${dev.deviceName}#$i",
                    "description" to listOfNotNull(maker, product, kind).joinToString(" · "),
                    "vendorId" to dev.vendorId,
                    "productId" to dev.productId,
                )
            }
        }

    private fun open(name: String, baudRate: Int, result: MethodChannel.Result) {
        closePort()
        val devName = name.substringBefore('#')
        val index = name.substringAfter('#', "0").toIntOrNull() ?: 0
        val driver = UsbSerialProber.getDefaultProber().findAllDrivers(usb)
            .firstOrNull { it.device.deviceName == devName }
        if (driver == null || index >= driver.ports.size) {
            result.error("not_found", "USB serial device $name not found (unplugged?)", null)
            return
        }
        val doOpen = {
            try {
                val conn = usb.openDevice(driver.device)
                    ?: throw IllegalStateException("Cannot open ${driver.device.deviceName}")
                val p = driver.ports[index]
                p.open(conn)
                try {
                    p.setParameters(baudRate, 8, UsbSerialPort.STOPBITS_1, UsbSerialPort.PARITY_NONE)
                } catch (_: UnsupportedOperationException) {
                    // CDC-ACM devices without SET_LINE_CODING: baud rate is irrelevant.
                }
                // CDC-ACM firmware (APX, PX4, ArduPilot) starts streaming once DTR is set.
                runCatching { p.dtr = true; p.rts = true }
                port = p
                io = SerialInputOutputManager(p, this).apply {
                    setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
                    start()
                }
                result.success(null)
            } catch (e: Exception) {
                closePort()
                result.error("open", e.message ?: e.toString(), null)
            }
        }
        if (usb.hasPermission(driver.device)) {
            doOpen()
        } else {
            pendingResult?.error("permission", "Superseded by a newer open request", null)
            pendingOpen = doOpen
            pendingResult = result
            val intent = Intent(permissionAction).setPackage(context.packageName)
            val pi = PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_MUTABLE)
            usb.requestPermission(driver.device, pi)
        }
    }

    private fun write(data: ByteArray, result: MethodChannel.Result) {
        val p = port ?: return result.error("closed", "Serial port is not open", null)
        writer.execute {
            try {
                p.write(data, 500)
                main.post { result.success(null) }
            } catch (e: Exception) {
                main.post { result.error("write", e.message ?: e.toString(), null) }
            }
        }
    }

    private fun closePort() {
        io?.listener = null
        io?.stop()
        io = null
        runCatching { port?.close() }
        port = null
    }

    // ----------------------------------------------------------------- events

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) { sink = events }

    override fun onCancel(arguments: Any?) { sink = null }

    override fun onNewData(data: ByteArray) { main.post { sink?.success(data) } }

    override fun onRunError(e: Exception) {
        main.post {
            if (port != null) {
                closePort()
                sink?.error("io", e.message ?: e.toString(), null)
            }
        }
    }
}
