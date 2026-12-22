import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/timer_store.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/blocks_widgets.dart';
import '../widgets/dialogs.dart';
import '../widgets/form_fields.dart';

/// Shows what a task will earn, and takes a note of what was done. It stays open
/// if completing fails, so the note isn't lost.
class CompleteTaskDialog extends StatefulWidget {
  const CompleteTaskDialog({
    super.key,
    required this.store,
    required this.project,
    required this.timer,
  });

  final TimerStore store;

  /// As it was when this opened, so that it's always this task that's completed.
  final Project project;
  final WorkTimer timer;

  @override
  State<CompleteTaskDialog> createState() => _CompleteTaskDialogState();
}

class _CompleteTaskDialogState extends State<CompleteTaskDialog> {
  final _note = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _complete() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.store.completeTask(widget.project, note: _note.text);
      // Otherwise it has been closed already, and this would close the page.
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = "Couldn't complete the task. Check your connection and try again.";
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final rate = widget.project.hourlyRateCents;
    return BlocksDialog(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Complete task?', style: BlocksType.display(26, 32)),
          const SizedBox(height: 12),
          // A running task keeps counting until it's completed.
          ListenableBuilder(
            listenable: store,
            builder: (context, _) {
              final timer = store.timerById(widget.timer.id) ?? widget.timer;
              final minutes = billableMinutes(timer.totalAt(store.now));
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      money(earnedCents(minutes, rate)),
                      style: BlocksType.clock(40, 48),
                    ),
                  ),
                  Text(
                    '$minutes min × ${rateLabel(rate)}',
                    style: BlocksType.clock(
                      16,
                      24,
                      weight: FontWeight.w500,
                      color: BlocksColors.inkMuted,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _note,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _complete(),
            style: BlocksType.body(17, 22),
            decoration: blocksInputDecoration(
              'Note (optional)',
              hint: 'What did you work on?',
            ),
          ),
          if (_error case final error?) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: BlocksColors.alert,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(error, style: BlocksType.body(14, 20)),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedPillButton(
                  label: 'Cancel',
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PillButton(
                  label: 'Complete',
                  isLoading: _saving,
                  onPressed: _complete,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
