import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

InputDecoration blocksInputDecoration(
  String label, {
  String? hint,
  String? error,
}) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(28),
    borderSide: const BorderSide(color: BlocksColors.ink, width: 2),
  );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    counterText: '',
    errorText: error,
    floatingLabelStyle: BlocksType.body(15, 20, weight: FontWeight.w700),
    border: border,
    enabledBorder: border,
    focusedBorder: border,
  );
}

/// A form's title and close button.
class FormTitle extends StatelessWidget {
  const FormTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(title, style: BlocksType.display(26, 32))),
        IconButton(
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded, color: BlocksColors.ink),
        ),
      ],
    );
  }
}

/// The time that's this long after [now]. A day is the same time on the next
/// day, even when the clocks change.
DateTime endAfter(
  DateTime now, {
  int days = 0,
  int hours = 0,
  int minutes = 0,
}) => DateTime(
  now.year,
  now.month,
  now.day + days,
  now.hour,
  now.minute,
  now.second,
).add(Duration(hours: hours, minutes: minutes));

/// What's been typed into [DurationFields].
class DurationControllers {
  final days = TextEditingController();
  final hours = TextEditingController();
  final minutes = TextEditingController();

  List<TextEditingController> get all => [days, hours, minutes];

  /// Fills the fields with this long, as days, hours and minutes.
  void setMinutes(int total) {
    days.text = total ~/ 1440 == 0 ? '' : '${total ~/ 1440}';
    hours.text = total ~/ 60 % 24 == 0 ? '' : '${total ~/ 60 % 24}';
    minutes.text = total % 60 == 0 ? '' : '${total % 60}';
  }

  List<int> get _numbers => [
    for (final field in all) int.tryParse(field.text) ?? 0,
  ];

  /// Null if nothing has been entered, or only zeros.
  int? get totalMinutes {
    final [d, h, m] = _numbers;
    final total = (d * 24 + h) * 60 + m;
    return total == 0 ? null : total;
  }

  /// The end of this long from [now]. Null if nothing has been entered.
  DateTime? endFrom(DateTime now) {
    final [d, h, m] = _numbers;
    if (totalMinutes == null) return null;
    return endAfter(now, days: d, hours: h, minutes: m);
  }
}

class DurationFields extends StatelessWidget {
  const DurationFields({
    super.key,
    required this.controllers,
    required this.onSubmitted,
  });

  final DurationControllers controllers;
  final VoidCallback onSubmitted;

  Widget _field(
    String label,
    TextEditingController controller, {
    bool isLast = false,
  }) => Expanded(
    child: TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(3),
      ],
      textInputAction: isLast ? TextInputAction.done : TextInputAction.next,
      onSubmitted: isLast ? (_) => onSubmitted() : null,
      style: BlocksType.clock(17, 22, weight: FontWeight.w600),
      decoration: blocksInputDecoration(label, hint: '0'),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _field('Days', controllers.days),
        const SizedBox(width: 8),
        _field('Hours', controllers.hours),
        const SizedBox(width: 8),
        _field('Minutes', controllers.minutes, isLast: true),
      ],
    );
  }
}
