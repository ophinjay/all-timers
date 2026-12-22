/// One stretch of time on a timer. No end time means the timer is running.
class TimerSession {
  const TimerSession({
    required this.id,
    required this.timerId,
    required this.startedAt,
    this.endedAt,
  });

  factory TimerSession.fromJson(Map<String, dynamic> json) => TimerSession(
    id: json['id'] as String,
    timerId: json['timer_id'] as String,
    startedAt: DateTime.parse(json['started_at'] as String).toLocal(),
    endedAt: json['ended_at'] == null
        ? null
        : DateTime.parse(json['ended_at'] as String).toLocal(),
  );

  final String id;
  final String timerId;
  final DateTime startedAt;
  final DateTime? endedAt;

  bool get isRunning => endedAt == null;

  /// Never negative, even if this device's clock is behind the server's.
  Duration lengthAt(DateTime now) {
    final length = (endedAt ?? now).difference(startedAt);
    return length.isNegative ? Duration.zero : length;
  }
}

class WorkTimer {
  const WorkTimer({
    required this.id,
    required this.name,
    required this.colorHex,
    required this.sessions,
    this.endsAt,
    this.createdAt,
    this.projectId,
  });

  /// The same timer, with the times of the task it's on.
  WorkTimer withTask({DateTime? startedAt, DateTime? endsAt}) => WorkTimer(
    id: id,
    name: name,
    colorHex: colorHex,
    endsAt: endsAt,
    createdAt: startedAt,
    projectId: projectId,
    sessions: sessions,
  );

  WorkTimer withSessions(List<TimerSession> sessions) => WorkTimer(
    id: id,
    name: name,
    colorHex: colorHex,
    endsAt: endsAt,
    createdAt: createdAt,
    projectId: projectId,
    sessions: sessions,
  );

  final String id;
  final String name;
  final String colorHex;

  /// When this expires, or null if it never does. It can still be started and
  /// paused as usual after that.
  final DateTime? endsAt;

  /// When the time until [endsAt] began. For a project's timer, that's when its
  /// task was started.
  final DateTime? createdAt;

  bool isExpiredAt(DateTime now) => endsAt != null && !now.isBefore(endsAt!);

  /// When 90% of the time until [endsAt] has passed, which is when the user is
  /// told that it's ending soon.
  DateTime? get endingSoonAt {
    final (start, end) = (createdAt, endsAt);
    if (start == null || end == null || !end.isAfter(start)) return null;
    return start.add(end.difference(start) * 0.9);
  }

  /// Set if this is a project's timer, rather than a timer of its own.
  final String? projectId;

  /// Every session, including the running one if there is one.
  final List<TimerSession> sessions;

  TimerSession? get runningSession {
    for (final session in sessions) {
      if (session.isRunning) return session;
    }
    return null;
  }

  bool get isRunning => runningSession != null;

  /// Sessions that have ended, newest first.
  List<TimerSession> get loggedSessions =>
      sessions.where((session) => !session.isRunning).toList()
        ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

  /// Time from finished sessions, leaving out any running one.
  Duration get loggedTotal => sessions
      .where((session) => !session.isRunning)
      .fold(
        Duration.zero,
        (total, session) =>
            total + session.endedAt!.difference(session.startedAt),
      );

  Duration totalAt(DateTime now) => sessions.fold(
    Duration.zero,
    (total, session) => total + session.lengthAt(now),
  );

  /// The part of [totalAt] that came after the timer expired.
  Duration afterExpiryAt(DateTime now) {
    final expiry = endsAt;
    if (expiry == null) return Duration.zero;
    return sessions.fold(Duration.zero, (total, session) {
      final length = session.lengthAt(now);
      final after = (session.endedAt ?? now).difference(expiry);
      if (after.isNegative) return total;
      return total + (after < length ? after : length);
    });
  }

  /// The part of [totalAt] that came before the timer expired.
  Duration beforeExpiryAt(DateTime now) => totalAt(now) - afterExpiryAt(now);

  Duration currentAt(DateTime now) =>
      runningSession?.lengthAt(now) ?? Duration.zero;
}

/// Whether work was done with this app, or tracked elsewhere before the
/// project was added. Stored as `REGULAR` or `EARLIER`.
enum TaskKind {
  regular('REGULAR'),
  earlier('EARLIER');

  const TaskKind(this.value);

  final String value;

  static TaskKind fromValue(String? value) =>
      values.firstWhere((kind) => kind.value == value, orElse: () => regular);
}

/// The note on work that was done earlier, which can be changed.
const earlierWorkNote = 'Work done earlier that was tracked elsewhere';

