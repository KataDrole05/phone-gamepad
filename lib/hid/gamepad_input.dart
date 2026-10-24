import 'package:flutter/material.dart';

/// Positional button bits shared with the Kotlin side (GamepadState.kt).
/// Face buttons are named by position so the label set never changes what
/// the host receives.
abstract final class Btn {
  static const south = 0;
  static const east = 1;
  static const west = 2;
  static const north = 3;
  static const l1 = 4;
  static const r1 = 5;
  static const l2 = 6;
  static const r2 = 7;
  static const select = 8;
  static const start = 9;
  static const home = 10;
  static const l3 = 11;
  static const r3 = 12;
  static const capture = 13;
}

abstract final class DPad {
  static const up = 1;
  static const down = 2;
  static const left = 4;
  static const right = 8;
}

/// Label sets. Generic text/shapes only — no logos.
enum PadLayout { xbox, playstation, nintendo }

class FaceLabel {
  const FaceLabel(this.text, this.color);
  final String text;
  final Color color;
}

extension PadLayoutLabels on PadLayout {
  String get title => switch (this) {
        PadLayout.xbox => 'Xbox style (A B X Y)',
        PadLayout.playstation => 'PlayStation style (shapes)',
        PadLayout.nintendo => 'Nintendo style (B A Y X)',
      };

  /// Labels for the south, east, west and north face buttons.
  Map<int, FaceLabel> get face => switch (this) {
        PadLayout.xbox => const {
            Btn.south: FaceLabel('A', Color(0xFF5DBB63)),
            Btn.east: FaceLabel('B', Color(0xFFE5534B)),
            Btn.west: FaceLabel('X', Color(0xFF4A90E2)),
            Btn.north: FaceLabel('Y', Color(0xFFF2C744)),
          },
        PadLayout.playstation => const {
            Btn.south: FaceLabel('✕', Color(0xFF7FA7E8)), // cross
            Btn.east: FaceLabel('○', Color(0xFFE57373)), // circle
            Btn.west: FaceLabel('□', Color(0xFFD48FD6)), // square
            Btn.north: FaceLabel('△', Color(0xFF5FC9A8)), // triangle
          },
        PadLayout.nintendo => const {
            Btn.south: FaceLabel('B', Color(0xFFCFD3DA)),
            Btn.east: FaceLabel('A', Color(0xFFCFD3DA)),
            Btn.west: FaceLabel('Y', Color(0xFFCFD3DA)),
            Btn.north: FaceLabel('X', Color(0xFFCFD3DA)),
          },
      };

  List<String> get shoulders => switch (this) {
        PadLayout.xbox => const ['LB', 'RB', 'LT', 'RT'],
        PadLayout.playstation => const ['L1', 'R1', 'L2', 'R2'],
        PadLayout.nintendo => const ['L', 'R', 'ZL', 'ZR'],
      };

  List<String> get menu => switch (this) {
        PadLayout.xbox => const ['Back', 'Start'],
        PadLayout.playstation => const ['Share', 'Options'],
        PadLayout.nintendo => const ['−', '+'],
      };

  List<String> get sticks => switch (this) {
        PadLayout.playstation => const ['L3', 'R3'],
        _ => const ['LS', 'RS'],
      };
}

/// Mutable controller state built by the UI and pushed to the platform side.
class GamepadInput {
  int buttons = 0;
  int dpad = 0;
  double lx = 0, ly = 0, rx = 0, ry = 0;
  double lt = 0, rt = 0;

  void setButton(int bit, bool pressed) {
    buttons = pressed ? (buttons | (1 << bit)) : (buttons & ~(1 << bit));
  }

  bool isPressed(int bit) => buttons & (1 << bit) != 0;

  /// Wire format expected by MainActivity "setState".
  List<Object> toWire({double tiltX = 0}) => [
        buttons,
        dpad,
        (lx + tiltX).clamp(-1.0, 1.0),
        ly,
        rx,
        ry,
        lt,
        rt,
      ];
}
