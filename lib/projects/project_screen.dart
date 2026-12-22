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
import 'complete_task_dialog.dart';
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

class _ProjectScreenState extends State<ProjectScreen> {
  TimerStore get _store => widget.store;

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

  Widget _topBar(Project project, {required bool isBusy}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Row(
        children: [
          const BackButton(color: BlocksColors.ink),
          Expanded(
            child: Text(
              project.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BlocksType.display(21, 26, weight: FontWeight.w700),
            ),
          ),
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
          ),
        ],
      ),
    );
  }

  Widget _summary(Project project, DateTime now) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          money(project.earnedCentsIn(now)),
          style: BlocksType.clock(60, 68, spacing: -2),
        ),
      ),
      Text(
        'earned in ${monthLabel(now, now)}',
        style: BlocksType.body(16, 24, weight: FontWeight.w700),
      ),
      const SizedBox(height: 2),
      Text(
        [
          rateLabel(project.hourlyRateCents),
          if (project.taskMinutes case final minutes?)
            '${durationLabel(minutes)} per task',
        ].join(' · '),
        style: BlocksType.body(15, 22, color: BlocksColors.inkMuted),
      ),
    ],
  );

  Widget _work(Project project, DateTime now, {required bool isBusy}) {
    final timer = project.taskTimer;
    if (timer == null) {
      return SizedBox(
        width: double.infinity,
        child: PillButton(
          label: 'Start working',
          icon: Icons.play_arrow_rounded,
          height: 64,
          isLoading: isBusy,
          onPressed: () => _start(project),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: BlocksColors.surface.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              clock(timer.totalAt(now)),
              style: BlocksType.clock(48, 56, spacing: -1),
            ),
          ),
          Text(
            timer.isRunning
                ? 'This session ${clock(timer.currentAt(now))}'
                : 'Paused',
            textAlign: TextAlign.center,
            style: BlocksType.clock(
              15,
              22,
              weight: FontWeight.w600,
              color: BlocksColors.inkMuted,
            ),
          ),
          if (timerEndLabel(timer, now) case final label?)
            Text(
              label,
              textAlign: TextAlign.center,
              style: BlocksType.body(15, 22, weight: FontWeight.w700),
            ),
          if (timer.isExpiredAt(now)) ...[
            const SizedBox(height: 12),
            Center(
              child: ExpirySplit(timer: timer, now: now),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedPillButton(
                  label: timer.isRunning ? 'Pause' : 'Resume',
                  onPressed: isBusy
                      ? null
                      : () => toggleTimer(context, _store, timer),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PillButton(
                  label: 'Complete',
                  onPressed: isBusy ? null : () => _complete(project, timer),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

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
        final summary = _summary(project, now);
        final work = _work(project, now, isBusy: isBusy);
        TasksList tasks(double padding) => TasksList(
          project: project,
          now: now,
          padding: padding,
          isBusy: (task) => _store.isBusy(task.id),
          onDelete: (task) => _deleteTask(project, task),
        );

        return Scaffold(
          backgroundColor: BlocksColors.forHex(project.colorHex).bright,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _topBar(project, isBusy: isBusy),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth >= sideBySideWidth) {
                        return Row(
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
                                child: Align(
                                  alignment: Alignment.topLeft,
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 480,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        summary,
                                        const SizedBox(height: 36),
                                        work,
                                      ],
                                    ),
                                  ),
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
                        );
                      }
                      final padding = constraints.maxWidth >= wideLayoutWidth
                          ? 32.0
                          : 20.0;
                      return CustomScrollView(
                        slivers: [
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              padding,
                              8,
                              padding,
                              20,
                            ),
                            sliver: SliverToBoxAdapter(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  summary,
                                  const SizedBox(height: 16),
                                  work,
                                ],
                              ),
                            ),
                          ),
                          DecoratedSliver(
                            decoration: const BoxDecoration(
                              color: BlocksColors.surface,
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(28),
                              ),
                            ),
                            sliver: tasks(padding),
                          ),
                          // Carries on to the bottom under a short list.
                          const SliverFillRemaining(
                            hasScrollBody: false,
                            child: ColoredBox(color: BlocksColors.surface),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
