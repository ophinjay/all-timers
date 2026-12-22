import 'dart:async';

import '../data/models.dart';
import '../data/timer_repository.dart';
import '../theme.dart';

/// In-memory timers, for tests and for previewing the design without an
/// account. Never used by the real app.
class FakeTimerRepository implements TimerRepository {
  FakeTimerRepository({
    List<WorkTimer>? timers,
    List<Project>? projects,
    DateTime Function()? clock,
  }) : _timers = timers ?? [],
       _projects = projects ?? [],
       _clock = clock ?? DateTime.now {
    for (final project in _projects) {
      if (!_timers.any((timer) => timer.projectId == project.id)) {
        _timers.add(_timerFor(project));
      }
    }
  }

  /// The sample timers from the design canvas, and some projects if wanted.
  factory FakeTimerRepository.sample({
    DateTime? now,
    bool withProjects = false,
  }) {
    final at = now ?? DateTime.now();
    DateTime ago(int minutes) => at.subtract(Duration(minutes: minutes));
    TimerSession session(String id, String timer, int from, [int? to]) =>
        TimerSession(
          id: id,
          timerId: timer,
          startedAt: ago(from),
          endedAt: to == null ? null : ago(to),
        );
    final colors = BlocksColors.timerColors;
    CompletedTask task(
      String id,
      String note,
      int daysAgo,
      int minutes,
      int rate,
    ) => CompletedTask(
      id: id,
      note: note,
      minutes: minutes,
      hourlyRateCents: rate,
      amountCents: earnedCents(minutes, rate),
      completedAt: ago(daysAgo * 1440 + 60),
    );
    return FakeTimerRepository(
      projects: [
        if (withProjects) ...[
          Project(
            id: 'shop',
            name: 'Online shop',
            colorHex: colors[1].hex,
            hourlyRateCents: 6000,
            taskMinutes: 180,
            completedTasks: [
              task('k4', 'Checkout page', 0, 95, 6000),
              task('k3', '', 2, 180, 6000),
              task('k2', 'Product photos and descriptions', 20, 244, 5500),
              task('k1', 'Setup', 24, 61, 5500),
            ],
          ),
          Project(
            id: 'logo',
            name: 'Logo design',
            colorHex: colors[3].hex,
            hourlyRateCents: 7250,
            runningTaskId: 'logo-task',
            taskMinutes: 30,
          ),
        ],
      ],
      timers: [
        if (withProjects)
          WorkTimer(
            id: 'logo-timer',
            name: 'Logo design',
            colorHex: colors[3].hex,
            projectId: 'logo',
            createdAt: ago(47),
            endsAt: ago(17),
            sessions: [session('l1', 'logo-timer', 47)],
          ),
        WorkTimer(
          id: 'client',
          name: 'Client website',
          colorHex: colors[0].hex,
          createdAt: ago(1570),
          endsAt: ago(-180),
          sessions: [
            session('c3', 'client', 47),
            session('c2', 'client', 310, 235),
            session('c1', 'client', 1560, 1410),
          ],
        ),
        WorkTimer(
          id: 'deep',
          name: 'Deep work',
          colorHex: colors[1].hex,
          sessions: [
            session('d2', 'deep', 120, 85),
            session('d1', 'deep', 220, 175),
          ],
        ),
        WorkTimer(
          id: 'admin',
          name: 'Admin and email',
          colorHex: colors[2].hex,
          createdAt: ago(400),
          endsAt: ago(5),
          sessions: [
            session('a2', 'admin', 12),
            session('a1', 'admin', 360, 330),
          ],
        ),
        WorkTimer(
          id: 'flutter',
          name: 'Learning Flutter',
          colorHex: colors[3].hex,
          sessions: [session('f1', 'flutter', 1680, 1620)],
        ),
      ],
    );
  }

  /// Includes each project's timer.
  final List<WorkTimer> _timers;
  final List<Project> _projects;
  final DateTime Function() _clock;
  final _changes = StreamController<void>.broadcast();
  int _nextId = 0;

  /// Makes every later request fail, to test error handling.
  bool failRequests = false;

  /// Makes only starting a timer fail.
  bool failStarts = false;

  static WorkTimer _timerFor(Project project) => WorkTimer(
    id: 'timer-${project.id}',
    name: project.name,
    colorHex: project.colorHex,
    projectId: project.id,
    sessions: const [],
  );

  void _check() {
    if (failRequests) throw StateError('Request failed');
  }

  void _replace(String id, List<TimerSession> sessions) {
    final index = _timers.indexWhere((timer) => timer.id == id);
    _timers[index] = _timers[index].withSessions(sessions);
  }

  /// Simulates a change made on another device.
  void notifyRemoteChange() => _changes.add(null);

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<TimerData> fetch() async {
    _check();
    return TimerData.from(timers: _timers, projects: _projects);
  }

  @override
  Future<String> createTimer({
    required String name,
    required String colorHex,
    DateTime? endsAt,
    Duration? workedBefore,
  }) async {
    _check();
    final id = 'new-${_nextId++}';
    final created = _clock();
    _timers.insert(
      0,
      WorkTimer(
        id: id,
        name: name,
        colorHex: colorHex,
        endsAt: endsAt,
        createdAt: created,
        sessions: [
          if (workedBefore != null)
            TimerSession(
              id: 'session-${_nextId++}',
              timerId: id,
              startedAt: created.subtract(workedBefore),
              endedAt: created,
            ),
        ],
      ),
    );
    return id;
  }

  @override
  Future<void> startTimer(String timerId) async {
    _check();
    if (failStarts) throw StateError('Start failed');
    final timer = _timers.firstWhere((timer) => timer.id == timerId);
    if (timer.isRunning) return;
    _replace(timerId, [
      TimerSession(
        id: 'session-${_nextId++}',
        timerId: timerId,
        startedAt: _clock(),
      ),
      ...timer.sessions,
    ]);
  }

