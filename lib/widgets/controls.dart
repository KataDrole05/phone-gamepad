import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../hid/gamepad_input.dart';

// Every control uses a raw [Listener] so each one tracks its own pointers:
// Flutter delivers each finger to the widget it went down on, which gives
// true multitouch (stick + buttons + trigger at the same time).

const _surface = Color(0xFF2A2F3A);
const _surfacePressed = Color(0xFF4B5466);
const _outline = Color(0xFF3D4555);

/// Momentary digital button.
class PadButton extends StatefulWidget {
  const PadButton({
    super.key,
    required this.label,
    required this.onChanged,
    this.color = Colors.white70,
    this.size = 56,
    this.circle = true,
    this.fontSize,
  });

  final String label;
  final ValueChanged<bool> onChanged;
  final Color color;
  final double size;
  final bool circle;
  final double? fontSize;

  @override
  State<PadButton> createState() => _PadButtonState();
}

class _PadButtonState extends State<PadButton> {
  final Set<int> _pointers = {};

  void _update(VoidCallback change) {
    final was = _pointers.isNotEmpty;
    change();
    final now = _pointers.isNotEmpty;
    if (was != now) {
      setState(() {});
      widget.onChanged(now);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pressed = _pointers.isNotEmpty;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => _update(() => _pointers.add(e.pointer)),
      onPointerUp: (e) => _update(() => _pointers.remove(e.pointer)),
      onPointerCancel: (e) => _update(() => _pointers.remove(e.pointer)),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 40),
        width: widget.circle ? widget.size : widget.size * 1.6,
        height: widget.size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: pressed ? widget.color.withValues(alpha: 0.55) : _surface,
          shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: widget.circle ? null : BorderRadius.circular(widget.size / 2),
          border: Border.all(color: widget.color.withValues(alpha: 0.8), width: 2),
        ),
        child: Text(
          widget.label,
          style: TextStyle(
            color: pressed ? Colors.white : widget.color,
            fontWeight: FontWeight.bold,
            fontSize: widget.fontSize ?? widget.size * 0.38,
          ),
        ),
      ),
    );
  }
}

/// Analog trigger: pressing near the top edge gives a light pull, near the
/// bottom edge a full pull; sliding the finger changes the value.
class TriggerButton extends StatefulWidget {
  const TriggerButton({
    super.key,
    required this.label,
    required this.onChanged,
    this.width = 110,
    this.height = 56,
  });

  final String label;
  final ValueChanged<double> onChanged;
  final double width;
  final double height;

  @override
  State<TriggerButton> createState() => _TriggerButtonState();
}

class _TriggerButtonState extends State<TriggerButton> {
  int? _pointer;
  double _value = 0;

  void _set(double v) {
    if (v == _value) return;
    setState(() => _value = v);
    widget.onChanged(v);
  }

  double _fromY(double dy) => 0.35 + 0.65 * (dy / widget.height).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        _pointer ??= e.pointer;
        if (_pointer == e.pointer) _set(_fromY(e.localPosition.dy));
      },
      onPointerMove: (e) {
        if (_pointer == e.pointer) _set(_fromY(e.localPosition.dy));
      },
      onPointerUp: (e) {
        if (_pointer == e.pointer) {
          _pointer = null;
          _set(0);
        }
      },
      onPointerCancel: (e) {
        if (_pointer == e.pointer) {
          _pointer = null;
          _set(0);
        }
      },
      child: Container(
        width: widget.width,
        height: widget.height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _outline, width: 2),
        ),
        child: Stack(
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: FractionallySizedBox(
                heightFactor: _value,
                widthFactor: 1,
                child: Container(color: Colors.tealAccent.withValues(alpha: 0.35)),
              ),
            ),
            Center(
              child: Text(widget.label,
                  style: const TextStyle(
                      color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 18)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Floating analog stick: the base re-centres where the finger lands inside
/// the touch area. Reports x/y in [-1, 1] (screen convention, down = +y).
class Thumbstick extends StatefulWidget {
  const Thumbstick({
    super.key,
    required this.onChanged,
    this.radius = 70,
    this.deadZone = 0.08,
  });

  final ValueChanged<Offset> onChanged;
  final double radius;
  final double deadZone;

  @override
  State<Thumbstick> createState() => _ThumbstickState();
}

class _ThumbstickState extends State<Thumbstick> {
  int? _pointer;
  Offset? _center;
  Offset _knob = Offset.zero; // normalized

  void _move(Offset local) {
    final c = _center!;
    var d = (local - c) / widget.radius;
    if (d.distance > 1) d = d / d.distance;
    final out = d.distance < widget.deadZone ? Offset.zero : d;
    setState(() => _knob = d);
    widget.onChanged(out);
  }

  void _release() {
    _pointer = null;
    setState(() {
      _center = null;
      _knob = Offset.zero;
    });
    widget.onChanged(Offset.zero);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final size = box.biggest;
      final defaultCenter = Offset(size.width / 2, size.height / 2);
      final c = _center ?? defaultCenter;
      final r = widget.radius;
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (_pointer != null) return;
          _pointer = e.pointer;
          // Keep the base fully inside the area.
          _center = Offset(
            e.localPosition.dx.clamp(r, math.max(r, size.width - r)),
            e.localPosition.dy.clamp(r, math.max(r, size.height - r)),
          );
          _move(e.localPosition);
        },
        onPointerMove: (e) {
          if (e.pointer == _pointer) _move(e.localPosition);
        },
        onPointerUp: (e) {
          if (e.pointer == _pointer) _release();
        },
        onPointerCancel: (e) {
          if (e.pointer == _pointer) _release();
        },
        child: CustomPaint(
          size: size,
          painter: _StickPainter(c, r, _knob, _pointer != null),
        ),
      );
    });
  }
}

