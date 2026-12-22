import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/timer_store.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/blocks_widgets.dart';
import '../widgets/dialogs.dart';
import '../widgets/form_fields.dart';

/// Changes a completed task's time, for when the timer was left running through
/// a break. What it earned follows, at the rate it was done at.
class EditTaskForm extends StatefulWidget {
  const EditTaskForm({
    super.key,
    required this.store,
    required this.project,
    required this.task,
    required this.onDelete,
  });

  final TimerStore store;
  final Project project;
  final CompletedTask task;

  /// Asks about deleting it, once this form has closed.
  final VoidCallback onDelete;

  @override
  State<EditTaskForm> createState() => _EditTaskFormState();
}

class _EditTaskFormState extends State<EditTaskForm> {
  final _length = DurationControllers();
  late final _note = TextEditingController(text: widget.task.note);
  late final _fields = [..._length.all, _note];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _length.setMinutes(widget.task.minutes);
    for (final field in _fields) {
      field.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  bool get _changed =>
      _length.totalMinutes != widget.task.minutes ||
      _note.text.trim() != widget.task.note;

  Future<void> _save() async {
    final minutes = _length.totalMinutes;
    if (_saving || minutes == null || !_changed) return;
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    final saved = await tryOrTell(
      context,
      () => widget.store.updateCompletedTask(
        widget.project,
        widget.task,
        note: _note.text.trim(),
        minutes: minutes,
      ),
      failure: "Couldn't change the task.",
    );
    if (saved) {
      navigator.pop();
    } else if (mounted) {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final minutes = _length.totalMinutes;
    final canSave = minutes != null && _changed;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormTitle('Edit task'),
        const SizedBox(height: 8),
        TextField(
          controller: _note,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          style: BlocksType.body(17, 22),
          decoration: blocksInputDecoration(
            'Note',
            hint: 'What was worked on?',
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'How long',
          style: BlocksType.body(15, 20, weight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        DurationFields(controllers: _length, onSubmitted: _save),
        const SizedBox(height: 8),
        Text(
          minutes == null
              ? 'Enter how long it was.'
              : '${money(earnedCents(minutes, task.hourlyRateCents))} at '
                    '${rateLabel(task.hourlyRateCents)}'
                    '${minutes == task.minutes ? '' : ' (was ${money(task.amountCents)})'}.',
          style: BlocksType.body(14, 20, color: BlocksColors.textMuted),
        ),
        const SizedBox(height: 20),
        PillButton(
          label: 'Save',
          isLoading: _saving,
          onPressed: canSave ? _save : null,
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
          child: const Text('Delete task'),
        ),
      ],
    );
  }
}
