package com.example.phone_gamepad

import kotlin.math.roundToInt

/**
 * EXPERIMENTAL Nintendo Switch Pro Controller emulation.
 *
 * Based on public reverse-engineering work:
 *  - dekuNukem/Nintendo_Switch_Reverse_Engineering (report + subcommand docs)
 *  - mart1nro/joycontrol and Brikwerk/nxbt (Linux/BlueZ emulators)
 *  - JoyCon-Droid (Android BluetoothHidDevice based emulator)
 *
 * The console talks to the controller with output report 0x01 (rumble +
 * subcommand) and 0x10 (rumble only). The controller answers subcommands with
 * input report 0x21 and, once the console selects it, streams the "standard
 * full" input report 0x30 roughly every 15 ms.
 *
 * Whether the Switch accepts the phone depends heavily on the phone's
 * Bluetooth stack (SDP record, class of device, L2CAP timing); it may not work.
 */
class SwitchProController(private val macAddress: ByteArray) {

    companion object {
        const val NAME = "Pro Controller"
        const val DESCRIPTION = "Gamepad"
        const val PROVIDER = "Nintendo"
        const val REPORT_STANDARD = 0x30
        const val REPORT_SUBCMD_REPLY = 0x21
        const val REPORT_SIZE = 48

        private const val STICK_CENTER = 0x800
        private const val STICK_RANGE = 0x600

        /** HID report descriptor of the genuine Pro Controller (as used by nxbt/joycontrol). */
        val DESCRIPTOR: ByteArray = bytes(
            0x05, 0x01, 0x09, 0x05, 0xA1, 0x01,
            0x06, 0x01, 0xFF,
            0x85, 0x21, 0x09, 0x21, 0x75, 0x08, 0x95, 0x30, 0x81, 0x02,
            0x85, 0x30, 0x09, 0x30, 0x75, 0x08, 0x95, 0x30, 0x81, 0x02,
            0x85, 0x31, 0x09, 0x31, 0x75, 0x08, 0x96, 0x69, 0x01, 0x81, 0x02,
            0x85, 0x32, 0x09, 0x32, 0x75, 0x08, 0x96, 0x69, 0x01, 0x81, 0x02,
            0x85, 0x33, 0x09, 0x33, 0x75, 0x08, 0x96, 0x69, 0x01, 0x81, 0x02,
            0x85, 0x3F, 0x05, 0x09, 0x19, 0x01, 0x29, 0x10, 0x15, 0x00, 0x25, 0x01,
            0x75, 0x01, 0x95, 0x10, 0x81, 0x02,
            0x05, 0x01, 0x09, 0x39, 0x15, 0x00, 0x25, 0x07, 0x75, 0x04, 0x95, 0x01, 0x81, 0x42,
            0x05, 0x09, 0x75, 0x04, 0x95, 0x01, 0x81, 0x01,
            0x05, 0x01, 0x09, 0x30, 0x09, 0x31, 0x09, 0x33, 0x09, 0x34,
            0x16, 0x00, 0x00, 0x27, 0xFF, 0xFF, 0x00, 0x00, 0x75, 0x10, 0x95, 0x04, 0x81, 0x02,
            0x06, 0x01, 0xFF,
            0x85, 0x01, 0x09, 0x01, 0x75, 0x08, 0x95, 0x30, 0x91, 0x02,
            0x85, 0x10, 0x09, 0x10, 0x75, 0x08, 0x95, 0x30, 0x91, 0x02,
            0x85, 0x11, 0x09, 0x11, 0x75, 0x08, 0x95, 0x30, 0x91, 0x02,
            0x85, 0x12, 0x09, 0x12, 0x75, 0x08, 0x95, 0x30, 0x91, 0x02,
            0xC0
        )

        private val KNOWN_SUBCOMMANDS = setOf(
            0x01, 0x02, 0x03, 0x04, 0x08, 0x10, 0x21, 0x22, 0x30, 0x38, 0x40, 0x41, 0x48
        )
    }

    /** A report the caller should send: (reportId, 48-byte payload). */
    class Report(val id: Int, val data: ByteArray)

    private var timer = 0
    @Volatile var inputMode: Int = -1
        private set
    @Volatile var playerLights: Int = 0
        private set

    /** Simulated SPI flash (64 KiB, erased = 0xFF) holding calibration and colours. */
    private val spi = ByteArray(0x10000) { 0xFF.toByte() }

