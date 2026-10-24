package com.example.phone_gamepad

/**
 * Layout-independent controller state pushed from Flutter.
 *
 * Face buttons are *positional* (south/east/west/north) so that the label set
 * chosen in the UI (Xbox / PlayStation / Nintendo) never changes what the host
 * receives. Each output mode maps these to its own report format.
 */
class GamepadState {
    @Volatile var buttons: Int = 0
    @Volatile var dpad: Int = 0
    // Sticks in [-1, 1]; Y uses screen convention (down = positive).
    @Volatile var lx: Double = 0.0
    @Volatile var ly: Double = 0.0
    @Volatile var rx: Double = 0.0
    @Volatile var ry: Double = 0.0
    // Triggers in [0, 1].
    @Volatile var lt: Double = 0.0
    @Volatile var rt: Double = 0.0

    fun pressed(bit: Int) = (buttons and (1 shl bit)) != 0

    fun reset() {
        buttons = 0; dpad = 0
        lx = 0.0; ly = 0.0; rx = 0.0; ry = 0.0; lt = 0.0; rt = 0.0
    }

    /** Hat switch value 0..7 (N, NE, E, SE, S, SW, W, NW), 8 = centered/null. */
    fun hat(): Int {
        val up = dpad and DPAD_UP != 0
        val down = dpad and DPAD_DOWN != 0
        val left = dpad and DPAD_LEFT != 0
        val right = dpad and DPAD_RIGHT != 0
        return when {
            up && right -> 1
            down && right -> 3
            down && left -> 5
            up && left -> 7
            up -> 0
            right -> 2
            down -> 4
            left -> 6
            else -> 8
        }
    }

    companion object {
        const val BTN_SOUTH = 0
        const val BTN_EAST = 1
        const val BTN_WEST = 2
        const val BTN_NORTH = 3
        const val BTN_L1 = 4
        const val BTN_R1 = 5
        const val BTN_L2 = 6
        const val BTN_R2 = 7
        const val BTN_SELECT = 8
        const val BTN_START = 9
        const val BTN_HOME = 10
        const val BTN_L3 = 11
        const val BTN_R3 = 12
        const val BTN_CAPTURE = 13

        const val DPAD_UP = 1
        const val DPAD_DOWN = 2
        const val DPAD_LEFT = 4
        const val DPAD_RIGHT = 8
    }
}
