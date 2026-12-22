import 'package:material_ui/material_ui.dart';

import '../data/timer_store.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/blocks_widgets.dart';
import '../widgets/form_fields.dart';

enum _EndKind {
  none('None'),
  duration('Duration'),
  date('Date & time');

  const _EndKind(this.label);

  final String label;
}

class NewTimerForm extends StatefulWidget {
  const NewTimerForm({super.key, required this.store});

  final TimerStore store;

  @override
  State<NewTimerForm> createState() => _NewTimerFormState();
}

class _NewTimerFormState extends State<NewTimerForm> {
  final _name = TextEditingController();
  final _duration = DurationControllers();
  final _worked = DurationControllers();
  late final _fields = [_name, ..._duration.all, ..._worked.all];

  _EndKind _endKind = _EndKind.none;

  /// Starts at the next full hour that's at least an hour away.
  late DateTime _endDate = _defaultEndDate();
  bool _startNow = true;
  bool _saving = false;
  String? _error;

  DateTime _defaultEndDate() {
    final now = widget.store.now;
    return DateTime(now.year, now.month, now.day, now.hour + 2);
  }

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

  /// The chosen end time, or null if there isn't a usable one.
  DateTime? _endsAt(DateTime now) {
    final end = switch (_endKind) {
      _EndKind.none => null,
      _EndKind.duration => _duration.endFrom(now),
      _EndKind.date => _endDate,
    };
    return end != null && end.isAfter(now) ? end : null;
  }

  /// Time already tracked elsewhere, if any was entered.
  Duration? get _workedBefore {
    final minutes = _worked.totalMinutes;
    return minutes == null ? null : Duration(minutes: minutes);
  }

  bool _canSubmit(DateTime now) =>
      _name.text.trim().isNotEmpty &&
      (_endKind == _EndKind.none || _endsAt(now) != null);

  Future<void> _submit() async {
    final now = widget.store.now;
    if (_saving) return;
    if (!_canSubmit(now)) {
      // The end time may have passed while the form was open.
      setState(() {});
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final name = _name.text.trim();
    try {
      final asWanted = await widget.store.create(
        name,
        endsAt: _endsAt(now),
        start: _startNow,
        workedBefore: _workedBefore,
      );
      navigator.pop();
      if (!asWanted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              "Created $name, but couldn't start it. "
              'Check your connection and try again.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = "Couldn't create the timer. Please try again.";
        });
      }
    }
  }

  Future<void> _pickDate() async {
    final now = widget.store.now;
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate.isBefore(today) ? today : _endDate,
      firstDate: today,
      lastDate: DateTime(now.year + 10, now.month, now.day),
    );
    if (picked == null || !mounted) return;
    setState(
      () => _endDate = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _endDate.hour,
        _endDate.minute,
      ),
    );
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_endDate),
    );
    if (picked == null || !mounted) return;
    setState(
      () => _endDate = DateTime(
        _endDate.year,
        _endDate.month,
        _endDate.day,
        picked.hour,
        picked.minute,
      ),
    );
  }

  Widget get _endKindPicker => SegmentedButton<_EndKind>(
    segments: [
      for (final kind in _EndKind.values)
        ButtonSegment(
          value: kind,
          label: Text(kind.label, textAlign: TextAlign.center),
        ),
    ],
    selected: {_endKind},
    onSelectionChanged: (selected) =>
        setState(() => _endKind = selected.single),
    showSelectedIcon: false,
    style: SegmentedButton.styleFrom(
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      foregroundColor: BlocksColors.ink,
      selectedForegroundColor: BlocksColors.surface,
      selectedBackgroundColor: BlocksColors.ink,
      side: const BorderSide(color: BlocksColors.ink, width: 2),
      textStyle: BlocksType.body(14, 18, weight: FontWeight.w700),
    ),
  );

  List<Widget> _endFields(DateTime now) {
    if (_endKind == _EndKind.none) return const [];
    final end = _endsAt(now);
    return [
      const SizedBox(height: 14),
      if (_endKind == _EndKind.duration)
        DurationFields(controllers: _duration, onSubmitted: _submit)
      else
        Row(
          children: [
            Expanded(
              flex: 3,
              child: OutlinedPillButton(
                label: dayLabel(_endDate, now),
                onPressed: _pickDate,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: OutlinedPillButton(
                label: timeOfDay(_endDate),
                onPressed: _pickTime,
              ),
            ),
          ],
        ),
      const SizedBox(height: 8),
      Text(
        end != null
            ? 'Ends ${dateTimeLabel(end, now)}'
            : _endKind == _EndKind.duration
            ? 'Enter how long until the timer ends.'
            : 'Choose a time in the future.',
        style: BlocksType.body(14, 20, color: BlocksColors.textMuted),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.store.now;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormTitle('New timer'),
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          autofocus: true,
          maxLength: 80,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          style: BlocksType.body(17, 22),
          decoration: blocksInputDecoration(
            'Name',
            hint: 'What are you timing?',
            error: _error,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Already worked',
          style: BlocksType.body(15, 20, weight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        DurationFields(controllers: _worked, onSubmitted: _submit),
        const SizedBox(height: 8),
        Text(
          _workedBefore == null
              ? 'Time you tracked elsewhere. Leave empty if none.'
              : 'Adds a session of '
                    '${durationLabel(_workedBefore!.inMinutes)} before now.',
          style: BlocksType.body(14, 20, color: BlocksColors.textMuted),
        ),
        const SizedBox(height: 18),
        Text(
          'End time',
          style: BlocksType.body(15, 20, weight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        _endKindPicker,
        ..._endFields(now),
        const SizedBox(height: 8),
        // Ink needs a Material of its own to show on the form's background.
        Material(
          type: MaterialType.transparency,
          child: CheckboxListTile(
            value: _startNow,
            onChanged: _saving
                ? null
                : (value) => setState(() => _startNow = value ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            activeColor: BlocksColors.ink,
            title: Text(
              'Start now',
              style: BlocksType.body(15, 20, weight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(height: 8),
        PillButton(
          label: 'Create timer',
          isLoading: _saving,
          onPressed: _canSubmit(now) ? _submit : null,
        ),
      ],
    );
  }
}
