package com.example.phone_gamepad

import kotlin.math.roundToInt

/**
 * Standard HID gamepad: 16 buttons, hat switch, two 8-bit sticks (X/Y, Z/Rz)
 * and two 8-bit analog triggers (Simulation Brake / Accelerator).
 *
 * Button order follows the Linux/Android BTN_GAMEPAD convention so Android and
 * Linux hosts map buttons correctly without a custom key layout:
 *   1 A(south) 2 B(east) 3 C 4 X(west) 5 Y(north) 6 Z 7 L1 8 R1 9 L2 10 R2
 *   11 Select 12 Start 13 Home 14 L3 15 R3 16 Capture
 */
object GenericGamepad {
    const val REPORT_ID = 1
    const val NAME = "Phone Gamepad"

    val DESCRIPTOR: ByteArray = bytes(
        0x05, 0x01,       // Usage Page (Generic Desktop)
        0x09, 0x05,       // Usage (Game Pad)
        0xA1, 0x01,       // Collection (Application)
        0x85, REPORT_ID,  //   Report ID (1)
        // 16 buttons
        0x05, 0x09,       //   Usage Page (Button)
        0x19, 0x01,       //   Usage Minimum (1)
        0x29, 0x10,       //   Usage Maximum (16)
        0x15, 0x00,       //   Logical Minimum (0)
        0x25, 0x01,       //   Logical Maximum (1)
        0x75, 0x01,       //   Report Size (1)
        0x95, 0x10,       //   Report Count (16)
        0x81, 0x02,       //   Input (Data, Var, Abs)
        // Hat switch (4 bits) + 4 bits padding
        0x05, 0x01,       //   Usage Page (Generic Desktop)
        0x09, 0x39,       //   Usage (Hat switch)
        0x15, 0x00,       //   Logical Minimum (0)
        0x25, 0x07,       //   Logical Maximum (7)
        0x75, 0x04,       //   Report Size (4)
        0x95, 0x01,       //   Report Count (1)
        0x81, 0x42,       //   Input (Data, Var, Abs, Null State)
        0x75, 0x04,       //   Report Size (4)
        0x95, 0x01,       //   Report Count (1)
        0x81, 0x03,       //   Input (Const)
        // Sticks: X, Y (left), Z, Rz (right)
        0x09, 0x01,       //   Usage (Pointer)
        0xA1, 0x00,       //   Collection (Physical)
        0x09, 0x30,       //     Usage (X)
        0x09, 0x31,       //     Usage (Y)
        0x09, 0x32,       //     Usage (Z)
        0x09, 0x35,       //     Usage (Rz)
        0x15, 0x00,       //     Logical Minimum (0)
        0x26, 0xFF, 0x00, //     Logical Maximum (255)
        0x75, 0x08,       //     Report Size (8)
        0x95, 0x04,       //     Report Count (4)
        0x81, 0x02,       //     Input (Data, Var, Abs)
        0xC0,             //   End Collection
        // Analog triggers
        0x05, 0x02,       //   Usage Page (Simulation Controls)
        0x09, 0xC5,       //   Usage (Brake)       -> left trigger
        0x09, 0xC4,       //   Usage (Accelerator) -> right trigger
        0x15, 0x00,       //   Logical Minimum (0)
        0x26, 0xFF, 0x00, //   Logical Maximum (255)
        0x75, 0x08,       //   Report Size (8)
        0x95, 0x02,       //   Report Count (2)
        0x81, 0x02,       //   Input (Data, Var, Abs)
        0xC0              // End Collection
    )

    private val BUTTON_MAP = intArrayOf(
        GamepadState.BTN_SOUTH, 0,
        GamepadState.BTN_EAST, 1,
        GamepadState.BTN_WEST, 3,
        GamepadState.BTN_NORTH, 4,
        GamepadState.BTN_L1, 6,
        GamepadState.BTN_R1, 7,
        GamepadState.BTN_L2, 8,
        GamepadState.BTN_R2, 9,
        GamepadState.BTN_SELECT, 10,
        GamepadState.BTN_START, 11,
        GamepadState.BTN_HOME, 12,
        GamepadState.BTN_L3, 13,
        GamepadState.BTN_R3, 14,
        GamepadState.BTN_CAPTURE, 15,
    )

    /** Builds the 9-byte input report (without the report ID). */
    fun buildReport(s: GamepadState): ByteArray {
        var bits = 0
        var i = 0
        while (i < BUTTON_MAP.size) {
            if (s.pressed(BUTTON_MAP[i])) bits = bits or (1 shl BUTTON_MAP[i + 1])
            i += 2
        }
        // Analog triggers also press the digital L2/R2 buttons past half travel.
        if (s.lt > 0.5) bits = bits or (1 shl 8)
        if (s.rt > 0.5) bits = bits or (1 shl 9)
        return byteArrayOf(
            (bits and 0xFF).toByte(),
            ((bits shr 8) and 0xFF).toByte(),
            (s.hat() and 0x0F).toByte(),
            axis(s.lx), axis(s.ly), axis(s.rx), axis(s.ry),
            trigger(maxOf(s.lt, if (s.pressed(GamepadState.BTN_L2)) 1.0 else 0.0)),
            trigger(maxOf(s.rt, if (s.pressed(GamepadState.BTN_R2)) 1.0 else 0.0)),
        )
    }

    private fun axis(v: Double): Byte =
        (((v.coerceIn(-1.0, 1.0) + 1.0) / 2.0) * 255.0).roundToInt().toByte()

    private fun trigger(v: Double): Byte = (v.coerceIn(0.0, 1.0) * 255.0).roundToInt().toByte()
}

fun bytes(vararg v: Int): ByteArray = ByteArray(v.size) { v[it].toByte() }