    init {
        // 0x6020: factory 6-axis calibration (acc offset, acc sens, gyro offset, gyro sens).
        put(0x6020, le16(0), le16(0), le16(0), le16(0x4000), le16(0x4000), le16(0x4000),
            le16(0), le16(0), le16(0), le16(0x343B), le16(0x343B), le16(0x343B))
        // 0x603D: factory left stick calibration (max-above, center, min-below).
        put(0x603D, pack12(STICK_RANGE, STICK_RANGE), pack12(STICK_CENTER, STICK_CENTER),
            pack12(STICK_RANGE, STICK_RANGE))
        // 0x6046: factory right stick calibration (center, min-below, max-above).
        put(0x6046, pack12(STICK_CENTER, STICK_CENTER), pack12(STICK_RANGE, STICK_RANGE),
            pack12(STICK_RANGE, STICK_RANGE))
        // 0x6050: body colour, button colour, left grip, right grip.
        put(0x6050, bytes(0x32, 0x32, 0x32, 0xFF, 0xFF, 0xFF, 0x32, 0x32, 0x32, 0x32, 0x32, 0x32))
        // 0x6080: 6-axis horizontal offsets + left stick parameters (dead zone / range ratio).
        put(0x6080, bytes(0x50, 0xFD, 0x00, 0x00, 0xC6, 0x0F,
            0x0F, 0x30, 0x61, 0x96, 0x30, 0xF3, 0xD4, 0x14, 0x54, 0x41, 0x15, 0x54,
            0xC7, 0x79, 0x9C, 0x33, 0x36, 0x63))
        // 0x6098: right stick parameters.
        put(0x6098, bytes(0x0F, 0x30, 0x61, 0x96, 0x30, 0xF3, 0xD4, 0x14, 0x54, 0x41, 0x15, 0x54,
            0xC7, 0x79, 0x9C, 0x33, 0x36, 0x63))
        // 0x8010..0x803F: user calibration stays 0xFF (= "no user calibration").
    }

    /** Periodic report (0x30). Sent from the start; harmless before the console asks for it. */
    fun buildStandardReport(s: GamepadState): Report {
        // Bytes 12..47 hold 3 IMU samples; left at zero (no motion data).
        return Report(REPORT_STANDARD, header(s))
    }

    /**
     * Handles an output report from the console. Returns the reply (or null)
     * plus whether the console sent a non-neutral rumble pattern.
     */
    fun handleOutput(reportId: Int, raw: ByteArray, s: GamepadState): Pair<Report?, Boolean> {
        // Some Android stacks keep the report ID as the first byte; detect that.
        val off = when {
            raw.size > 9 && (raw[9].toInt() and 0xFF) in KNOWN_SUBCOMMANDS -> 0
            raw.size > 10 && (raw[0].toInt() and 0xFF) == reportId &&
                (raw[10].toInt() and 0xFF) in KNOWN_SUBCOMMANDS -> 1
            else -> 0
        }
        val rumble = isRumbling(raw, off + 1)
        if (reportId != 0x01 || raw.size < off + 10) return Pair(null, rumble)

        val sub = raw[off + 9].toInt() and 0xFF
        val args = raw.copyOfRange(off + 10, raw.size)
        val r = header(s)
        r[13] = sub.toByte()
        var ack = 0x80
        var reply = ByteArray(0)

        when (sub) {
            0x01 -> { ack = 0x81; reply = bytes(0x03) }                 // BT manual pairing
            0x02 -> {                                                    // Device info
                ack = 0x82
                reply = bytes(0x03, 0x8B, 0x03, 0x02) + macAddress + bytes(0x01, 0x01)
            }
            0x03 -> { if (args.isNotEmpty()) inputMode = args[0].toInt() and 0xFF }
            0x04 -> { ack = 0x83 }                                       // Trigger elapsed time
            0x08 -> {}                                                   // Shipment low power
            0x10 -> {                                                    // SPI flash read
                ack = 0x90
                val addr = if (args.size >= 4) le32(args) else 0
                val len = if (args.size >= 5) (args[4].toInt() and 0xFF).coerceAtMost(0x1D) else 0
                val data = ByteArray(len) { i -> spi[(addr + i) and 0xFFFF] }
                reply = args.copyOfRange(0, minOf(5, args.size)) + data
            }
            0x21 -> {                                                    // NFC/IR MCU config
                ack = 0xA0
                reply = ByteArray(34)
                bytes(0x01, 0x00, 0xFF, 0x00, 0x08, 0x00, 0x1B, 0x01).copyInto(reply)
                reply[33] = 0xC8.toByte()
            }
            0x22 -> {}                                                   // MCU state
            0x30 -> { if (args.isNotEmpty()) playerLights = args[0].toInt() and 0xFF }
            0x38 -> {}                                                   // HOME light
            0x40, 0x41 -> {}                                             // IMU enable / sensitivity
            0x48 -> { ack = 0x82 }                                       // Enable vibration
            else -> {}
        }
        r[12] = ack.toByte()
        reply.copyInto(r, 14, 0, minOf(reply.size, REPORT_SIZE - 14))
        return Pair(Report(REPORT_SUBCMD_REPLY, r), rumble)
    }

