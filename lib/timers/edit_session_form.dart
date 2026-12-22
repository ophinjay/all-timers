import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/session_edit.dart';
import '../data/timer_store.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/blocks_widgets.dart';
import '../widgets/dialogs.dart';
import '../widgets/form_fields.dart';

/// Changes how long a finished session was, for when the timer was left
/// running through a break. Its start stays put where it can, and it never
/// runs into the session before or after it, or into the future.
class EditSessionForm extends StatefulWidget {
  const EditSessionForm({
    super.key,
    required this.store,
    required this.timer,
    required this.session,
    required this.onDelete,
  });

  final TimerStore store;
  final WorkTimer timer;
  final TimerSession session;

  /// Asks about deleting it, once this form has closed.
  final VoidCallback onDelete;

  @override
  State<EditSessionForm> createState() => _EditSessionFormState();
}

class _EditSessionFormState extends State<EditSessionForm> {
  final _length = DurationControllers();
  bool _saving = false;

  /// To the nearest minute, as that's what can be entered.
  int get _originalMinutes =>
      (widget.session.lengthAt(widget.store.now).inSeconds / 60).round();

  @override
  void initState() {
    super.initState();
    _length.setMinutes(_originalMinutes);
    for (final field in _length.all) {
      field.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final field in _length.all) {
      field.dispose();
    }
    super.dispose();
  }

  SessionFit? _fit(DateTime now) {
    final minutes = _length.totalMinutes;
    return minutes == null
        ? null
        : fitSession(
            widget.timer,
            widget.session,
            Duration(minutes: minutes),
            now,
          );
  }

  bool _changed(SessionFit fit) =>
      fit.start != widget.session.startedAt ||
      fit.end != widget.session.endedAt;

  Future<void> _save(SessionFit fit) async {
    if (_saving) return;
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    final saved = await tryOrTell(
      context,
      () => widget.store.updateSession(
        widget.timer,
        widget.session,
        startedAt: fit.start,
        endedAt: fit.end,
      ),
      failure: "Couldn't change the session.",
    );
    if (saved) {
      navigator.pop();
    } else if (mounted) {
      setState(() => _saving = false);
    }
  }

  String _range(DateTime start, DateTime end, DateTime now) {
    final sameDay =
        start.year == end.year &&
        start.month == end.month &&
        start.day == end.day;
    return '${dayLabel(start, now)}, ${timeOfDay(start)} – '
        '${sameDay ? timeOfDay(end) : dateTimeLabel(end, now)}';
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.store.now;
    final session = widget.session;
    final fit = _fit(now);
    final bounds = sessionBounds(widget.timer, session, now);
    final longest = bounds.longest;
    final String hint;
    if (_length.totalMinutes == null) {
      hint = 'Enter how long it was.';
    } else if (fit == null) {
      hint = longest == null
          ? "That doesn't fit here."
          : "That doesn't fit between the sessions around it. "
                'The longest is ${durationLabel(longest.inMinutes)}.';
    } else if (!_changed(fit)) {
      hint = 'No change.';
    } else {
      hint = 'Becomes ${_range(fit.start, fit.end, now)}.';
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormTitle('Edit session'),
        const SizedBox(height: 4),
        Text(
          _range(session.startedAt, session.endedAt ?? now, now),
          style: BlocksType.body(15, 22, color: BlocksColors.textMuted),
        ),
        const SizedBox(height: 18),
        Text(
          'How long',
          style: BlocksType.body(15, 20, weight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        DurationFields(
          controllers: _length,
          onSubmitted: () {
            if (fit != null && _changed(fit)) _save(fit);
          },
        ),
        const SizedBox(height: 8),
        Text(
          hint,
          style: BlocksType.body(
            14,
            20,
            color: fit == null && _length.totalMinutes != null
                ? Colors.red.shade800
                : BlocksColors.textMuted,
          ),
        ),
        const SizedBox(height: 20),
        PillButton(
          label: 'Save',
          isLoading: _saving,
          onPressed: fit != null && _changed(fit) ? () => _save(fit) : null,
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _saving
              ? null
              : () {
                  Navigator.of(context).pop();
                  widget.onDelete();
                },
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 48),
            foregroundColor: BlocksColors.ink,
            textStyle: BlocksType.body(15, 20, weight: FontWeight.w700),
          ),
          child: const Text('Delete session'),
        ),
      ],
    );
  }
}
