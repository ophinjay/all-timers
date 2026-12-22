import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../format.dart';
import '../theme.dart';

/// A project's running task, then the completed ones, grouped by the month they
/// were completed in. This is a sliver.
class TasksList extends StatelessWidget {
  const TasksList({
    super.key,
    required this.project,
    required this.now,
    required this.padding,
    required this.isBusy,
    required this.onDelete,
    this.showTitle = true,
  });

  final Project project;
  final DateTime now;
  final double padding;
  final bool Function(CompletedTask) isBusy;
  final ValueChanged<CompletedTask> onDelete;

  /// False when something else, like a sheet's header, says "Tasks".
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    // Timers are the running task's. Months, with their totals, go above their
    // first completed task.
    final rows = <Object>[?project.taskTimer];
    (DateTime, int)? month;
    var monthRow = 0;
    for (final task in project.completedTasks) {
      final time = task.completedAt;
      if (month == null ||
          month.$1.year != time.year ||
          month.$1.month != time.month) {
        month = (time, 0);
        monthRow = rows.length;
        rows.add(month);
      }
      month = (month.$1, month.$2 + task.amountCents);
      rows[monthRow] = month;
      rows.add(task);
    }

    return SliverPadding(
      padding: EdgeInsets.fromLTRB(
        padding,
        20,
        padding,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      sliver: SliverList.builder(
        itemCount: (rows.isEmpty ? 1 : rows.length) + (showTitle ? 1 : 0),
        itemBuilder: (context, index) {
          if (showTitle && index == 0) {
            return Text(
              'Tasks',
              style: BlocksType.display(20, 26, weight: FontWeight.w700),
            );
          }
          if (rows.isEmpty) {
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Start working to add your first task.',
                style: BlocksType.body(14, 20, color: BlocksColors.textMuted),
              ),
            );
          }
          return switch (rows[index - (showTitle ? 1 : 0)]) {
            final WorkTimer timer => _RunningRow(timer: timer),
            final CompletedTask task => _CompletedRow(
              task: task,
              now: now,
              onDelete: isBusy(task) ? null : () => onDelete(task),
            ),
            (final DateTime time, final int total) => Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      monthLabel(time, now),
                      style: BlocksType.body(14, 20, weight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    money(total),
                    style: BlocksType.clock(14, 20, weight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            _ => const SizedBox.shrink(),
          };
        },
      ),
    );
  }
}

class _RunningRow extends StatelessWidget {
  const _RunningRow({required this.timer});

  final WorkTimer timer;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: BlocksColors.track)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Current task',
              style: BlocksType.body(15, 20, weight: FontWeight.w600),
            ),
          ),
          Text(
            timer.isRunning ? 'Running' : 'Running (paused)',
            style: BlocksType.body(14, 20, weight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _CompletedRow extends StatelessWidget {
  const _CompletedRow({
    required this.task,
    required this.now,
    required this.onDelete,
  });

  final CompletedTask task;
  final DateTime now;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final day = dayLabel(task.completedAt, now);
    final work =
        '${taskMinutesLabel(task.minutes)} at ${rateLabel(task.hourlyRateCents)}';
    final hasNote = task.note.isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: BlocksColors.track)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasNote ? task.note : day,
                  style: BlocksType.body(15, 20, weight: FontWeight.w600),
                ),
                Text(
                  hasNote ? '$day · $work' : work,
                  style: BlocksType.body(13, 18, color: BlocksColors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(money(task.amountCents), style: BlocksType.clock(15, 20)),
          IconButton(
            onPressed: onDelete,
            tooltip: 'Delete task',
            icon: const Icon(
              Icons.delete_outline_rounded,
              size: 20,
              color: BlocksColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