class _StickPainter extends CustomPainter {
  _StickPainter(this.center, this.radius, this.knob, this.active);
  final Offset center;
  final double radius;
  final Offset knob;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(center, radius, Paint()..color = _surface);
    canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = _outline);
    canvas.drawCircle(
      center + knob * radius,
      radius * 0.45,
      Paint()..color = active ? const Color(0xFF8C9AB5) : _surfacePressed,
    );
  }

  @override
  bool shouldRepaint(_StickPainter old) =>
      old.center != center || old.knob != knob || old.active != active;
}

/// 8-way d-pad. Sliding the finger across it changes direction.
class DPadWidget extends StatefulWidget {
  const DPadWidget({super.key, required this.onChanged, this.size = 150});

  final ValueChanged<int> onChanged;
  final double size;

  @override
  State<DPadWidget> createState() => _DPadWidgetState();
}

class _DPadWidgetState extends State<DPadWidget> {
  int? _pointer;
  int _mask = 0;

  void _set(int mask) {
    if (mask == _mask) return;
    setState(() => _mask = mask);
    widget.onChanged(mask);
  }

  int _maskFor(Offset local) {
    final c = Offset(widget.size / 2, widget.size / 2);
    final d = local - c;
    if (d.distance < widget.size * 0.12) return 0;
    // 8 sectors of 45 degrees; angle 0 = right, counter-clockwise (screen y flipped).
    final angle = math.atan2(-d.dy, d.dx);
    final sector = ((angle / (math.pi / 4)).round() + 8) % 8;
    const masks = [
      DPad.right,
      DPad.right | DPad.up,
      DPad.up,
      DPad.up | DPad.left,
      DPad.left,
      DPad.left | DPad.down,
      DPad.down,
      DPad.down | DPad.right,
    ];
    return masks[sector];
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final arm = s / 3;
    Widget pad(int bit, IconData icon) {
      final on = _mask & bit != 0;
      return Container(
        width: arm,
        height: arm,
        decoration: BoxDecoration(
          color: on ? _surfacePressed : _surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _outline, width: 2),
        ),
        child: Icon(icon, color: on ? Colors.white : Colors.white54, size: arm * 0.7),
      );
    }

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        _pointer ??= e.pointer;
        if (e.pointer == _pointer) _set(_maskFor(e.localPosition));
      },
      onPointerMove: (e) {
        if (e.pointer == _pointer) _set(_maskFor(e.localPosition));
      },
      onPointerUp: (e) {
        if (e.pointer == _pointer) {
          _pointer = null;
          _set(0);
        }
      },
      onPointerCancel: (e) {
        if (e.pointer == _pointer) {
          _pointer = null;
          _set(0);
        }
      },
      child: SizedBox(
        width: s,
        height: s,
        child: Stack(children: [
          Positioned(left: arm, top: 0, child: pad(DPad.up, Icons.arrow_drop_up)),
          Positioned(left: arm, bottom: 0, child: pad(DPad.down, Icons.arrow_drop_down)),
          Positioned(left: 0, top: arm, child: pad(DPad.left, Icons.arrow_left)),
          Positioned(right: 0, top: arm, child: pad(DPad.right, Icons.arrow_right)),
        ]),
      ),
    );
  }
}

/// Diamond of four face buttons using the selected label set.
class FaceButtons extends StatelessWidget {
  const FaceButtons({
    super.key,
    required this.layout,
    required this.onChanged,
    this.buttonSize = 62,
  });

  final PadLayout layout;
  final void Function(int bit, bool pressed) onChanged;
  final double buttonSize;

  @override
  Widget build(BuildContext context) {
    final labels = layout.face;
    final b = buttonSize;
    final total = b * 2.9;
    Widget btn(int bit) => PadButton(
          label: labels[bit]!.text,
          color: labels[bit]!.color,
          size: b,
          onChanged: (p) => onChanged(bit, p),
        );
    return SizedBox(
      width: total,
      height: total,
      child: Stack(children: [
        Positioned(left: (total - b) / 2, top: 0, child: btn(Btn.north)),
        Positioned(left: (total - b) / 2, bottom: 0, child: btn(Btn.south)),
        Positioned(left: 0, top: (total - b) / 2, child: btn(Btn.west)),
        Positioned(right: 0, top: (total - b) / 2, child: btn(Btn.east)),
      ]),
    );
  }
}
