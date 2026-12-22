import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'models.dart';
import 'timer_repository.dart';

/// Holds the signed-in user's timers and projects, and ticks while anything is
/// running.
class TimerStore extends ChangeNotifier {
  TimerStore(this._repository, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    _changes = _repository.changes.listen((_) {
      _reloadSoon?.cancel();
      _reloadSoon = Timer(const Duration(milliseconds: 150), load);
    });
    _lastTick = now;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final previous = _lastTick;
      final now = _lastTick = this.now;
      // Paused timers expire too, so that has to show even if nothing's running.
      if (activeTimers.any(
        (timer) =>
            timer.isRunning ||
            timer.isExpiredAt(now) != timer.isExpiredAt(previous),
      )) {
        notifyListeners();
      }
    });
  }

  final TimerRepository _repository;
  final DateTime Function() _clock;
  late final StreamSubscription<void> _changes;
  late final Timer _ticker;
  late DateTime _lastTick;
  Timer? _reloadSoon;
  int _latestLoad = 0;
  bool _disposed = false;

  TimerData _data = const TimerData();

  /// Timers of their own. Projects have theirs in [projects].
  List<WorkTimer> get timers => _data.timers;
  List<Project> get projects => _data.projects;
  List<WorkTimer> get activeTimers => _data.activeTimers;
  bool get isEmpty => timers.isEmpty && projects.isEmpty;
  bool isLoading = true;
  bool loadFailed = false;
  final Set<String> _busy = {};

  DateTime get now => _clock();

  /// Whether a request for this timer or project is under way.
  bool isBusy(String id) => _busy.contains(id);

  WorkTimer? timerById(String id) {
    for (final timer in activeTimers) {
      if (timer.id == id) return timer;
    }
    return null;
  }

  Project? projectById(String id) {
    for (final project in projects) {
      if (project.id == id) return project;
    }
    return null;
  }

  /// The project with this id, or whose timer has it. Null for other timers.
  String? projectIdFor(String id) {
    for (final project in projects) {
      if (project.id == id || project.timer?.id == id) return project.id;
    }
    return null;
  }

  static String _runningCount(Iterable<WorkTimer> timers) =>
      '${timers.where((timer) => timer.isRunning).length} running';

  /// For the menu bar panel, which shows projects being worked on too.
  String get summary {
    final all = activeTimers;
    final noun = all.length == 1 ? 'timer' : 'timers';
    return '${_runningCount(all)} · ${all.length} $noun';
  }

  /// For the home page. Only mentions the server when it can't be reached, as
  /// the lists may then be out of date.
  String get timersStatus => _status(timers);
  String get projectsStatus =>
      _status([for (final project in projects) ?project.taskTimer]);

  String _status(List<WorkTimer> timers) => loadFailed
      ? "${_runningCount(timers)} · Can't reach server"
      : _runningCount(timers);

  Future<void> load() async {
    // Only the newest request may update the list, however they finish.
    final thisLoad = ++_latestLoad;
    try {
      final loaded = await _repository.fetch();
      if (_disposed || thisLoad != _latestLoad) return;
      _data = loaded;
      loadFailed = false;
    } catch (_) {
      if (_disposed || thisLoad != _latestLoad) return;
      loadFailed = true;
    }
    isLoading = false;
    notifyListeners();
  }

  /// Starts or pauses a timer. Throws if the server can't be reached.
  Future<void> toggle(WorkTimer timer) async {
    if (!_busy.add(timer.id)) return;
    notifyListeners();
    try {
      if (timer.isRunning) {
        await _repository.pauseTimer(timer.id);
      } else {
        await _repository.startTimer(timer.id);
      }
      await load();
    } finally {
      _busy.remove(timer.id);
      if (!_disposed) notifyListeners();
    }
  }

  /// Pauses these timers and deletes all of their sessions, taking them back to
  /// zero. Throws if the server can't be reached, as do all of the below.
  Future<void> reset(Set<String> timerIds) => _change(
    timerIds,
    () => _repository.resetTimers(timerIds),
    () => _replaceTimers(
      (timer) =>
          timerIds.contains(timer.id) ? timer.withSessions(const []) : timer,
    ),
  );

  /// Deletes these timers and their sessions.
  Future<void> delete(Set<String> timerIds) => _change(
    timerIds,
    () => _repository.deleteTimers(timerIds),
    () => _replaceTimers((timer) => timerIds.contains(timer.id) ? null : timer),
  );

  /// Deletes one finished session. Throws if the server can't be reached.
  Future<void> deleteSession(WorkTimer timer, TimerSession session) =>
      _changeSessions(
        timer,
        session,
        () => _repository.deleteSession(session.id),
        (sessions) => [
          for (final other in sessions)
            if (other.id != session.id) other,
        ],
      );

  /// Moves a finished session to this start and end.
  Future<void> updateSession(
    WorkTimer timer,
    TimerSession session, {
    required DateTime startedAt,
    required DateTime endedAt,
  }) => _changeSessions(
    timer,
    session,
    () => _repository.updateSession(
      session.id,
      startedAt: startedAt,
      endedAt: endedAt,
    ),
    (sessions) => [
      for (final other in sessions)
        if (other.id == session.id)
          TimerSession(
            id: other.id,
            timerId: other.timerId,
            startedAt: startedAt,
            endedAt: endedAt,
          )
        else
          other,
    ],
  );

  /// Makes a request about one session, then shows the timer's new sessions
  /// straight away, including on its project if it's a task's.
  Future<void> _changeSessions(
    WorkTimer timer,
    TimerSession session,
    Future<void> Function() request,
    List<TimerSession> Function(List<TimerSession>) change,
  ) => _change({session.id}, request, () {
    _replaceTimers(
      (other) => other.id == timer.id
          ? other.withSessions(change(other.sessions))
          : other,
    );
    final projectId = timer.projectId;
    if (projectId != null) {
      _replaceProject(
        projectId,
        (project) => project.withTimer(
          project.timer?.withSessions(change(project.timer!.sessions)),
        ),
      );
    }
  });

  /// Changes a completed task's note and time. What it earned follows, at the
  /// rate it was done at.
  Future<void> updateCompletedTask(
    Project project,
    CompletedTask task, {
    required String note,
    required int minutes,
  }) {
    final amountCents = earnedCents(minutes, task.hourlyRateCents);
    return _change(
      {task.id},
      () => _repository.updateCompletedTask(
        task.id,
        note: note,
        minutes: minutes,
        amountCents: amountCents,
      ),
      () => _replaceProject(
        project.id,
        (project) => project.withCompletedTasks([
          for (final other in project.completedTasks)
            if (other.id == task.id)
              CompletedTask(
                id: task.id,
                kind: task.kind,
                note: note,
                minutes: minutes,
                hourlyRateCents: task.hourlyRateCents,
                amountCents: amountCents,
                completedAt: task.completedAt,
              )
            else
              other,
        ]),
      ),
    );
  }

  Future<void> createProject({
    required String name,
    required int hourlyRateCents,
    int? taskMinutes,
    EarlierWork? earlierWork,
  }) async {
    final colors = BlocksColors.timerColors;
    await _repository.createProject(
      name: name.trim(),
      colorHex: colors[projects.length % colors.length].hex,
      hourlyRateCents: hourlyRateCents,
      taskMinutes: taskMinutes,
      earlierWork: earlierWork,
    );
    await load();
  }

  /// Deletes a project with its timer and tasks.
  Future<void> deleteProject(Project project) => _change(
    {project.id},
    () => _repository.deleteProject(project.id),
    () => _replaceProject(project.id, (_) => null),
  );

  /// Deletes these projects, one after the other. If one fails, the rest are
  /// left, and the list is reloaded so that it shows what's gone.
  Future<void> deleteProjects(Set<String> projectIds) => _change(
    projectIds,
    () async {
      try {
        for (final id in projectIds) {
          await _repository.deleteProject(id);
        }
      } catch (_) {
        if (!_disposed) await load();
        rethrow;
      }
    },
    () {
      for (final id in projectIds) {
        _replaceProject(id, (_) => null);
      }
    },
  );

  /// Starts a new task. Throws [TaskAlreadyRunning] if there's one already.
  Future<void> startTask(Project project) async {
    if (isBusy(project.id)) return;
    try {
      await _change({project.id}, () => _repository.startTask(project.id));
    } on TaskAlreadyRunning {
      // This device didn't know about it, so show it.
      await load();
      rethrow;
    }
  }

  /// Stops the running task and saves what it earned.
  Future<void> completeTask(Project project, {String note = ''}) => _finishTask(
    project,
    // What it earned comes with the reload, as the server works that out.
    (taskId) => _repository.completeTask(taskId, note: note.trim()),
  );

  /// Deletes the running task, without earning anything.
  Future<void> discardTask(Project project) =>
      _finishTask(project, _repository.discardTask);

  Future<void> _finishTask(
    Project project,
    Future<void> Function(String taskId) request,
  ) async {
    final taskId = project.runningTaskId;
    if (taskId == null) return;
    await _change(
      {project.id, ?project.timer?.id},
      () => request(taskId),
      () => _replaceProject(
        project.id,
        // By now it could be on another task, from another device.
        (project) => project.runningTaskId != taskId
            ? project
            : project
                  .withRunningTask(null)
                  .withTimer(project.timer?.withSessions(const [])),
      ),
    );
  }

  Future<void> deleteCompletedTask(Project project, CompletedTask task) =>
      _change(
        {task.id},
        () => _repository.deleteCompletedTask(task.id),
        () => _replaceProject(
          project.id,
          (project) => project.withCompletedTasks([
            for (final other in project.completedTasks)
              if (other.id != task.id) other,
          ]),
        ),
      );

  void _replaceTimers(WorkTimer? Function(WorkTimer) replace) =>
      _data = TimerData(
        timers: [for (final timer in timers) ?replace(timer)],
        projects: projects,
      );

  void _replaceProject(String id, Project? Function(Project) replace) =>
      _data = TimerData(
        timers: timers,
        projects: [
          for (final project in projects)
            if (project.id != id) project else ?replace(project),
        ],
      );

  /// Makes a request, showing [ids] as busy meanwhile.
  Future<void> _change(
    Set<String> ids,
    Future<void> Function() request, [
    void Function()? apply,
  ]) async {
    // Leaves alone any that another request will finish with.
    final marked = ids.difference(_busy);
    _busy.addAll(marked);
    notifyListeners();
    try {
      await request();
      if (_disposed) return;
      // Shown straight away, so it's right even if the reload fails.
      apply?.call();
      await load();
    } finally {
      _busy.removeAll(marked);
      if (!_disposed) notifyListeners();
    }
  }

  /// Creates a timer, using the next colour in the palette, and starts it if
  /// [start] is set. Throws if it couldn't be created. Returns false if it was
  /// created but couldn't be started, so that nobody creates it twice.
  Future<bool> create(
    String name, {
    DateTime? endsAt,
    bool start = false,
    Duration? workedBefore,
  }) async {
    final colors = BlocksColors.timerColors;
    final id = await _repository.createTimer(
      name: name.trim(),
      colorHex: colors[timers.length % colors.length].hex,
      endsAt: endsAt,
      workedBefore: workedBefore,
    );
    var asWanted = true;
    if (start) {
      try {
        await _repository.startTimer(id);
      } catch (_) {
        asWanted = false;
      }
    }
    await load();
    return asWanted;
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker.cancel();
    _reloadSoon?.cancel();
    _changes.cancel();
    unawaited(_repository.dispose());
    super.dispose();
  }
}
