import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'gamepad_input.dart';

enum HidMode { generic, switchPro }

extension HidModeWire on HidMode {
  String get wire => this == HidMode.switchPro ? 'switch' : 'generic';
  String get title =>
      this == HidMode.switchPro ? 'Switch Pro Controller (experimental)' : 'Generic HID gamepad';
}

class HidStatus {
  const HidStatus({
    this.supported = true,
    this.enabled = false,
    this.permissionsGranted = false,
    this.proxyReady = false,
    this.registered = false,
    this.mode = HidMode.generic,
    this.rateHz = 100,
    this.connectionState = 'disconnected',
    this.hostName,
    this.hostAddress,
    this.adapterName,
    this.switchInputMode,
    this.switchPlayerLights,
    this.error,
  });

  final bool supported;
  final bool enabled;
  final bool permissionsGranted;
  final bool proxyReady;
  final bool registered;
  final HidMode mode;
  final int rateHz;
  final String connectionState;
  final String? hostName;
  final String? hostAddress;
  final String? adapterName;
  final int? switchInputMode;
  final int? switchPlayerLights;
  final String? error;

  bool get connected => connectionState == 'connected';

  HidStatus merge(Map<dynamic, dynamic> m) => HidStatus(
        supported: m['supported'] as bool? ?? supported,
        enabled: m['enabled'] as bool? ?? enabled,
        permissionsGranted: m['permissionsGranted'] as bool? ?? permissionsGranted,
        proxyReady: m['proxyReady'] as bool? ?? proxyReady,
        registered: m['registered'] as bool? ?? registered,
        mode: m['mode'] == 'switch' ? HidMode.switchPro : HidMode.generic,
        rateHz: m['rateHz'] as int? ?? rateHz,
        connectionState: m['connectionState'] as String? ?? connectionState,
        hostName: m['hostName'] as String?,
        hostAddress: m['hostAddress'] as String?,
        adapterName: m['adapterName'] as String? ?? adapterName,
        switchInputMode: m['switchInputMode'] as int?,
        switchPlayerLights: m['switchPlayerLights'] as int?,
        error: m['error'] as String?,
      );

  HidStatus withPermissions(bool granted) => HidStatus(
        supported: supported,
        enabled: enabled,
        permissionsGranted: granted,
        proxyReady: proxyReady,
        registered: registered,
        mode: mode,
        rateHz: rateHz,
        connectionState: connectionState,
        hostName: hostName,
        hostAddress: hostAddress,
        adapterName: adapterName,
        switchInputMode: switchInputMode,
        switchPlayerLights: switchPlayerLights,
        error: error,
      );
}

class PairedHost {
  const PairedHost(this.name, this.address, this.kind, this.connected);
  final String name;
  final String address;
  final String kind;
  final bool connected;
}

/// Dart side of the Kotlin BluetoothHidDevice bridge (MainActivity.kt).
class HidService {
  HidService._();
  static final HidService instance = HidService._();

  static const _method = MethodChannel('phone_gamepad/hid');
  static const _events = EventChannel('phone_gamepad/events');

  final ValueNotifier<HidStatus> status = ValueNotifier(const HidStatus());
  final StreamController<void> _rumble = StreamController.broadcast();
  Stream<void> get rumble => _rumble.stream;

  StreamSubscription<dynamic>? _sub;
  bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> init() async {
    if (!_isAndroid) {
      status.value = const HidStatus(supported: false);
      return;
    }
    _sub ??= _events.receiveBroadcastStream().listen((event) {
      if (event is! Map) return;
      switch (event['type']) {
        case 'status':
          status.value = status.value.merge(event);
        case 'rumble':
          _rumble.add(null);
      }
    });
    await refresh();
  }

  Future<void> refresh() async {
    if (!_isAndroid) return;
    final m = await _method.invokeMethod<Map<dynamic, dynamic>>('getStatus');
    if (m != null) status.value = status.value.merge(m);
  }

  Future<bool> requestPermissions() async {
    if (!_isAndroid) return false;
    final ok = await _method.invokeMethod<bool>('requestPermissions') ?? false;
    status.value = status.value.withPermissions(ok);
    await refresh();
    return ok;
  }

  Future<bool> enableBluetooth() async =>
      await _method.invokeMethod<bool>('enableBluetooth') ?? false;

  Future<bool> makeDiscoverable([int seconds = 120]) async =>
      await _method.invokeMethod<bool>('makeDiscoverable', {'seconds': seconds}) ?? false;

  Future<void> openBluetoothSettings() => _method.invokeMethod('openBluetoothSettings');

  Future<void> register(HidMode mode, int rateHz) =>
      _method.invokeMethod('register', {'mode': mode.wire, 'rateHz': rateHz});

  Future<void> unregister() => _method.invokeMethod('unregister');

  Future<List<PairedHost>> pairedHosts() async {
    if (!_isAndroid) return const [];
    final list = await _method.invokeMethod<List<dynamic>>('getPairedDevices') ?? const [];
    return [
      for (final d in list.cast<Map<dynamic, dynamic>>())
        PairedHost(d['name'] as String, d['address'] as String, d['kind'] as String,
            d['connected'] as bool? ?? false),
    ];
  }

  Future<bool> connect(String address) async =>
      await _method.invokeMethod<bool>('connect', {'address': address}) ?? false;

  Future<void> disconnect() => _method.invokeMethod('disconnect');

  Future<void> keepScreenOn(bool on) async {
    if (_isAndroid) await _method.invokeMethod('keepScreenOn', on);
  }

  // ---- input state, throttled to at most one platform call every 8 ms ----
  List<Object>? _pending;
  Timer? _flushTimer;
  final Stopwatch _sinceSend = Stopwatch()..start();
  static const _minInterval = Duration(milliseconds: 8);

  void pushState(GamepadInput input, {double tiltX = 0}) {
    if (!_isAndroid) return;
    _pending = input.toWire(tiltX: tiltX);
    if (_sinceSend.elapsed >= _minInterval) {
      _flush();
    } else {
      _flushTimer ??= Timer(_minInterval - _sinceSend.elapsed, _flush);
    }
  }

  void _flush() {
    _flushTimer?.cancel();
    _flushTimer = null;
    final p = _pending;
    if (p == null) return;
    _pending = null;
    _sinceSend.reset();
    _method.invokeMethod('setState', p);
  }
}
