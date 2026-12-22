import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/blocks_widgets.dart';
import '../widgets/selection.dart';

/// A project in the home page's list.
class ProjectTile extends StatelessWidget {
  const ProjectTile({
    super.key,
    required this.project,
    required this.now,
    required this.wide,
    required this.onOpen,
    required this.onLongPress,
    this.isBusy = false,
    this.isSelected,
    this.onToggle,
  });

  final Project project;
  final DateTime now;
  final bool wide;
  final VoidCallback onOpen;
  final VoidCallback onLongPress;
  final bool isBusy;

  /// Null when not selecting.
  final bool? isSelected;

  /// Pauses or resumes the task. Null if there's no button to show.
  final VoidCallback? onToggle;

  /// Has a task, whether it's being worked on or paused. Such a project leads
  /// the list, and its card is about the task rather than the month.
  bool get _hasTask => project.taskTimer != null;

  /// `Task ends Today, 5:00 PM`.
  String? get _taskEndLabel {
    final timer = project.taskTimer;
    final label = timer == null ? null : timerEndLabel(timer, now);
    return label == null
        ? null
        : 'Task ${label[0].toLowerCase()}${label.substring(1)}';
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: BlocksColors.forHex(project.colorHex).bright,
      shape: tileShape(wide ? 30 : 26, isSelected),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        onLongPress: onLongPress,
        child: Padding(
          padding: wide
              ? const EdgeInsets.all(20)
              : const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: _layout(
            mark: switch (isSelected) {
              final selected? => SelectionMark(
                isSelected: selected,
                isBusy: isBusy,
              ),
              // Only a project with a task has something to pause or resume.
              null when _hasTask && onToggle != null => TimerToggleButton(
                isRunning: project.taskTimer!.isRunning,
                isBusy: isBusy,
                timerName: project.name,
                onPressed: onToggle!,
              ),
              null => null,
            },
            children: (details) => [
              NameWithBadge(
                name: project.name,
                isExpired: project.taskTimer?.isExpiredAt(now) ?? false,
                badge: 'Task expired',
                style: BlocksType.display(
                  wide ? 22 : 17,
                  wide ? 28 : 22,
                  weight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  _hasTask
                      ? clock(project.taskTimer!.totalAt(now))
                      : money(project.earnedCentsIn(now)),
                  style: BlocksType.clock(wide ? 44 : 30, wide ? 52 : 36),
                ),
              ),
              Text(
                _hasTask
                    ? '${money(project.taskEarnedCentsAt(now))} earned on this task'
                    : 'earned in ${monthLabel(now, now)}',
                style: BlocksType.body(
                  wide ? 14 : 13,
                  wide ? 20 : 18,
                  weight: FontWeight.w700,
                ),
              ),
              if (wide) const Spacer() else const SizedBox(height: 6),
              details(
                Text(
                  [
                    rateLabel(project.hourlyRateCents),
                    ?_taskEndLabel,
                  ].join('\n'),
                  maxLines: wide ? 2 : 3,
                  overflow: TextOverflow.ellipsis,
                  style: BlocksType.clock(
                    wide ? 14 : 13,
                    wide ? 20 : 18,
                    weight: FontWeight.w500,
                    color: BlocksColors.inkMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The selection mark, or the pause button, goes at the bottom right of a
  /// wide tile, and beside the whole tile on a phone, like a timer's.
  Widget _layout({
    required Widget? mark,
    required List<Widget> Function(Widget Function(Widget) details) children,
  }) {
    // Leaves room for the mark, which doesn't take part in the layout, so that
    // it can't make the tile taller than its grid cell.
    Widget details(Widget text) => wide && mark != null
        ? Padding(padding: const EdgeInsets.only(right: 68), child: text)
        : text;
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children(details),
    );
    if (mark == null) return column;
    if (wide) {
      return Stack(
        fit: StackFit.expand,
        children: [
          column,
          Positioned(right: 0, bottom: 0, child: mark),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: column),
        const SizedBox(width: 8),
        mark,
      ],
    );
  }
}
