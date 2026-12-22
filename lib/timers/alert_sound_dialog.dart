import 'package:material_ui/material_ui.dart';

import '../data/alert_settings.dart';
import '../theme.dart';
import '../widgets/blocks_widgets.dart';

extension on AlertSound {
  String get label => switch (this) {
    AlertSound.chimeAndVoice => 'Chime and voice',
    AlertSound.chime => 'Chime only',
    AlertSound.voice => 'Voice only',
    AlertSound.none => 'No sound',
  };
}

/// Chooses what's heard on this device when a timer is ending soon. Each choice
/// is saved straight away.
class AlertSoundDialog extends StatefulWidget {
  const AlertSoundDialog({super.key, required this.settings});

  final AlertSettings settings;

  @override
  State<AlertSoundDialog> createState() => _AlertSoundDialogState();
}

class _AlertSoundDialogState extends State<AlertSoundDialog> {
  static const _failed = 'Something went wrong. Please try again.';

  AlertSound? _sound;
  String? _message;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final sound = await widget.settings.load();
      if (mounted) setState(() => _sound = sound);
    } catch (_) {
      _show(_failed);
    }
  }

  void _show(String? message) {
    if (mounted) setState(() => _message = message);
  }

  Future<void> _choose(AlertSound? sound) async {
    if (sound == null) return;
    final previous = _sound;
    setState(() {
      _sound = sound;
      _message = null;
    });
    try {
      await widget.settings.save(sound);
    } catch (_) {
      if (mounted) setState(() => _sound = previous);
      _show(_failed);
    }
  }

  Future<void> _test() async {
    _show(null);
    try {
      _show(switch (await widget.settings.test('Test timer')) {
        AlertTestResult.ok => null,
        AlertTestResult.silenced =>
          'This phone is on silent, vibrate or Do Not Disturb, or its '
              "notification volume is off, so you won't hear alerts.",
        AlertTestResult.notificationsOff =>
          "Notifications are off for Work Timer, so alerts can't be shown. "
              "Turn them on in this phone's settings.",
      });
    } catch (_) {
      _show(_failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: BlocksColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Alert sound', style: BlocksType.display(26, 32)),
              const SizedBox(height: 8),
              Text(
                "Plays when 90% of a timer's or task's time has passed. The voice "
                'says which one out loud. This only changes this device.',
                style: BlocksType.body(15, 22, color: BlocksColors.inkMuted),
              ),
              const SizedBox(height: 12),
              RadioGroup<AlertSound>(
                groupValue: _sound,
                onChanged: _choose,
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                    children: [
                      for (final sound in AlertSound.values)
                        RadioListTile<AlertSound>(
                          value: sound,
                          enabled: _sound != null,
                          contentPadding: EdgeInsets.zero,
                          activeColor: BlocksColors.ink,
                          title: Text(
                            sound.label,
                            style: BlocksType.body(
                              16,
                              22,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (_message case final message?) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: BlocksColors.alert,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(message, style: BlocksType.body(14, 20)),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedPillButton(
                      label: 'Play a test',
                      onPressed: _sound == null ? null : _test,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PillButton(
                      label: 'Done',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