    private fun header(s: GamepadState): ByteArray {
        val r = ByteArray(REPORT_SIZE)
        timer = (timer + 1) and 0xFF
        r[0] = timer.toByte()
        r[1] = 0x90.toByte()   // battery full + charging, Pro Controller connection info

        var right = 0
        var shared = 0
        var left = 0
        // Nintendo layout is positional: south=B, east=A, west=Y, north=X.
        if (s.pressed(GamepadState.BTN_WEST)) right = right or 0x01   // Y
        if (s.pressed(GamepadState.BTN_NORTH)) right = right or 0x02  // X
        if (s.pressed(GamepadState.BTN_SOUTH)) right = right or 0x04  // B
        if (s.pressed(GamepadState.BTN_EAST)) right = right or 0x08   // A
        if (s.pressed(GamepadState.BTN_R1)) right = right or 0x40     // R
        if (s.pressed(GamepadState.BTN_R2) || s.rt > 0.5) right = right or 0x80 // ZR
        if (s.pressed(GamepadState.BTN_SELECT)) shared = shared or 0x01  // Minus
        if (s.pressed(GamepadState.BTN_START)) shared = shared or 0x02   // Plus
        if (s.pressed(GamepadState.BTN_R3)) shared = shared or 0x04
        if (s.pressed(GamepadState.BTN_L3)) shared = shared or 0x08
        if (s.pressed(GamepadState.BTN_HOME)) shared = shared or 0x10
        if (s.pressed(GamepadState.BTN_CAPTURE)) shared = shared or 0x20
        val d = s.dpad
        if (d and GamepadState.DPAD_DOWN != 0) left = left or 0x01
        if (d and GamepadState.DPAD_UP != 0) left = left or 0x02
        if (d and GamepadState.DPAD_RIGHT != 0) left = left or 0x04
        if (d and GamepadState.DPAD_LEFT != 0) left = left or 0x08
        if (s.pressed(GamepadState.BTN_L1)) left = left or 0x40        // L
        if (s.pressed(GamepadState.BTN_L2) || s.lt > 0.5) left = left or 0x80 // ZL
        r[2] = right.toByte()
        r[3] = shared.toByte()
        r[4] = left.toByte()

        // Switch sticks: 12-bit, Y up = larger value; our Y is screen-down-positive.
        stick(s.lx, -s.ly).copyInto(r, 5)
        stick(s.rx, -s.ry).copyInto(r, 8)
        r[11] = 0x80.toByte()  // vibrator input report
        return r
    }

    private fun stick(x: Double, y: Double): ByteArray {
        val sx = (STICK_CENTER + x.coerceIn(-1.0, 1.0) * STICK_RANGE).roundToInt()
        val sy = (STICK_CENTER + y.coerceIn(-1.0, 1.0) * STICK_RANGE).roundToInt()
        return pack12(sx, sy)
    }

    private fun isRumbling(raw: ByteArray, start: Int): Boolean {
        if (raw.size < start + 8) return false
        // Neutral pattern per motor: 00 01 40 40. Amplitude lives in bytes 1 and 3.
        for (m in 0..1) {
            val b = start + m * 4
            val hfAmp = raw[b + 1].toInt() and 0xFE
            val lfAmp = raw[b + 3].toInt() and 0x7F
            if (hfAmp > 0x10 || lfAmp > 0x50) return true
        }
        return false
    }

    private fun put(addr: Int, vararg parts: ByteArray) {
        var a = addr
        for (p in parts) {
            p.copyInto(spi, a)
            a += p.size
        }
    }

    private fun pack12(a: Int, b: Int): ByteArray = byteArrayOf(
        (a and 0xFF).toByte(),
        (((a shr 8) and 0x0F) or ((b and 0x0F) shl 4)).toByte(),
        ((b shr 4) and 0xFF).toByte(),
    )

    private fun le16(v: Int) = byteArrayOf((v and 0xFF).toByte(), ((v shr 8) and 0xFF).toByte())

    private fun le32(b: ByteArray): Int =
        (b[0].toInt() and 0xFF) or ((b[1].toInt() and 0xFF) shl 8) or
            ((b[2].toInt() and 0xFF) shl 16) or ((b[3].toInt() and 0xFF) shl 24)
}
