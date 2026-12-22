import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/timer_repository.dart';
import '../data/timer_store.dart';
import '../format.dart';
import '../theme.dart';
import '../timers/expiry_split.dart';
import '../timers/timers_screen.dart';
import '../widgets/blocks_widgets.dart';
import '../widgets/dialogs.dart';
import '../widgets/slide_up_sheet.dart';
import 'complete_task_dialog.dart';
import 'edit_task_form.dart';
import 'tasks_list.dart';

enum _MenuAction { discardTask, deleteProject }

/// A project: this month's earnings, the running task, and completed ones.
class ProjectScreen extends StatefulWidget {
  const ProjectScreen({
    super.key,
    required this.store,
    required this.projectId,
  });

  final TimerStore store;
  final String projectId;

  @override
  State<ProjectScreen> createState() => _ProjectScreenState();
}

class _ProjectScreenState extends State<ProjectScreen>
    with SingleTickerProviderStateMixin {
  TimerStore get _store => widget.store;

  /// How far the tasks sheet is open, from 0 to 1.
  late final _sheet = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  /// Kept so that the page still has something to show while it closes.
  Project? _lastProject;

  Future<void> _start(Project project) async {
    final messenger = ScaffoldMessenger.of(context);
    await tryOrTell(context, () async {
      try {
        await _store.startTask(project);
      } on TaskAlreadyRunning {
        messenger.showSnackBar(
          SnackBar(
            content: Text('${project.name} already has a running task.'),
          ),
        );
      }
    }, failure: "Couldn't start working on ${project.name}.");
  }

  void _complete(Project project, WorkTimer timer) => showDialog<void>(
    context: context,
    builder: (_) =>
        CompleteTaskDialog(store: _store, project: project, timer: timer),
  );

  Future<void> _discard(Project project) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Discard this task?',
      message:
          'This deletes the time on it, and it earns nothing. '
          "You can't undo this.",
      action: 'Discard',
    );
    if (!confirmed || !mounted) return;
    await tryOrTell(
      context,
      () => _store.discardTask(project),
      failure: "Couldn't discard the task.",
    );
  }

  Future<void> _delete(Project project) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete ${project.name}?',
      message:
          'This deletes the project with all its tasks and what they earned. '
          "You can't undo this.",
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    // The page closes by itself once the project has gone.
    await tryOrTell(
      context,
      () => _store.deleteProject(project),
      failure: "Couldn't delete ${project.name}.",
    );
  }

  void _editTask(Project project, CompletedTask task) => showForm(
    context,
    EditTaskForm(
      store: _store,
      project: project,
      task: task,
      onDelete: () => _deleteTask(project, task),
    ),
  );

  Future<void> _deleteTask(Project project, CompletedTask task) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete this task?',
      message:
          '${money(task.amountCents)} for ${task.minutes} min will be '
          "taken off ${project.name}. You can't undo this.",
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    await tryOrTell(
      context,
      () => _store.deleteCompletedTask(project, task),
      failure: "Couldn't delete the task.",
    );
  }

  Widget _moreButton(Project project, {required bool isBusy}) =>
      PopupMenuButton<_MenuAction>(
        tooltip: 'More',
        enabled: !isBusy,
        icon: const Icon(Icons.more_vert_rounded),
        iconColor: BlocksColors.ink,
        position: PopupMenuPosition.under,
        color: BlocksColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: BlocksColors.ink, width: 2),
        ),
        onSelected: (action) => switch (action) {
          _MenuAction.discardTask => _discard(project),
          _MenuAction.deleteProject => _delete(project),
        },
        itemBuilder: (_) => [
          if (project.runningTaskId != null)
            PopupMenuItem(
              value: _MenuAction.discardTask,
              child: Text(
                'Discard task',
                style: BlocksType.body(15, 20, weight: FontWeight.w700),
              ),
            ),
          PopupMenuItem(
            value: _MenuAction.deleteProject,
            child: Text(
              'Delete project',
              style: BlocksType.body(15, 20, weight: FontWeight.w700),
            ),
          ),
        ],
      );

  Widget _phoneTopBar(Project project, {required bool isBusy}) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
    child: Row(
      children: [
        const BackButton(color: BlocksColors.ink),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: _titleRow(
              project,
              BlocksType.display(21, 26, weight: FontWeight.w700),
              badgeSize: 13,
              badgeHeight: 18,
            ),
          ),
        ),
        _moreButton(project, isBusy: isBusy),
      ],
    ),
  );

  Widget _desktopTopBar(Project project, {required bool isBusy}) => Padding(
    padding: const EdgeInsets.fromLTRB(32, 12, 16, 0),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        TextButton.icon(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded),
          label: const Text('All projects'),
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: EdgeInsets.zero,
            foregroundColor: BlocksColors.ink,
            textStyle: BlocksType.body(15, 20, weight: FontWeight.w700),
          ),
        ),
        _moreButton(project, isBusy: isBusy),
      ],
    ),
  );

  /// `$60/hour`.
  String _perHour(Project project) {
    final rate = rateLabel(project.hourlyRateCents);
    return '${rate.substring(0, rate.length - 1)}hour';
  }

  /// The rate as a badge beside the title, in a colour that stands out against
  /// the project's.
  Widget _rateBadge(Project project, double size, double height) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
    decoration: BoxDecoration(
      color: BlocksColors.forHex(project.colorHex).accent,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      _perHour(project),
      style: BlocksType.body(
        size,
        height,
        weight: FontWeight.w800,
        color: BlocksColors.surface,
      ),
    ),
  );

  /// The title with the rate badge beside it, centred on the line.
  Widget _titleRow(
    Project project,
    TextStyle style, {
    required double badgeSize,
    required double badgeHeight,
    MainAxisAlignment align = MainAxisAlignment.start,
  }) => Row(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: align,
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Flexible(
        child: Text(
          project.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      ),
      const SizedBox(width: 12),
      // Mixed-case text looks centred a little below its line's middle, so the
      // badge sits lower to share the centre of the letters.
      Transform.translate(
        offset: Offset(0, (style.fontSize ?? 20) * 0.07),
        child: _rateBadge(project, badgeSize, badgeHeight),
      ),
    ],
  );

  /// With no task, the timer shows the month's time, and this its earnings.
  String _monthLine(Project project, DateTime now) =>
      'worked in ${monthLabel(now, now)} · '
      '${money(project.earnedCentsIn(now))} earned';

  /// `$12.00 earned @ $60/hour`.
  String _rateLine(Project project, DateTime now) {
    return '${money(project.taskEarnedCentsAt(now))} earned '
        '@ ${_perHour(project)}';
  }

  /// The task's timer, what it has earned at the hourly rate, then its buttons.
  /// Like a timer's page, it leads with the clock.
  List<Widget> _content(
    Project project,
    DateTime now, {
    required bool isBusy,
    required double clockSize,
    required bool large,
    required bool centred,
  }) {
    final timer = project.taskTimer;
    final textAlign = centred ? TextAlign.center : TextAlign.start;
    final Widget buttons = timer == null
        ? SizedBox(
            width: 240,
            child: PillButton(
              label: 'Start working',
              icon: Icons.play_arrow_rounded,
              height: 72,
              isLoading: isBusy,
              onPressed: () => _start(project),
            ),
          )
        : Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: centred ? WrapAlignment.center : WrapAlignment.start,
            children: [
              SizedBox(
                width: 170,
                child: PillButton(
                  label: timer.isRunning ? 'Pause' : 'Resume',
                  height: 72,
                  onPressed: isBusy
                      ? null
                      : () => toggleTimer(context, _store, timer),
                ),
              ),
              // Not the main button, so it's harder to press by mistake.
              SizedBox(
                width: 170,
                child: OutlinedPillButton(
                  label: 'Complete',
                  height: 72,
                  onPressed: isBusy ? null : () => _complete(project, timer),
                ),
              ),
            ],
          );
    final lineSize = large ? 17.0 : 15.0;
    final lineHeight = large ? 24.0 : 22.0;
    return [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          clock(
            timer?.totalAt(now) ?? Duration(minutes: project.minutesIn(now)),
          ),
          style: BlocksType.clock(
            clockSize,
            clockSize + 8,
            spacing: -clockSize / 25,
          ),
        ),
      ),
      const SizedBox(height: 4),
      Text(
        timer == null ? _monthLine(project, now) : _rateLine(project, now),
        textAlign: textAlign,
        style: BlocksType.clock(
          lineSize,
          lineHeight,
          weight: FontWeight.w600,
          color: BlocksColors.inkMuted,
        ),
      ),
      if (timer != null)
        if (timerEndLabel(timer, now) case final label?)
          Text(
            label,
            textAlign: textAlign,
            style: BlocksType.body(
              lineSize,
              lineHeight,
              weight: FontWeight.w700,
            ),
          ),
      if (timer != null && timer.isExpiredAt(now)) ...[
        const SizedBox(height: 16),
        ExpirySplit(timer: timer, now: now),
      ],
      SizedBox(height: large ? 32 : 28),
      buttons,
    ];
  }

  /// Fills the space above the tasks tab, shrinking in a short window so that
  /// the buttons always stay in view.
  Widget _centred(List<Widget> children) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    child: LayoutBuilder(
      builder: (context, constraints) => Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: constraints.maxWidth,
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final current = _store.projectById(widget.projectId);
        // Deleted, here or on another device.
        if (current == null && !_store.isLoading && !_store.loadFailed) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) closePage(this.context);
          });
        }
        final project = _lastProject = current ?? _lastProject;
        if (project == null) return const Scaffold();

        final now = _store.now;
        final timer = project.taskTimer;
        final isBusy =
            _store.isBusy(project.id) ||
            (timer != null && _store.isBusy(timer.id));
        TasksList tasks(double padding, {bool showTitle = true}) => TasksList(
          project: project,
          now: now,
          padding: padding,
          showTitle: showTitle,
          isBusy: (task) => _store.isBusy(task.id),
          onEdit: (task) => _editTask(project, task),
        );

        return Scaffold(
          backgroundColor: BlocksColors.forHex(project.colorHex).bright,
          body: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              if (width >= sideBySideWidth) {
                return SafeArea(
                  bottom: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _desktopTopBar(project, isBusy: isBusy),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 3,
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(
                                  32,
                                  24,
                                  32,
                                  40,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _titleRow(
                                      project,
                                      BlocksType.display(44, 50),
                                      badgeSize: 16,
                                      badgeHeight: 22,
                                    ),
                                    const SizedBox(height: 56),
                                    ..._content(
                                      project,
                                      now,
                                      isBusy: isBusy,
                                      clockSize: 128,
                                      large: true,
                                      centred: false,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Container(
                                margin: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: BlocksColors.surface,
                                  borderRadius: BorderRadius.circular(32),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: CustomScrollView(slivers: [tasks(28)]),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }
              final desktop = width >= wideLayoutWidth;
              final padding = desktop ? 28.0 : 20.0;
              return SlideUpSheet(
                animation: _sheet,
                closeLabel: 'Close tasks',
                panelBuilder: (context, sheet) => _TasksPanel(
                  project: project,
                  sheet: sheet,
                  padding: padding,
                  list: tasks(padding, showTitle: false),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      desktop
                          ? _desktopTopBar(project, isBusy: isBusy)
                          : _phoneTopBar(project, isBusy: isBusy),
                      Expanded(
                        child: _centred([
                          if (desktop) ...[
                            _titleRow(
                              project,
                              BlocksType.display(40, 46),
                              badgeSize: 16,
                              badgeHeight: 22,
                              align: MainAxisAlignment.center,
                            ),
                            const SizedBox(height: 8),
                          ],
                          ..._content(
                            project,
                            now,
                            isBusy: isBusy,
                            clockSize: desktop ? 128 : 84,
                            large: desktop,
                            centred: true,
                          ),
                        ]),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// The tasks, in the sheet at the bottom of the page.
class _TasksPanel extends StatelessWidget {
  const _TasksPanel({
    required this.project,
    required this.sheet,
    required this.padding,
    required this.list,
  });

  final Project project;
  final SheetControls sheet;
  final double padding;
  final TasksList list;

  @override
  Widget build(BuildContext context) {
    final count = project.completedTasks.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(left: padding, right: padding - 12),
          child: SheetHeader(
            sheet: sheet,
            showLabel: 'Show tasks',
            closeLabel: 'Close tasks',
            heading: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tasks',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BlocksType.display(20, 26, weight: FontWeight.w700),
                ),
                Text(
                  '$count completed',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BlocksType.body(13, 18, color: BlocksColors.textMuted),
                ),
              ],
            ),
          ),
        ),
        if (sheet.isShown)
          Expanded(
            child: ScrollConfiguration(
              // The sheet itself moves instead.
              behavior: ScrollConfiguration.of(context)
                  .copyWith(overscroll: false),
              child: CustomScrollView(
                // Pulling down past the top has to be noticed even when the
                // rows all fit.
                physics: const AlwaysScrollableScrollPhysics(
                  parent: ClampingScrollPhysics(),
                ),
                slivers: [list],
              ),
            ),
          ),
      ],
    );
  }
}