/// A finished piece of work in a project, and what it earned.
class CompletedTask {
  const CompletedTask({
    required this.id,
    required this.note,
    required this.minutes,
    required this.hourlyRateCents,
    required this.amountCents,
    required this.completedAt,
    this.kind = TaskKind.regular,
  });

  final String id;
  final TaskKind kind;

  /// What was worked on, or empty.
  final String note;
  final int minutes;
  final int hourlyRateCents;
  final int amountCents;
  final DateTime completedAt;
}

/// Work done before a project was added here, saved as its first task.
class EarlierWork {
  const EarlierWork({required this.minutes, required this.amountCents})
    : assert(minutes > 0);

  final int minutes;
  final int amountCents;

  /// What it came to an hour.
  int get hourlyRateCents => (amountCents * 60 / minutes).round();
}

/// How a task's time is counted: all the timer's sessions, rounded up to the
/// minute. The server's `complete_task` has the final say on what's saved.
int billableMinutes(Duration worked) => (worked.inMilliseconds / 60000).ceil();

int earnedCents(int minutes, int hourlyRateCents) =>
    (minutes * hourlyRateCents / 60).round();

/// Paid work. A project never expires, but its tasks can.
class Project {
  const Project({
    required this.id,
    required this.name,
    required this.colorHex,
    required this.hourlyRateCents,
    this.taskMinutes,
    this.timer,
    this.runningTaskId,
    this.completedTasks = const [],
  });

  final String id;
  final String name;
  final String colorHex;
  final int hourlyRateCents;

  /// How long each task is meant to take, or null for no limit.
  final int? taskMinutes;

  /// The project's one timer, used for each task in turn. Only null until it has
  /// been joined up in [TimerData.from].
  final WorkTimer? timer;

  /// The task that has the timer, if there is one. It stays running while the
  /// timer is paused.
  final String? runningTaskId;

  /// Newest first.
  final List<CompletedTask> completedTasks;

  /// The timer, if it's on a task.
  WorkTimer? get taskTimer => runningTaskId == null ? null : timer;

  /// What the current task has earned so far, worked out as it will be when
  /// it's completed. Zero with no task.
  int taskEarnedCentsAt(DateTime now) => earnedCents(
    billableMinutes(taskTimer?.totalAt(now) ?? Duration.zero),
    hourlyRateCents,
  );

  Project withTimer(WorkTimer? timer) =>
      _copy(timer, runningTaskId, completedTasks);

  Project withRunningTask(String? taskId) =>
      _copy(timer, taskId, completedTasks);

  Project withCompletedTasks(List<CompletedTask> tasks) =>
      _copy(timer, runningTaskId, tasks);

  Project _copy(
    WorkTimer? timer,
    String? runningTaskId,
    List<CompletedTask> completedTasks,
  ) => Project(
    id: id,
    name: name,
    colorHex: colorHex,
    hourlyRateCents: hourlyRateCents,
    taskMinutes: taskMinutes,
    timer: timer,
    runningTaskId: runningTaskId,
    completedTasks: completedTasks,
  );

  /// The minutes worked on tasks completed in the same month as [month].
  int minutesIn(DateTime month) => completedTasks
      .where(
        (task) =>
            task.completedAt.year == month.year &&
            task.completedAt.month == month.month,
      )
      .fold(0, (total, task) => total + task.minutes);

  /// The total for tasks completed in the same month as [month].
  int earnedCentsIn(DateTime month) => completedTasks
      .where(
        (task) =>
            task.completedAt.year == month.year &&
            task.completedAt.month == month.month,
      )
      .fold(0, (total, task) => total + task.amountCents);
}

/// Everything the signed-in user has.
class TimerData {
  const TimerData({this.timers = const [], this.projects = const []});

  /// Joins projects to their timers. Those are named as tasks, so that it's clear
  /// what has expired wherever they appear.
  factory TimerData.from({
    required List<WorkTimer> timers,
    required List<Project> projects,
  }) {
    final byProject = {for (final timer in timers) ?timer.projectId: timer};
    return TimerData(
      timers: [
        for (final timer in timers)
          if (timer.projectId == null) timer,
      ],
      projects: [
        for (final project in projects)
          project.withTimer(switch (byProject[project.id]) {
            null => null,
            final timer => WorkTimer(
              id: timer.id,
              name: '${project.name} task',
              colorHex: timer.colorHex,
              sessions: timer.sessions,
              endsAt: timer.endsAt,
              createdAt: timer.createdAt,
              projectId: project.id,
            ),
          }),
      ],
    );
  }

  /// Timers of their own, newest first.
  final List<WorkTimer> timers;

  /// Newest first.
  final List<Project> projects;

  /// Project timers that are on a task, then the other timers. For places that
  /// show both together.
  List<WorkTimer> get activeTimers => [
    for (final project in projects) ?project.taskTimer,
    ...timers,
  ];
}
