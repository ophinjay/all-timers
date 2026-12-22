import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/blocks_widgets.dart';

/// A project in the home page's list.
class ProjectTile extends StatelessWidget {
  const ProjectTile({
    super.key,
    required this.project,
    required this.now,
    required this.wide,
    required this.onOpen,
  });

  final Project project;
  final DateTime now;
  final bool wide;
  final VoidCallback onOpen;

  bool get _isRunning => project.taskTimer?.isRunning ?? false;

  String get _taskLabel {
    final timer = project.taskTimer;
    if (timer == null) return 'No running task';
    return _isRunning ? 'Working' : 'Paused at ${clock(timer.totalAt(now))}';
  }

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
      borderRadius: BorderRadius.circular(wide ? 30 : 26),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: wide
              ? const EdgeInsets.all(20)
              : const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
                  _isRunning
                      ? clock(project.taskTimer!.totalAt(now))
                      : money(project.earnedCentsIn(now)),
                  style: BlocksType.clock(wide ? 44 : 30, wide ? 52 : 36),
                ),
              ),
              Text(
                _isRunning
                    ? 'working now'
                    : 'earned in ${monthLabel(now, now)}',
                style: BlocksType.body(
                  wide ? 14 : 13,
                  wide ? 20 : 18,
                  weight: FontWeight.w700,
                ),
              ),
              if (wide) const Spacer() else const SizedBox(height: 6),
              Text(
                [
                  if (_isRunning)
                    '${rateLabel(project.hourlyRateCents)} · '
                        '${money(project.earnedCentsIn(now))} earned in '
                        '${monthLabel(now, now)}'
                  else
                    '${rateLabel(project.hourlyRateCents)} · $_taskLabel',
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
            ],
          ),
        ),
      ),
    );
  }
}
