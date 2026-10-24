import 'package:flutter/foundation.dart';

import 'hid/gamepad_input.dart';
import 'hid/hid_service.dart';

/// In-memory user preferences shared by all screens.
class AppSettings extends ChangeNotifier {
  AppSettings._();
  static final AppSettings instance = AppSettings._();

  PadLayout _layout = PadLayout.xbox;
  bool _haptics = true;
  bool _tiltEnabled = false;
  bool _tiltInvert = false;
  double _tiltMaxAngle = 30; // degrees of tilt for full stick deflection
  HidMode _mode = HidMode.generic;
  int _rateHz = 100;

  PadLayout get layout => _layout;
  bool get haptics => _haptics;
  bool get tiltEnabled => _tiltEnabled;
  bool get tiltInvert => _tiltInvert;
  double get tiltMaxAngle => _tiltMaxAngle;
  HidMode get mode => _mode;
  int get rateHz => _rateHz;

  set layout(PadLayout v) => _set(() => _layout = v);
  set haptics(bool v) => _set(() => _haptics = v);
  set tiltEnabled(bool v) => _set(() => _tiltEnabled = v);
  set tiltInvert(bool v) => _set(() => _tiltInvert = v);
  set tiltMaxAngle(double v) => _set(() => _tiltMaxAngle = v);
  set mode(HidMode v) => _set(() {
        _mode = v;
        // Nintendo labels match the Switch's positional layout.
        if (v == HidMode.switchPro) _layout = PadLayout.nintendo;
      });
  set rateHz(int v) => _set(() => _rateHz = v);

  void _set(VoidCallback f) {
    f();
    notifyListeners();
  }
}
