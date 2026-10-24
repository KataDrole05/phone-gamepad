<p align="center"><img src="assets/banner.png" alt="Phone Gamepad" width="100%"></p>

<p align="center"><img alt="Flutter" src="https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white"> <img alt="Dart" src="https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white"> <img alt="Kotlin" src="https://img.shields.io/badge/Kotlin-7F52FF?logo=kotlin&logoColor=white"> <img alt="Android" src="https://img.shields.io/badge/Android-3DDC84?logo=android&logoColor=white"> <img alt="License: MIT" src="https://img.shields.io/badge/License-MIT-yellow.svg"></p>

A Flutter app that turns an Android phone (Android 9 / API 28+) into a Bluetooth game controller, held sideways.
It uses Android's `BluetoothHidDevice` API through a Kotlin platform channel, so the phone pairs with the host as a real Bluetooth HID gamepad. The host needs no companion app.

## Platform compatibility

| Host | Status | Notes |
|---|---|---|
| Windows / macOS / Linux PC | Supported (primary target) | Generic HID gamepad. Windows sees a DirectInput device, not XInput. For XInput-only games, use Steam Input or an XInput wrapper. |
| Android phone / tablet / TV | Supported | Buttons follow the Linux `BTN_GAMEPAD` order, so Android maps A/B/X/Y, shoulders, sticks and triggers natively. |
| Nintendo Switch | **EXPERIMENTAL, may not work** | The Switch only accepts Pro Controller / Joy-Con. Switch mode imitates a Pro Controller (see below). Success depends on the phone's Bluetooth stack. |
| Xbox / PlayStation consoles | Not supported directly | These consoles do not accept third-party Bluetooth HID controllers. **Workaround:** connect this controller to a PC and play through the Xbox app (remote play) or PlayStation Remote Play. Steam Input or an XInput wrapper can help if the streaming app does not see the controller. |
| iPhone / iOS | Not possible | iOS does not let apps act as Bluetooth HID peripherals. The app is Android-only. |

The same information is in the app's **Compatibility & help** screen.

## Features

- Landscape multitouch controller: two floating thumbsticks, an 8-way d-pad, face buttons, bumpers, analog triggers (press higher or lower on the trigger for a lighter or full pull), Select/Start, Home, Capture and L3/R3.
- Layout picker for button labels: Xbox style (A B X Y), PlayStation style (shapes) and Nintendo style (B A Y X). It uses generic text and shapes, not logos. Labels never change what is sent: face buttons are positional (south, east, west, north).
- Haptic feedback on presses. In Switch mode, the phone also vibrates when the console sends rumble.
- Optional tilt steering (`sensors_plus` accelerometer): turn the phone like a wheel to drive the left stick X axis. Max angle and invert are adjustable.
- Connection screen:
  - Bluetooth permissions (`BLUETOOTH_CONNECT`, `BLUETOOTH_ADVERTISE` and `BLUETOOTH_SCAN` on Android 12+).
  - Turn on Bluetooth and make the phone discoverable.
  - Register or unregister the HID app.
  - List paired hosts and connect or disconnect.
  - Choose the report rate (60-125 Hz).

## Usage (PC / Android host)

1. Open the app and grant the "Nearby devices" permission.
2. Leave the mode on **Generic**, then tap **Register gamepad**.
3. Tap **Make discoverable**. On the host, open Bluetooth settings and pair with the phone.
4. Tap **Open controller**. Next time, tap the host in the **Paired hosts** list to reconnect, or let the host reconnect.

## HID report (generic mode)

Report ID 1, 9 bytes:

- 16 buttons: A, B, C, X, Y, Z, L1, R1, L2, R2, Select, Start, Home, L3, R3, Capture.
- Hat switch: 4 bits, with a null state.
- Sticks: X/Y for the left stick and Z/Rz for the right stick, 8 bits each.
- Triggers: Simulation Brake (left) and Accelerator (right), 8 bits each.

The triggers also press digital buttons 9 and 10 past half travel. Some hosts ignore the Brake/Accelerator axes, so the digital buttons make sure the triggers always work.

## Switch Pro Controller mode (experimental)

This mode is based on public reverse-engineering work: dekuNukem's *Nintendo_Switch_Reverse_Engineering*, **nxbt**, **joycontrol** and **JoyCon-Droid**. It does the following:

- Registers the genuine Pro Controller HID report descriptor (input 0x21/0x30/0x31-0x33/0x3F, output 0x01/0x10-0x12). The SDP entry uses the name "Pro Controller", provider "Nintendo" and the gamepad subclass.
- Renames the phone's Bluetooth adapter to "Pro Controller" while registered and restores the old name afterwards.
- Answers the console's subcommands with 0x21 replies:
  - Device info (0x02)
  - Set input mode (0x03)
  - Trigger elapsed time (0x04)
  - Low power (0x08)
  - **SPI flash reads** (0x10), served from a simulated flash that holds stick and IMU factory calibration and colours
  - MCU config/state (0x21/0x22)
  - Player lights (0x30), HOME light (0x38), IMU (0x40/0x41), vibration (0x48) and manual pairing (0x01)
- Streams standard full 0x30 reports every 15 ms (about 66 Hz). They contain 12-bit sticks, the Nintendo button layout, and zeroed IMU data.

To try it: select **Switch Pro (experimental)**, register, make the phone discoverable, then open **Controllers > Change Grip/Order** on the Switch.

Known limitations: Android does not let apps set the Bluetooth class of device or control the SDP record and L2CAP timing in detail. Many phones therefore fail to pair or disconnect after a few seconds. Android also hides the real Bluetooth MAC from apps, so the device-info reply uses a stable pseudo address with Nintendo's OUI. There is no gyro, NFC or IR.

## Project layout

```
lib/main.dart                       app entry, landscape + immersive mode
lib/hid/gamepad_input.dart          button bits, layouts/labels, input state
lib/hid/hid_service.dart            MethodChannel/EventChannel wrapper (throttled state push)
lib/settings.dart                   in-memory settings (layout, haptics, tilt, mode, rate)
lib/screens/connection_screen.dart  permissions, mode, register, discoverable, paired hosts
lib/screens/controller_screen.dart  controller UI, tilt steering, haptics
lib/screens/help_screen.dart        compatibility / workarounds
lib/widgets/controls.dart           thumbstick, d-pad, buttons, analog triggers
lib/widgets/settings_sheet.dart     layout picker + options
android/app/src/main/kotlin/com/example/phone_gamepad/
  MainActivity.kt                   channels, runtime permissions, enable/discoverable intents
  HidGamepadManager.kt              BluetoothHidDevice registration, connection, report loop
  GenericGamepad.kt                 generic HID descriptor + report builder
  SwitchProController.kt            Pro Controller descriptor, subcommands, simulated SPI
  GamepadState.kt                   shared positional state
```

## Build

```
flutter pub get
flutter analyze
flutter build apk
```

Minimum SDK 28. The project was verified with `flutter analyze` (no issues) and `flutter build apk --debug`. It has not been tested on real hardware or hosts yet.

## License

Released under the [MIT License](LICENSE).