  @override
  Future<void> pauseTimer(String timerId) async {
    _check();
    final timer = _timers.firstWhere((timer) => timer.id == timerId);
    _replace(timerId, [
      for (final session in timer.sessions)
        session.isRunning
            ? TimerSession(
                id: session.id,
                timerId: timerId,
                startedAt: session.startedAt,
                endedAt: _clock(),
              )
            : session,
    ]);
  }

  @override
  Future<void> resetTimers(Set<String> timerIds) async {
    _check();
    for (final id in timerIds) {
      if (_timers.any((timer) => timer.id == id)) _replace(id, const []);
    }
  }

  @override
  Future<void> deleteSession(String sessionId) async {
    _check();
    for (final timer in List.of(_timers)) {
      if (timer.sessions.any((session) => session.id == sessionId)) {
        _replace(timer.id, [
          for (final session in timer.sessions)
            if (session.id != sessionId) session,
        ]);
      }
    }
  }

  @override
  Future<void> updateSession(
    String sessionId, {
    required DateTime startedAt,
    required DateTime endedAt,
  }) async {
    _check();
    for (final timer in List.of(_timers)) {
      if (timer.sessions.any((session) => session.id == sessionId)) {
        _replace(timer.id, [
          for (final session in timer.sessions)
            if (session.id == sessionId)
              TimerSession(
                id: session.id,
                timerId: session.timerId,
                startedAt: startedAt,
                endedAt: endedAt,
              )
            else
              session,
        ]);
      }
    }
  }

  @override
  Future<void> deleteTimers(Set<String> timerIds) async {
    _check();
    _timers.removeWhere((timer) => timerIds.contains(timer.id));
  }

  @override
  Future<void> createProject({
    required String name,
    required String colorHex,
    required int hourlyRateCents,
    int? taskMinutes,
    EarlierWork? earlierWork,
  }) async {
    _check();
    final project = Project(
      id: 'project-${_nextId++}',
      name: name,
      colorHex: colorHex,
      hourlyRateCents: hourlyRateCents,
      taskMinutes: taskMinutes,
      completedTasks: [
        if (earlierWork != null)
          CompletedTask(
            id: 'task-${_nextId++}',
            kind: TaskKind.earlier,
            note: earlierWorkNote,
            minutes: earlierWork.minutes,
            hourlyRateCents: earlierWork.hourlyRateCents,
            amountCents: earlierWork.amountCents,
            completedAt: _clock(),
          ),
      ],
    );
    _projects.insert(0, project);
    _timers.add(_timerFor(project));
  }

  @override
  Future<void> deleteProject(String projectId) async {
    _check();
    _projects.removeWhere((project) => project.id == projectId);
    _timers.removeWhere((timer) => timer.projectId == projectId);
  }

  WorkTimer _timerOf(Project project) =>
      _timers.firstWhere((timer) => timer.projectId == project.id);

  @override
  Future<void> startTask(String projectId) async {
    _check();
    final index = _projects.indexWhere((project) => project.id == projectId);
    final project = _projects[index];
    if (project.runningTaskId != null) throw const TaskAlreadyRunning();
    _projects[index] = project.withRunningTask('task-${_nextId++}');
    final timer = _timerOf(project);
    final now = _clock();
    _timers[_timers.indexOf(timer)] = timer.withTask(
      startedAt: now,
      endsAt: switch (project.taskMinutes) {
        null => null,
        final minutes => now.add(Duration(minutes: minutes)),
      },
    );
    await startTimer(timer.id);
  }

  /// Takes the timer off a task and resets it. Returns where its project is and
  /// how long it ran, or null if the task isn't running.
  (int, Duration)? _releaseTimer(String taskId) {
    final index = _projects.indexWhere((item) => item.runningTaskId == taskId);
    if (index < 0) return null;
    final timer = _timerOf(_projects[index]);
    _projects[index] = _projects[index].withRunningTask(null);
    _timers[_timers.indexOf(timer)] = timer.withTask().withSessions(const []);
    return (index, timer.totalAt(_clock()));
  }

  @override
  Future<void> completeTask(String taskId, {required String note}) async {
    _check();
    final released = _releaseTimer(taskId);
    if (released == null) {
      final isCompleted = _projects.any(
        (project) => project.completedTasks.any((task) => task.id == taskId),
      );
      if (isCompleted) return;
      throw StateError('Task not found');
    }
    final (index, worked) = released;
    final project = _projects[index];
    final minutes = billableMinutes(worked);
    _projects[index] = project.withCompletedTasks([
      CompletedTask(
        id: taskId,
        note: note,
        minutes: minutes,
        hourlyRateCents: project.hourlyRateCents,
        amountCents: earnedCents(minutes, project.hourlyRateCents),
        completedAt: _clock(),
      ),
      ...project.completedTasks,
    ]);
  }

  @override
  Future<void> discardTask(String taskId) async {
    _check();
    _releaseTimer(taskId);
  }

  @override
  Future<void> deleteCompletedTask(String taskId) async {
    _check();
    for (final (index, project) in _projects.indexed) {
      _projects[index] = project.withCompletedTasks([
        for (final task in project.completedTasks)
          if (task.id != taskId) task,
      ]);
    }
  }

  @override
  Future<void> updateCompletedTask(
    String taskId, {
    required String note,
    required int minutes,
    required int amountCents,
  }) async {
    _check();
    for (final (index, project) in _projects.indexed) {
      _projects[index] = project.withCompletedTasks([
        for (final task in project.completedTasks)
          if (task.id == taskId)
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
            task,
      ]);
    }
  }

  @override
  Future<void> dispose() => _changes.close();
}
