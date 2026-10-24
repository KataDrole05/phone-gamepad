import 'package:flutter/material.dart';

import '../hid/gamepad_input.dart';
import '../settings.dart';

Future<void> showControllerSettings(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const ControllerSettingsSheet(),
  );
}

/// Layout picker, haptics and tilt-steering options.
class ControllerSettingsSheet extends StatelessWidget {
  const ControllerSettingsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Button labels', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              SegmentedButton<PadLayout>(
                segments: const [
                  ButtonSegment(value: PadLayout.xbox, label: Text('A B X Y')),
                  ButtonSegment(value: PadLayout.playstation, label: Text('✕ ○ □ △')),
                  ButtonSegment(value: PadLayout.nintendo, label: Text('B A Y X')),
                ],
                selected: {s.layout},
                onSelectionChanged: (v) => s.layout = v.first,
              ),
              const SizedBox(height: 4),
              Text(
                '${s.layout.title}. Labels only: the bottom face button is always '
                'sent as the same (south) button, so games see a consistent position.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const Divider(height: 24),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Haptic feedback'),
                subtitle: const Text('Vibrate on press (and on rumble in Switch mode)'),
                value: s.haptics,
                onChanged: (v) => s.haptics = v,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Tilt steering'),
                subtitle: const Text('Turn the phone like a steering wheel to move the left stick left/right'),
                value: s.tiltEnabled,
                onChanged: (v) => s.tiltEnabled = v,
              ),
              if (s.tiltEnabled) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Invert tilt direction'),
                  value: s.tiltInvert,
                  onChanged: (v) => s.tiltInvert = v,
                ),
                Text('Full lock at ${s.tiltMaxAngle.round()} degrees'),
                Slider(
                  min: 10,
                  max: 60,
                  divisions: 10,
                  value: s.tiltMaxAngle,
                  label: '${s.tiltMaxAngle.round()} deg',
                  onChanged: (v) => s.tiltMaxAngle = v,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
