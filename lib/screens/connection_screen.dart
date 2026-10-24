import 'package:flutter/material.dart';

import '../hid/hid_service.dart';
import '../settings.dart';
import '../widgets/settings_sheet.dart';
import 'controller_screen.dart';
import 'help_screen.dart';

/// Setup screen: permissions, mode, registration, discoverability, paired hosts.
class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key});

  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  final _hid = HidService.instance;
  final _settings = AppSettings.instance;
  List<PairedHost> _hosts = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _hid.status.addListener(_onStatus);
    _init();
  }

  @override
  void dispose() {
    _hid.status.removeListener(_onStatus);
    super.dispose();
  }

  Future<void> _init() async {
    await _hid.init();
    if (_hid.status.value.supported) {
      await _hid.requestPermissions();
      await _loadHosts();
    }
  }

  String? _lastConnection;
  void _onStatus() {
    final s = _hid.status.value;
    final key = '${s.connectionState}/${s.hostAddress}/${s.registered}';
    if (key != _lastConnection) {
      _lastConnection = key;
      _loadHosts();
    }
    if (mounted) setState(() {});
  }

  Future<void> _loadHosts() async {
    if (!_hid.status.value.permissionsGranted) return;
    final hosts = await _hid.pairedHosts();
    if (mounted) setState(() => _hosts = hosts);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final s = _hid.status.value;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Phone Gamepad'),
        actions: [
          IconButton(
            tooltip: 'Controller settings',
            icon: const Icon(Icons.tune),
            onPressed: () => showControllerSettings(context),
          ),
          IconButton(
            tooltip: 'Compatibility & help',
            icon: const Icon(Icons.help_outline),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => const HelpScreen())),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.sports_esports),
        label: const Text('Open controller'),
        onPressed: () => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const ControllerScreen())),
      ),
      body: !s.supported
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Bluetooth HID is only available on Android 9+ devices with Bluetooth. '
                    'iOS does not allow apps to act as Bluetooth controllers.'),
              ),
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: _setupPanel(s)),
                const VerticalDivider(width: 1),
                Expanded(flex: 4, child: _hostsPanel(s)),
              ],
            ),
    );
  }

  Widget _setupPanel(HidStatus s) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        _statusCard(s),
        if (s.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(s.error!, style: TextStyle(color: theme.colorScheme.error)),
          ),
        const SizedBox(height: 12),
        if (!s.permissionsGranted)
          FilledButton.icon(
            icon: const Icon(Icons.bluetooth_searching),
            label: const Text('Grant Bluetooth permissions'),
            onPressed: () => _run(() async {
              final ok = await _hid.requestPermissions();
              if (!ok) _snack('Permissions denied. Enable "Nearby devices" in app settings.');
              await _loadHosts();
            }),
          )
        else if (!s.enabled)
          FilledButton.icon(
            icon: const Icon(Icons.bluetooth),
            label: const Text('Turn on Bluetooth'),
            onPressed: () => _run(() async {
              await _hid.enableBluetooth();
              await _hid.refresh();
            }),
          ),
        const SizedBox(height: 8),
        Text('Controller mode', style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        SegmentedButton<HidMode>(
          segments: const [
            ButtonSegment(value: HidMode.generic, label: Text('Generic (PC / Android)')),
            ButtonSegment(value: HidMode.switchPro, label: Text('Switch Pro (experimental)')),
          ],
          selected: {_settings.mode},
          onSelectionChanged: s.registered ? null : (v) => setState(() => _settings.mode = v.first),
        ),
        if (_settings.mode == HidMode.switchPro)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Experimental: imitates a Pro Controller. It may not pair, depending on the phone. '
              'Pair from Switch > Controllers > Change Grip/Order. The phone is renamed '
              '"Pro Controller" while registered.',
              style: TextStyle(color: Colors.amberAccent),
            ),
          )
        else ...[
          const SizedBox(height: 8),
          Text('Report rate: ${_settings.rateHz} Hz'),
          Slider(
            min: 60,
            max: 125,
            divisions: 13,
            value: _settings.rateHz.toDouble(),
            label: '${_settings.rateHz} Hz',
            onChanged: s.registered ? null : (v) => setState(() => _settings.rateHz = v.round()),
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!s.registered)
              FilledButton.icon(
                icon: const Icon(Icons.app_registration),
                label: const Text('Register gamepad'),
                onPressed: _busy || !s.permissionsGranted || !s.enabled
                    ? null
                    : () => _run(() => _hid.register(_settings.mode, _settings.rateHz)),
              )
            else
              OutlinedButton.icon(
                icon: const Icon(Icons.power_settings_new),
                label: const Text('Unregister'),
                onPressed: _busy ? null : () => _run(_hid.unregister),
              ),
            OutlinedButton.icon(
              icon: const Icon(Icons.visibility),
              label: const Text('Make discoverable'),
              onPressed: _busy || !s.permissionsGranted
                  ? null
                  : () => _run(() async {
                        final ok = await _hid.makeDiscoverable(180);
                        _snack(ok
                            ? 'Discoverable for 3 minutes. Pair from the host now.'
                            : 'Discoverability was declined.');
                      }),
            ),
            TextButton.icon(
              icon: const Icon(Icons.settings_bluetooth),
              label: const Text('Bluetooth settings'),
              onPressed: _hid.openBluetoothSettings,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Steps: 1) Register  2) Make discoverable  3) On the host, pair with '
          '"${s.adapterName ?? 'this phone'}"  4) Open controller. Previously paired hosts can '
          'connect from the list.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _statusCard(HidStatus s) {
    final (IconData icon, Color color, String title) = s.connected
        ? (Icons.link, Colors.greenAccent, 'Connected to ${s.hostName ?? s.hostAddress}')
        : s.connectionState == 'connecting'
            ? (Icons.sync, Colors.amberAccent, 'Connecting...')
            : s.registered
                ? (Icons.hourglass_top, Colors.lightBlueAccent, 'Registered, waiting for a host')
                : (Icons.link_off, Colors.white54, 'Not registered');
    final details = <String>[
      'Mode: ${s.mode.title}',
      if (s.registered && s.mode == HidMode.generic) 'Reports: ${s.rateHz} Hz',
      if (s.mode == HidMode.switchPro && s.switchInputMode != null && s.switchInputMode! >= 0)
        'Switch input mode: 0x${s.switchInputMode!.toRadixString(16)}',
      if (s.mode == HidMode.switchPro && (s.switchPlayerLights ?? 0) != 0)
        'Player lights: 0b${s.switchPlayerLights!.toRadixString(2)}',
      if (!s.proxyReady && s.permissionsGranted && s.enabled) 'HID profile not ready yet',
    ];
    return Card(
      child: ListTile(
        leading: Icon(icon, color: color, size: 32),
        title: Text(title),
        subtitle: Text(details.join('\n')),
        trailing: s.connected
            ? TextButton(onPressed: () => _run(_hid.disconnect), child: const Text('Disconnect'))
            : null,
      ),
    );
  }

  Widget _hostsPanel(HidStatus s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          title: const Text('Paired hosts'),
          subtitle: const Text('Tap to connect (register first)'),
          trailing: IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _loadHosts,
          ),
        ),
        Expanded(
          child: _hosts.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No paired devices yet. Register, make the phone discoverable, '
                      'then pair from your PC or Android device.'),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: _hosts.length,
                  itemBuilder: (context, i) {
                    final h = _hosts[i];
                    return ListTile(
                      leading: Icon(_iconFor(h.kind)),
                      title: Text(h.name),
                      subtitle: Text(h.address),
                      trailing: h.connected
                          ? const Icon(Icons.check_circle, color: Colors.greenAccent)
                          : null,
                      onTap: !s.registered || _busy
                          ? null
                          : () => _run(() async {
                                if (h.connected) {
                                  await _hid.disconnect();
                                } else {
                                  final ok = await _hid.connect(h.address);
                                  if (!ok) _snack('Could not start connection to ${h.name}');
                                }
                              }),
                    );
                  },
                ),
        ),
      ],
    );
  }

  IconData _iconFor(String kind) => switch (kind) {
        'computer' => Icons.computer,
        'phone' => Icons.smartphone,
        'audio' => Icons.headphones,
        'console' => Icons.videogame_asset,
        'peripheral' => Icons.keyboard,
        _ => Icons.bluetooth,
      };
}
