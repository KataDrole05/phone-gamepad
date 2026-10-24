package com.example.phone_gamepad

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHidDevice
import android.bluetooth.BluetoothHidDeviceAppQosSettings
import android.bluetooth.BluetoothHidDeviceAppSdpSettings
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit

/**
 * Wraps Android's BluetoothHidDevice profile (API 28+): registers the phone as
 * a HID gamepad, tracks the host connection and streams input reports.
 *
 * All BluetoothHidDevice callbacks arrive on [callbackExecutor]; reports are
 * sent from [reportScheduler]. Events for Flutter are posted to the main thread.
 */
@SuppressLint("MissingPermission") // Permissions are requested by MainActivity; calls are guarded.
class HidGamepadManager(
    private val context: Context,
    private val emit: (Map<String, Any?>) -> Unit,
) {
    companion object {
        private const val TAG = "HidGamepad"
        const val MODE_GENERIC = "generic"
        const val MODE_SWITCH = "switch"
    }

    private val main = Handler(Looper.getMainLooper())
    private val adapter: BluetoothAdapter? =
        (context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter

    private val callbackExecutor = Executors.newSingleThreadExecutor()
    private val reportScheduler: ScheduledExecutorService = Executors.newSingleThreadScheduledExecutor()
    private var reportTask: ScheduledFuture<*>? = null
    private val sendLock = Any()

    private var hid: BluetoothHidDevice? = null
    private var proxyRequested = false
    private var pendingRegister = false

    val state = GamepadState()

    @Volatile private var mode = MODE_GENERIC
    @Volatile private var rateHz = 100
    @Volatile private var registered = false
    @Volatile private var host: BluetoothDevice? = null
    @Volatile private var connectionState = BluetoothProfile.STATE_DISCONNECTED
    @Volatile private var switchPro: SwitchProController? = null
    private var originalAdapterName: String? = null
    private var lastRumbleEmit = 0L
    private var lastError: String? = null

    val isSupported: Boolean get() = adapter != null

    // ------------------------------------------------------------------ setup

    fun ensureProxy() {
        val a = adapter ?: return
        if (hid != null || proxyRequested) return
        proxyRequested = try {
            a.getProfileProxy(context, profileListener, BluetoothProfile.HID_DEVICE)
        } catch (e: SecurityException) {
            fail("Missing Bluetooth permission: ${e.message}")
            false
        }
        if (!proxyRequested) fail("This phone does not expose the Bluetooth HID Device profile.")
    }

    private val profileListener = object : BluetoothProfile.ServiceListener {
        override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) {
            if (profile != BluetoothProfile.HID_DEVICE) return
            hid = proxy as BluetoothHidDevice
            Log.i(TAG, "HID device proxy connected")
            if (pendingRegister) {
                pendingRegister = false
                doRegister()
            }
            emitStatus()
        }

        override fun onServiceDisconnected(profile: Int) {
            if (profile != BluetoothProfile.HID_DEVICE) return
            hid = null
            proxyRequested = false
            registered = false
            host = null
            connectionState = BluetoothProfile.STATE_DISCONNECTED
            stopReports()
            emitStatus()
        }
    }

    // ------------------------------------------------------------ registration

    fun register(newMode: String, newRateHz: Int) {
        if (registered) unregister()
        mode = if (newMode == MODE_SWITCH) MODE_SWITCH else MODE_GENERIC
        rateHz = if (mode == MODE_SWITCH) 66 else newRateHz.coerceIn(30, 125)
        lastError = null
        if (hid == null) {
            pendingRegister = true
            ensureProxy()
            return
        }
        doRegister()
    }

    private fun doRegister() {
        val h = hid ?: return
        val sdp: BluetoothHidDeviceAppSdpSettings
        if (mode == MODE_SWITCH) {
            switchPro = SwitchProController(macBytes())
            renameAdapter(SwitchProController.NAME)
            sdp = BluetoothHidDeviceAppSdpSettings(
                SwitchProController.NAME, SwitchProController.DESCRIPTION,
                SwitchProController.PROVIDER, 0x08.toByte(), SwitchProController.DESCRIPTOR,
            )
        } else {
            switchPro = null
            restoreAdapterName()
            sdp = BluetoothHidDeviceAppSdpSettings(
                GenericGamepad.NAME, "Bluetooth gamepad", "Phone Gamepad",
                0x08.toByte(), // CoD minor: peripheral / gamepad
                GenericGamepad.DESCRIPTOR,
            )
        }
        val qos = BluetoothHidDeviceAppQosSettings(
            BluetoothHidDeviceAppQosSettings.SERVICE_BEST_EFFORT,
            800, 9, 0, 11250, BluetoothHidDeviceAppQosSettings.MAX,
        )
        val ok = try {
            h.registerApp(sdp, null, qos, callbackExecutor, hidCallback)
        } catch (e: SecurityException) {
            fail("Missing Bluetooth permission: ${e.message}")
            false
        }
        if (!ok) fail("registerApp failed. Another app may already be registered as a HID device.")
        emitStatus()
    }

    fun unregister() {
        stopReports()
        try {
            host?.let { hid?.disconnect(it) }
            hid?.unregisterApp()
        } catch (e: SecurityException) {
            Log.w(TAG, "unregister", e)
        }
        registered = false
        host = null
        connectionState = BluetoothProfile.STATE_DISCONNECTED
        restoreAdapterName()
        emitStatus()
    }

    fun connect(address: String): Boolean {
        val h = hid ?: return false.also { fail("HID profile not ready") }
        if (!registered) return false.also { fail("Register the gamepad first") }
        return try {
            val device = adapter?.getRemoteDevice(address) ?: return false
            h.connect(device)
        } catch (e: Exception) {
            fail("connect failed: ${e.message}")
            false
        }
    }

    fun disconnect() {
        try {
            host?.let { hid?.disconnect(it) }
        } catch (e: SecurityException) {
            fail("disconnect failed: ${e.message}")
        }
    }

    fun dispose() {
        unregister()
        try {
            hid?.let { adapter?.closeProfileProxy(BluetoothProfile.HID_DEVICE, it) }
        } catch (_: Exception) {
        }
        reportScheduler.shutdownNow()
        callbackExecutor.shutdownNow()
    }

    // --------------------------------------------------------------- callbacks

    private val hidCallback = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(pluggedDevice: BluetoothDevice?, registered: Boolean) {
            this@HidGamepadManager.registered = registered
            Log.i(TAG, "onAppStatusChanged registered=$registered plugged=${pluggedDevice?.address}")
            // The stack remembers the last "virtually plugged" host: reconnect to it.
            if (registered && pluggedDevice != null && mode == MODE_GENERIC) {
                try {
                    hid?.connect(pluggedDevice)
                } catch (_: SecurityException) {
                }
            }
            emitStatus()
        }

        override fun onConnectionStateChanged(device: BluetoothDevice, state: Int) {
            connectionState = state
            when (state) {
                BluetoothProfile.STATE_CONNECTED -> {
                    host = device
                    startReports()
                }
                BluetoothProfile.STATE_DISCONNECTED -> {
                    if (host == null || host?.address == device.address) {
                        host = null
                        stopReports()
                    }
                }
                else -> host = device
            }
            emitStatus()
        }

        override fun onGetReport(device: BluetoothDevice, type: Byte, id: Byte, bufferSize: Int) {
            val h = hid ?: return
            try {
                if (mode == MODE_GENERIC && type == BluetoothHidDevice.REPORT_TYPE_INPUT) {
                    synchronized(sendLock) {
                        h.replyReport(device, type, GenericGamepad.REPORT_ID.toByte(),
                            GenericGamepad.buildReport(state))
                    }
                } else {
                    h.reportError(device, BluetoothHidDevice.ERROR_RSP_UNSUPPORTED_REQ)
                }
            } catch (_: SecurityException) {
            }
        }

        override fun onSetReport(device: BluetoothDevice, type: Byte, id: Byte, data: ByteArray) {
            try {
                hid?.reportError(device, BluetoothHidDevice.ERROR_RSP_SUCCESS)
            } catch (_: SecurityException) {
            }
        }

        override fun onInterruptData(device: BluetoothDevice, reportId: Byte, data: ByteArray) {
            val sp = switchPro ?: return
            val (reply, rumble) = synchronized(sendLock) {
                sp.handleOutput(reportId.toInt() and 0xFF, data, state)
            }
            reply?.let { send(device, it.id, it.data) }
            if (rumble) {
                val now = System.currentTimeMillis()
                if (now - lastRumbleEmit > 120) {
                    lastRumbleEmit = now
                    post(mapOf("type" to "rumble"))
                }
            }
        }

        override fun onVirtualCableUnplug(device: BluetoothDevice) {
            host = null
            connectionState = BluetoothProfile.STATE_DISCONNECTED
            stopReports()
            emitStatus()
        }
    }

    // ----------------------------------------------------------------- reports

    private fun startReports() {
        stopReports()
        val periodUs = 1_000_000L / rateHz
        reportTask = reportScheduler.scheduleAtFixedRate({
            val device = host ?: return@scheduleAtFixedRate
            if (connectionState != BluetoothProfile.STATE_CONNECTED) return@scheduleAtFixedRate
            val sp = switchPro
            if (sp != null) {
                val r = synchronized(sendLock) { sp.buildStandardReport(state) }
                send(device, r.id, r.data)
            } else {
                send(device, GenericGamepad.REPORT_ID, GenericGamepad.buildReport(state))
            }
        }, 0, periodUs, TimeUnit.MICROSECONDS)
    }

    private fun stopReports() {
        reportTask?.cancel(false)
        reportTask = null
    }

    private fun send(device: BluetoothDevice, id: Int, data: ByteArray) {
        try {
            synchronized(sendLock) { hid?.sendReport(device, id, data) }
        } catch (e: Exception) {
            Log.w(TAG, "sendReport failed", e)
        }
    }

    // ------------------------------------------------------------------ status

    fun status(): Map<String, Any?> {
        val enabled = try { adapter?.isEnabled == true } catch (_: SecurityException) { false }
        val adapterName = try { adapter?.name } catch (_: SecurityException) { null }
        val h = host
        return mapOf(
            "type" to "status",
            "supported" to isSupported,
            "enabled" to enabled,
            "proxyReady" to (hid != null),
            "registered" to registered,
            "mode" to mode,
            "rateHz" to rateHz,
            "connectionState" to when (connectionState) {
                BluetoothProfile.STATE_CONNECTED -> "connected"
                BluetoothProfile.STATE_CONNECTING -> "connecting"
                BluetoothProfile.STATE_DISCONNECTING -> "disconnecting"
                else -> "disconnected"
            },
            "hostName" to h?.let { safeName(it) },
            "hostAddress" to h?.address,
            "adapterName" to adapterName,
            "switchInputMode" to switchPro?.inputMode,
            "switchPlayerLights" to switchPro?.playerLights,
            "error" to lastError,
        )
    }

    fun pairedDevices(): List<Map<String, Any?>> {
        val a = adapter ?: return emptyList()
        val devices = try { a.bondedDevices ?: emptySet() } catch (_: SecurityException) { emptySet() }
        return devices.map { d ->
            val major = try { d.bluetoothClass?.majorDeviceClass } catch (_: Exception) { null }
            mapOf(
                "name" to safeName(d),
                "address" to d.address,
                "kind" to when (major) {
                    BluetoothClass.Device.Major.COMPUTER -> "computer"
                    BluetoothClass.Device.Major.PHONE -> "phone"
                    BluetoothClass.Device.Major.AUDIO_VIDEO -> "audio"
                    BluetoothClass.Device.Major.PERIPHERAL -> "peripheral"
                    BluetoothClass.Device.Major.TOY -> "console"
                    else -> "other"
                },
                "connected" to (host?.address == d.address &&
                    connectionState == BluetoothProfile.STATE_CONNECTED),
            )
        }.sortedBy { (it["name"] as String).lowercase() }
    }

    fun emitStatus() = post(status())

    private fun post(event: Map<String, Any?>) = main.post { emit(event) }

    private fun fail(msg: String) {
        Log.w(TAG, msg)
        lastError = msg
        emitStatus()
    }

    private fun safeName(d: BluetoothDevice): String =
        try { d.name ?: d.address } catch (_: SecurityException) { d.address }

    // Switch mode advertises the device under the Pro Controller name.
    private fun renameAdapter(name: String) {
        val a = adapter ?: return
        try {
            if (originalAdapterName == null) originalAdapterName = a.name
            if (a.name != name) a.name = name
        } catch (e: SecurityException) {
            Log.w(TAG, "rename", e)
        }
    }

    private fun restoreAdapterName() {
        val a = adapter ?: return
        val original = originalAdapterName ?: return
        try {
            a.name = original
            originalAdapterName = null
        } catch (e: SecurityException) {
            Log.w(TAG, "restore name", e)
        }
    }

    /** Real MAC is hidden from apps since Android 6; fall back to a stable pseudo address. */
    private fun macBytes(): ByteArray {
        val addr = try { adapter?.address } catch (_: SecurityException) { null }
        if (addr != null && addr != "02:00:00:00:00:00") {
            val parts = addr.split(":")
            if (parts.size == 6) return ByteArray(6) { parts[it].toInt(16).toByte() }
        }
        val prefs = context.getSharedPreferences("phone_gamepad", Context.MODE_PRIVATE)
        var stored = prefs.getLong("pseudo_mac", 0L)
        if (stored == 0L) {
            // Pro Controllers use Nintendo's 98:B6:E9 OUI; the lower 24 bits are random.
            stored = (java.util.Random().nextLong() and 0xFFFFFFL) or 0x98B6E9000000L
            prefs.edit().putLong("pseudo_mac", stored).apply()
        }
        return ByteArray(6) { ((stored shr (8 * (5 - it))) and 0xFF).toByte() }
    }
}
