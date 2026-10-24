import 'package:flutter/material.dart';

/// Explains which hosts accept this controller and why.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Compatibility & help')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          _Section(
            icon: Icons.check_circle,
            color: Colors.greenAccent,
            title: 'PC (Windows / macOS / Linux) and Android: supported',
            body: 'These hosts accept a generic Bluetooth HID gamepad. Use "Generic HID gamepad" '
                'mode, tap Register, then Make discoverable and pair "Phone Gamepad" (or this '
                "phone's Bluetooth name) from the host's Bluetooth settings. Once paired, the "
                'host appears in the paired hosts list and can reconnect from there.\n\n'
                'Windows sees a DirectInput gamepad, not an Xbox (XInput) controller. Games that '
                'only support XInput need Steam Input (Steam > Settings > Controller) or a tool '
                'such as an XInput wrapper. Linux and Android map the buttons to the standard '
                'gamepad layout automatically.',
          ),
          _Section(
            icon: Icons.science,
            color: Colors.amberAccent,
            title: 'Nintendo Switch: EXPERIMENTAL, may not work',
            body: 'The Switch only accepts its own Pro Controller and Joy-Con. "Switch Pro '
                'Controller" mode copies the Pro Controller HID descriptor, its "Pro Controller" '
                'name and the basic subcommand handshake (device info, SPI calibration reads, '
                'input mode, player lights), following open-source research by projects such '
                'as JoyCon-Droid, nxbt and joycontrol.\n\n'
                'To try it: select the mode, tap Register, make the phone discoverable, then on '
                'the Switch open Controllers > Change Grip/Order and wait. Whether it pairs '
                "depends on your phone's Bluetooth stack (class of device, SDP record, timing), "
                'which an app cannot fully control. Many phones will fail to pair or will drop '
                'the connection. There is no motion (gyro) data and no NFC.',
          ),
          _Section(
            icon: Icons.block,
            color: Colors.redAccent,
            title: 'Xbox and PlayStation consoles: not supported directly',
            body: 'Xbox and PlayStation consoles do not accept third-party Bluetooth HID '
                'controllers; they need licensed hardware and authentication. Workaround: '
                'connect this controller to a Windows PC or Mac and stream the console to it. '
                'Use the Xbox app (Xbox remote play) or PlayStation Remote Play. The streaming '
                'app reads the controller on the PC and forwards input to the console. If the '
                'app does not recognise the controller, Steam Input or an XInput wrapper can '
                'make it appear as a standard controller.',
          ),
          _Section(
            icon: Icons.phone_iphone,
            color: Colors.white54,
            title: 'iPhone / iOS: not possible',
            body: 'iOS does not let apps act as a Bluetooth HID peripheral, so this app is '
                'Android-only (Android 9 or newer, using the BluetoothHidDevice API). Some '
                'Android phone makers ship builds with this profile disabled; on those phones, '
                'registration fails.',
          ),
          _Section(
            icon: Icons.build,
            color: Colors.lightBlueAccent,
            title: 'Troubleshooting',
            body: '- Only one app at a time can be registered as a HID device. Close other '
                'keyboard/mouse/gamepad emulator apps.\n'
                '- If a PC was paired while the app was in another mode, remove the pairing on '
                'both sides and pair again.\n'
                '- Pairing a PC with the phone as a headset or file-transfer device is not the '
                'same as pairing it as a controller. Pair after tapping Register.\n'
                '- Keep the app in the foreground while playing; the screen stays on in the '
                'controller view.\n'
                '- Switch mode renames the phone to "Pro Controller" while registered. The original '
                'name is restored when you unregister or switch back to generic mode.',
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.icon, required this.color, required this.title, required this.body});

  final IconData icon;
  final Color color;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, color: color),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
            ]),
            const SizedBox(height: 8),
            Text(body),
          ],
        ),
      ),
    );
  }
}
