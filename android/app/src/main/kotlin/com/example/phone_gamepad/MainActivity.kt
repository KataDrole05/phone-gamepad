package com.example.phone_gamepad

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    companion object {
        private const val METHOD_CHANNEL = "phone_gamepad/hid"
        private const val EVENT_CHANNEL = "phone_gamepad/events"
        private const val REQ_PERMISSIONS = 4201
        private const val REQ_ENABLE_BT = 4202
        private const val REQ_DISCOVERABLE = 4203
    }

    private var eventSink: EventChannel.EventSink? = null
    private lateinit var manager: HidGamepadManager
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingActivityResult: MethodChannel.Result? = null

    private val requiredPermissions: Array<String>
        get() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.BLUETOOTH_ADVERTISE,
                Manifest.permission.BLUETOOTH_SCAN,
            )
        } else {
            emptyArray() // BLUETOOTH / BLUETOOTH_ADMIN are install-time on Android 9-11.
        }

    private fun hasPermissions() = requiredPermissions.all {
        checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        manager = HidGamepadManager(applicationContext) { event -> eventSink?.success(event) }
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        EventChannel(messenger, EVENT_CHANNEL).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                eventSink = events
                if (hasPermissions()) manager.ensureProxy()
                manager.emitStatus()
            }

            override fun onCancel(arguments: Any?) {
                eventSink = null
            }
        })

        MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getStatus" -> result.success(manager.status() + ("permissionsGranted" to hasPermissions()))
                "hasPermissions" -> result.success(hasPermissions())
                "requestPermissions" -> {
                    if (hasPermissions()) {
                        manager.ensureProxy()
                        result.success(true)
                    } else {
                        pendingPermissionResult?.success(false)
                        pendingPermissionResult = result
                        requestPermissions(requiredPermissions, REQ_PERMISSIONS)
                    }
                }
                "enableBluetooth" -> startForResult(Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE), REQ_ENABLE_BT, result)
                "makeDiscoverable" -> {
                    val seconds = (call.argument<Int>("seconds") ?: 120).coerceIn(30, 300)
                    val intent = Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE)
                        .putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, seconds)
                    startForResult(intent, REQ_DISCOVERABLE, result)
                }
                "openBluetoothSettings" -> {
                    startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                    result.success(null)
                }
                "register" -> {
                    if (!hasPermissions()) {
                        result.error("PERMISSION", "Bluetooth permissions not granted", null)
                    } else {
                        manager.register(
                            call.argument<String>("mode") ?: HidGamepadManager.MODE_GENERIC,
                            call.argument<Int>("rateHz") ?: 100,
                        )
                        result.success(null)
                    }
                }
                "unregister" -> { manager.unregister(); result.success(null) }
                "getPairedDevices" -> result.success(manager.pairedDevices())
                "connect" -> result.success(manager.connect(call.argument<String>("address") ?: ""))
                "disconnect" -> { manager.disconnect(); result.success(null) }
                "setState" -> {
                    val args = call.arguments as? List<*>
                    if (args != null && args.size >= 8) {
                        val s = manager.state
                        s.buttons = (args[0] as Number).toInt()
                        s.dpad = (args[1] as Number).toInt()
                        s.lx = (args[2] as Number).toDouble()
                        s.ly = (args[3] as Number).toDouble()
                        s.rx = (args[4] as Number).toDouble()
                        s.ry = (args[5] as Number).toDouble()
                        s.lt = (args[6] as Number).toDouble()
                        s.rt = (args[7] as Number).toDouble()
                    }
                    result.success(null)
                }
                "keepScreenOn" -> {
                    if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun startForResult(intent: Intent, code: Int, result: MethodChannel.Result) {
        try {
            pendingActivityResult?.success(false)
            pendingActivityResult = result
            @Suppress("DEPRECATION")
            startActivityForResult(intent, code)
        } catch (e: SecurityException) {
            pendingActivityResult = null
            result.error("PERMISSION", e.message, null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_ENABLE_BT || requestCode == REQ_DISCOVERABLE) {
            // For discoverability the result code is the duration in seconds, or RESULT_CANCELED.
            pendingActivityResult?.success(resultCode != RESULT_CANCELED)
            pendingActivityResult = null
            if (requestCode == REQ_ENABLE_BT) manager.ensureProxy()
            manager.emitStatus()
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_PERMISSIONS) {
            val granted = hasPermissions()
            if (granted) manager.ensureProxy()
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
            manager.emitStatus()
        }
    }

    override fun onDestroy() {
        if (::manager.isInitialized) manager.dispose()
        super.onDestroy()
    }
}
