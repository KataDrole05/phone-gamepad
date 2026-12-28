import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../hid/gamepad_input.dart';
import '../hid/hid_service.dart';
import '../settings.dart';
import '../widgets/controls.dart';
import '../widgets/settings_sheet.dart';

/// Full-screen landscape controller surface.
class ControllerScreen extends StatefulWidget {
  const ControllerScreen({super.key});

  @override
  State<ControllerScreen> createState() => _ControllerScreenState();
}

class _ControllerScreenState extends State<ControllerScreen> {
  final _input = GamepadInput();
  final _hid = HidService.instance;
  final _settings = AppSettings.instance;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  StreamSubscription<void>? _rumbleSub;
  double _tiltX = 0;
  DateTime _lastRumble = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _hid.keepScreenOn(true);
    _settings.addListener(_onSettings);
    _onSettings();
    _rumbleSub = _hid.rumble.listen((_) {
      final now = DateTime.now();
      if (_settings.haptics && now.difference(_lastRumble).inMilliseconds > 150) {
        _lastRumble = now;
        HapticFeedback.heavyImpact();
      }
    });
  }

  @override
  void dispose() {
    _settings.removeListener(_onSettings);
    _accelSub?.cancel();
    _rumbleSub?.cancel();
    // Release everything so the host doesn't see stuck buttons.
    _input
      ..buttons = 0
      ..dpad = 0
      ..lx = 0
      ..ly = 0
      ..rx = 0
      ..ry = 0
      ..lt = 0
      ..rt = 0;
    _hid.pushState(_input);
    _hid.keepScreenOn(false);
    super.dispose();
  }

  void _onSettings() {
    if (_settings.tiltEnabled && _accelSub == null) {
      _accelSub = accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
          .listen(_onAccel, onError: (_) {});
    } else if (!_settings.tiltEnabled && _accelSub != null) {
      _accelSub?.cancel();
      _accelSub = null;
      _tiltX = 0;
      _push();
    }
    if (mounted) setState(() {});
  }

  /// Steering-wheel tilt: in landscape gravity lies mostly along the device X
  /// axis; rotating the phone in the screen plane moves it into the Y axis.
  void _onAccel(AccelerometerEvent e) {
    final sign = e.x >= 0 ? 1.0 : -1.0; // handles both landscape orientations
    final angleDeg = math.atan2(e.y * sign, e.x.abs()) * 180 / math.pi;
    var t = angleDeg.abs() < 2 ? 0.0 : (angleDeg / _settings.tiltMaxAngle).clamp(-1.0, 1.0);
    if (_settings.tiltInvert) t = -t;
    if ((t - _tiltX).abs() > 0.005) {
      _tiltX = t;
      _push();
    }
  }

  void _push() => _hid.pushState(_input, tiltX: _tiltX);

  void _button(int bit, bool pressed) {
    if (pressed && _settings.haptics) HapticFeedback.lightImpact();
    _input.setButton(bit, pressed);
    _push();
  }

  @override
  Widget build(BuildContext context) {
    final layout = _settings.layout;
    final shoulders = layout.shoulders;
    final menu = layout.menu;
    final sticks = layout.sticks;

    return Scaffold(
      backgroundColor: const Color(0xFF15181E),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            children: [
              // ---- shoulder row ----
              SizedBox(
                height: 56,
                child: Row(
                  children: [
                    TriggerButton(
                      label: shoulders[2],
                      onChanged: (v) {
                        _input.lt = v;
                        _push();
                      },
                    ),
                    const SizedBox(width: 10),
                    PadButton(
                      label: shoulders[0],
                      circle: false,
                      size: 50,
                      fontSize: 18,
                      onChanged: (p) => _button(Btn.l1, p),
                    ),
                    const Spacer(),
                    _StatusPill(onSettings: () => showControllerSettings(context)),
                    const Spacer(),
                    PadButton(
                      label: shoulders[1],
                      circle: false,
                      size: 50,
                      fontSize: 18,
                      onChanged: (p) => _button(Btn.r1, p),
                    ),
                    const SizedBox(width: 10),
                    TriggerButton(
                      label: shoulders[3],
                      onChanged: (v) {
                        _input.rt = v;
                        _push();
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // ---- main area ----
              Expanded(
                child: LayoutBuilder(builder: (context, box) {
                  final h = box.maxHeight;
                  final stickRadius = math.min(h * 0.24, 72.0);
                  final dpadSize = math.min(h * 0.52, 160.0);
                  final faceSize = math.min(h * 0.19, 64.0);
                  return Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: Stack(children: [
                          Positioned(
                            left: 0,
                            top: 0,
                            right: dpadSize * 0.35,
                            bottom: dpadSize * 0.55,
                            child: Thumbstick(
                              radius: stickRadius,
                              onChanged: (o) {
                                _input.lx = o.dx;
                                _input.ly = o.dy;
                                _push();
                              },
                            ),
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: DPadWidget(
                              size: dpadSize,
                              onChanged: (m) {
                                if (m != 0 && _settings.haptics) HapticFeedback.selectionClick();
                                _input.dpad = m;
                                _push();
                              },
                            ),
                          ),
                        ]),
                      ),
                      Expanded(
                        flex: 3,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                PadButton(
                                    label: menu[0],
                                    circle: false,
                                    size: 36,
                                    fontSize: 13,
                                    onChanged: (p) => _button(Btn.select, p)),
                                PadButton(
                                    label: menu[1],
                                    circle: false,
                                    size: 36,
                                    fontSize: 13,
                                    onChanged: (p) => _button(Btn.start, p)),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                PadButton(
                                    label: '◉',
                                    size: 40,
                                    fontSize: 16,
                                    color: Colors.white54,
                                    onChanged: (p) => _button(Btn.capture, p)),
                                PadButton(
                                    label: '⌂',
                                    size: 52,
                                    fontSize: 24,
                                    color: Colors.tealAccent,
                                    onChanged: (p) => _button(Btn.home, p)),
                                const SizedBox(width: 40),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                PadButton(
                                    label: sticks[0],
                                    size: 44,
                                    fontSize: 14,
                                    onChanged: (p) => _button(Btn.l3, p)),
                                PadButton(
                                    label: sticks[1],
                                    size: 44,
                                    fontSize: 14,
                                    onChanged: (p) => _button(Btn.r3, p)),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 5,
                        child: Stack(children: [
                          Positioned(
                            left: 0,
                            right: faceSize * 1.6,
                            top: faceSize * 2.2,
                            bottom: 0,
                            child: Thumbstick(
                              radius: stickRadius,
                              onChanged: (o) {
                                _input.rx = o.dx;
                                _input.ry = o.dy;
                                _push();
                              },
                            ),
                          ),
                          Positioned(
                            right: 0,
                            top: 0,
                            child: FaceButtons(
                              layout: layout,
                              buttonSize: faceSize,
                              onChanged: _button,
                            ),
                          ),
                        ]),
                      ),
                    ],
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.onSettings});
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<HidStatus>(
      valueListenable: HidService.instance.status,
      builder: (context, s, _) {
        final color = s.connected
            ? Colors.greenAccent
            : (s.connectionState == 'connecting'
                ? Colors.amberAccent
                : Colors.redAccent);

        final text = s.connected
            ? (s.hostName ?? 'Connected')
            : (s.registered ? 'Waiting for host' : 'Not registered');

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Back to connection',
              icon: const Icon(Icons.arrow_back, color: Colors.white54),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            Icon(Icons.circle, size: 10, color: color),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: Text(
                text,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Bluetooth diagnostics',
              icon: const Icon(Icons.info_outline, color: Colors.cyanAccent),
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Bluetooth diagnostics'),
                    content: SingleChildScrollView(
                      child: SelectableText(
                        'Supported: ${s.supported}\n'
                        'Bluetooth enabled: ${s.enabled}\n'
                        'Permissions: ${s.permissionsGranted}\n'
                        'HID proxy ready: ${s.proxyReady}\n'
                        'Registered: ${s.registered}\n'
                        'Mode: ${s.mode}\n'
                        'Connection: ${s.connectionState}\n'
                        'Adapter name: ${s.adapterName ?? "Unknown"}\n'
                        'Host: ${s.hostName ?? "None"}\n'
                        'Error: ${s.error ?? "None"}',
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                );
              },
            ),
            IconButton(
              tooltip: 'Controller settings',
              icon: const Icon(Icons.tune, color: Colors.white54),
              onPressed: onSettings,
            ),
          ],
        );
      },
    );
  }
}

