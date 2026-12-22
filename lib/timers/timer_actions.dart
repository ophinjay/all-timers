import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/timer_store.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';

/// What can be done to one timer from its page, or to several from the list.
enum TimerAction {
  reset('Reset', Icons.restart_alt_rounded),
  delete('Delete', Icons.delete_outline_rounded);

  const TimerAction(this.label, this.icon);

  final String label;
  final IconData icon;

  /// Resetting does nothing to a timer that has never run.
  bool appliesTo(List<WorkTimer> timers) => switch (this) {
    reset => timers.any((timer) => timer.sessions.isNotEmpty),
    delete => timers.isNotEmpty,
  };
}

String _describe(List<WorkTimer> timers) =>
    timers.length == 1 ? timers.single.name : '${timers.length} timers';

String _consequence(TimerAction action, List<WorkTimer> timers) {
  final (noun, them, their) = timers.length == 1
      ? ('timer', 'it', 'its')
      : ('timers', 'them', 'their');
  final effect = switch (action) {
    TimerAction.reset =>
      'This pauses the $noun, deletes all $their sessions and sets $them back '
          'to ${clock(Duration.zero)}.',
    TimerAction.delete => 'This deletes the $noun and all $their sessions.',
  };
  return "$effect You can't undo this.";
}

/// Asks first, then resets or deletes these timers, telling the user if that
/// fails. Returns whether it was done.
Future<bool> confirmTimerAction(
  BuildContext context,
  TimerStore store,
  TimerAction action,
  List<WorkTimer> timers,
) async {
  if (timers.isEmpty) return false;
  final confirmed = await showConfirmDialog(
    context,
    title: '${action.label} ${_describe(timers)}?',
    message: _consequence(action, timers),
    action: action.label,
  );
  if (!confirmed || !context.mounted) return false;
  final ids = {for (final timer in timers) timer.id};
  return tryOrTell(
    context,
    () => switch (action) {
      TimerAction.reset => store.reset(ids),
      TimerAction.delete => store.delete(ids),
    },
    failure: "Couldn't ${action.label.toLowerCase()} ${_describe(timers)}.",
  );
}

/// The more menu on a timer's page.
class TimerMoreButton extends StatelessWidget {
  const TimerMoreButton({super.key, required this.store, required this.timer});

  final TimerStore store;
  final WorkTimer timer;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<TimerAction>(
      tooltip: 'More',
      enabled: !store.isBusy(timer.id),
      icon: const Icon(Icons.more_vert_rounded),
      iconColor: BlocksColors.ink,
      position: PopupMenuPosition.under,
      color: BlocksColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: BlocksColors.ink, width: 2),
      ),
      onSelected: (action) =>
          confirmTimerAction(context, store, action, [timer]),
      itemBuilder: (_) => [
        for (final action in TimerAction.values)
          _item(action, enabled: action.appliesTo([timer])),
      ],
    );
  }

  PopupMenuItem<TimerAction> _item(
    TimerAction action, {
    required bool enabled,
  }) {
    final color = BlocksColors.ink.withValues(alpha: enabled ? 1 : 0.45);
    return PopupMenuItem(
      value: action,
      enabled: enabled,
      child: Row(
        children: [
          Icon(action.icon, size: 22, color: color),
          const SizedBox(width: 12),
          Text(
            action.label,
            style: BlocksType.body(
              15,
              20,
              weight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
