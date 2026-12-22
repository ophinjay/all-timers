import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/timer_store.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/blocks_widgets.dart';
import '../widgets/form_fields.dart';

/// `62.5` as 6250. Null unless it's an amount above zero.
int? parseCents(String text) {
  final match = RegExp(r'^(\d{0,6})(?:[.,](\d{0,2}))?$')
      .firstMatch(text.trim());
  if (match == null) return null;
  final dollars = int.tryParse(match[1]!) ?? 0;
  final cents = int.parse((match[2] ?? '').padRight(2, '0'));
  final total = dollars * 100 + cents;
  return total > 0 ? total : null;
}

class NewProjectForm extends StatefulWidget {
  const NewProjectForm({super.key, required this.store});

  final TimerStore store;

  @override
  State<NewProjectForm> createState() => _NewProjectFormState();
}

class _NewProjectFormState extends State<NewProjectForm> {
  final _name = TextEditingController();
  final _rate = TextEditingController();
  final _taskTime = DurationControllers();
  final _worked = DurationControllers();
  final _earned = TextEditingController();
  late final _fields = [
    _name,
    _rate,
    ..._taskTime.all,
    ..._worked.all,
    _earned,
  ];
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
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

  /// Work done before, if both its time and what it earned were entered.
  EarlierWork? get _earlierWork {
    final minutes = _worked.totalMinutes;
    final cents = parseCents(_earned.text);
    return minutes == null || cents == null
        ? null
        : EarlierWork(minutes: minutes, amountCents: cents);
  }

  /// Both or neither, as the rate for it comes from the two together.
  bool get _earlierWorkValid =>
      _earlierWork != null ||
      (_worked.totalMinutes == null && _earned.text.trim().isEmpty);

  Future<void> _submit() async {
    final rate = parseCents(_rate.text);
    if (_saving ||
        rate == null ||
        _name.text.trim().isEmpty ||
        !_earlierWorkValid) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.store.createProject(
        name: _name.text,
        hourlyRateCents: rate,
        taskMinutes: _taskTime.totalMinutes,
        earlierWork: _earlierWork,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = "Couldn't create the project. Please try again.";
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final taskMinutes = _taskTime.totalMinutes;
    final earlier = _earlierWork;
    final canSubmit =
        _name.text.trim().isNotEmpty &&
        parseCents(_rate.text) != null &&
        _earlierWorkValid;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormTitle('New project'),
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          autofocus: true,
          maxLength: 80,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          style: BlocksType.body(17, 22),
          decoration: blocksInputDecoration(
            'Name',
            hint: 'Who or what is it for?',
            error: _error,
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _rate,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(
              RegExp(r'^\d{0,6}([.,]\d{0,2})?'),
            ),
          ],
          textInputAction: TextInputAction.next,
          style: BlocksType.clock(17, 22, weight: FontWeight.w600),
          decoration: blocksInputDecoration(r'Hourly rate ($)', hint: '0.00'),
        ),
        const SizedBox(height: 18),
        Text(
          'Time for each task',
          style: BlocksType.body(15, 20, weight: FontWeight.w700),
        ),
        const SizedBox(height: 14),
        DurationFields(controllers: _taskTime, onSubmitted: _submit),
        const SizedBox(height: 8),
        Text(
          taskMinutes == null
              ? 'Leave empty for no limit.'
              : 'Each task expires ${durationLabel(taskMinutes)} after you '
                    'start it.',
          style: BlocksType.body(14, 20, color: BlocksColors.textMuted),
        ),
        const SizedBox(height: 18),
        Text(
          'Already worked',
          style: BlocksType.body(15, 20, weight: FontWeight.w700),
        ),
        const SizedBox(height: 14),
        DurationFields(controllers: _worked, onSubmitted: _submit),
        const SizedBox(height: 14),
        TextField(
          controller: _earned,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(
              RegExp(r'^\d{0,6}([.,]\d{0,2})?'),
            ),
          ],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          style: BlocksType.clock(17, 22, weight: FontWeight.w600),
          decoration: blocksInputDecoration(
            r'Already earned ($)',
            hint: '0.00',
          ),
        ),
        const SizedBox(height: 8),
        Text(
          earlier != null
              ? 'Saved as a finished task of '
                    '${durationLabel(earlier.minutes)} that earned '
                    '${money(earlier.amountCents)} '
                    '(${rateLabel(earlier.hourlyRateCents)}).'
              : _earlierWorkValid
              ? 'Work you did elsewhere. Leave both empty if none.'
              : 'Enter both the time and what it earned, or leave both empty.',
          style: BlocksType.body(14, 20, color: BlocksColors.textMuted),
        ),
        const SizedBox(height: 20),
        PillButton(
          label: 'Create project',
          isLoading: _saving,
          onPressed: canSubmit ? _submit : null,
        ),
      ],
    );
  }
}
