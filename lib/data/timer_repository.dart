import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

/// A project can only have one running task, which may have been started on
/// another device.
class TaskAlreadyRunning implements Exception {
  const TaskAlreadyRunning();
}

abstract class TimerRepository {
  Future<TimerData> fetch();

  /// Returns the new timer's id. [workedBefore] is added as a session that
  /// ends when the timer is created. If that can't be, no timer is left.
  Future<String> createTimer({
    required String name,
    required String colorHex,
    DateTime? endsAt,
    Duration? workedBefore,
  });
  Future<void> startTimer(String timerId);
  Future<void> pauseTimer(String timerId);

  /// Deletes every session of these timers, including any running one.
  Future<void> resetTimers(Set<String> timerIds);

  /// Deletes these timers and all of their sessions.
  Future<void> deleteTimers(Set<String> timerIds);

  /// Deletes one session, taking its time off the timer.
  Future<void> deleteSession(String sessionId);

  /// Changes when a finished session started and ended.
  Future<void> updateSession(
    String sessionId, {
    required DateTime startedAt,
    required DateTime endedAt,
  });

  /// Creates a project, and its timer, with [earlierWork] as a completed task.
  /// If that can't be saved, no project is left.
  Future<void> createProject({
    required String name,
    required String colorHex,
    required int hourlyRateCents,
    int? taskMinutes,
    EarlierWork? earlierWork,
  });

  /// Deletes a project with its timer and tasks.
  Future<void> deleteProject(String projectId);

  /// Creates a task, gives it the project's timer and starts that. Throws
  /// [TaskAlreadyRunning] if the project has a running task, even a paused one.
  Future<void> startTask(String projectId);

  /// Saves what a task earned, then resets the timer and takes it off the task.
  /// Does nothing if that's been done.
  Future<void> completeTask(String taskId, {required String note});

  /// Deletes a running task and resets the timer.
  Future<void> discardTask(String taskId);

  Future<void> deleteCompletedTask(String taskId);

  /// Changes a completed task's note, time and what it earned.
  Future<void> updateCompletedTask(
    String taskId, {
    required String note,
    required int minutes,
    required int amountCents,
  });

  /// Fires when anything changes, including from another device.
  Stream<void> get changes;

  Future<void> dispose();
}

class SupabaseTimerRepository implements TimerRepository {
  SupabaseTimerRepository(this._client, {required String userId}) {
    PostgresChangeFilter mine() => PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'user_id',
      value: userId,
    );
    void changed(PostgresChangePayload _) => _changes.add(null);
    // Supabase can't match deleted rows to a user, as it only sends their id.
    // So this hears about every delete, and ignores rows that aren't on screen.
    void deleted(PostgresChangePayload payload) {
      if (_fetching > 0 || _knownIds.contains(payload.oldRecord['id'])) {
        _changes.add(null);
      }
    }

    _channel = _client.channel('work-timer-$userId');
    for (final table in ['timers', 'sessions', 'projects', 'tasks']) {
      _channel
        ..onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: table,
          filter: mine(),
          callback: changed,
        )
        ..onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: table,
          callback: deleted,
        );
    }
    _channel.subscribe((status, _) {
      // Catch anything missed while the connection was down.
      if (status == RealtimeSubscribeStatus.subscribed) _changes.add(null);
    });
  }

  final SupabaseClient _client;
  final _changes = StreamController<void>.broadcast();
  late final RealtimeChannel _channel;

  /// Every row in the latest fetch.
  Set<String> _knownIds = const {};
  int _fetching = 0;

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<TimerData> fetch() async {
    _fetching++;
    try {
      final data = await fetchTimerData(_client);
      _knownIds = {
        for (final timer in [
          ...data.timers,
          for (final project in data.projects) ?project.timer,
        ]) ...[timer.id, for (final session in timer.sessions) session.id],
        for (final project in data.projects) ...[
          project.id,
          ?project.runningTaskId,
          for (final task in project.completedTasks) task.id,
        ],
      };
      return data;
    } finally {
      _fetching--;
    }
  }

  @override
  Future<String> createTimer({
    required String name,
    required String colorHex,
    DateTime? endsAt,
    Duration? workedBefore,
  }) async {
    final row = await _client
        .from('timers')
        .insert({
          'name': name,
          'color': colorHex,
          'ends_at': ?endsAt?.toUtc().toIso8601String(),
        })
        .select('id, created_at')
        .single();
    final id = row['id'] as String;
    if (workedBefore != null) {
      // Ends when the timer was created, so it can't overlap what comes next.
      final created = DateTime.parse(row['created_at'] as String).toUtc();
      try {
        await _client.from('sessions').insert({
          'timer_id': id,
          'started_at': created.subtract(workedBefore).toIso8601String(),
          'ended_at': created.toIso8601String(),
        });
      } catch (_) {
        await _client.from('timers').delete().eq('id', id);
        rethrow;
      }
    }
    return id;
  }

  @override
  Future<void> startTimer(String timerId) async {
    await _client.rpc<dynamic>('start_timer', params: {'p_timer_id': timerId});
  }

  @override
  Future<void> pauseTimer(String timerId) async {
    await _client.rpc<dynamic>('pause_timer', params: {'p_timer_id': timerId});
  }

  @override
  Future<void> resetTimers(Set<String> timerIds) async {
    await _client
        .from('sessions')
        .delete()
        .inFilter('timer_id', timerIds.toList());
  }

  @override
  Future<void> deleteSession(String sessionId) async {
    await _client.from('sessions').delete().eq('id', sessionId);
  }

  @override
  Future<void> updateSession(
    String sessionId, {
    required DateTime startedAt,
    required DateTime endedAt,
  }) async {
    await _client
        .from('sessions')
        .update({
          'started_at': startedAt.toUtc().toIso8601String(),
          'ended_at': endedAt.toUtc().toIso8601String(),
        })
        .eq('id', sessionId)
        // Only a finished one, so that this can't stop a running session.
        .not('ended_at', 'is', null);
  }

  @override
  Future<void> deleteTimers(Set<String> timerIds) async {
    // The database deletes their sessions too.
    await _client.from('timers').delete().inFilter('id', timerIds.toList());
  }

  @override
  Future<void> createProject({
    required String name,
    required String colorHex,
    required int hourlyRateCents,
    int? taskMinutes,
    EarlierWork? earlierWork,
  }) async {
    final row = await _client
        .from('projects')
        .insert({
          'name': name,
          'color': colorHex,
          'hourly_rate_cents': hourlyRateCents,
          'task_minutes': ?taskMinutes,
        })
        .select('id, created_at')
        .single();
    if (earlierWork != null) {
      try {
        await _client.from('tasks').insert({
          'project_id': row['id'],
          'status': 'completed',
          'kind': TaskKind.earlier.value,
          'note': earlierWorkNote,
          'minutes': earlierWork.minutes,
          'hourly_rate_cents': earlierWork.hourlyRateCents,
          'amount_cents': earlierWork.amountCents,
          'completed_at': row['created_at'],
        });
      } catch (_) {
        await _client.from('projects').delete().eq('id', row['id'] as String);
        rethrow;
      }
    }
  }

  @override
  Future<void> deleteProject(String projectId) async {
    // The database deletes everything in it too.
    await _client.from('projects').delete().eq('id', projectId);
  }

  @override
  Future<void> startTask(String projectId) async {
    try {
      await _client.rpc<dynamic>(
        'start_task',
        params: {'p_project_id': projectId},
      );
    } on PostgrestException catch (error) {
      // Postgres's code for a unique violation.
      if (error.code == '23505') throw const TaskAlreadyRunning();
      rethrow;
    }
  }

  @override
  Future<void> completeTask(String taskId, {required String note}) async {
    await _client.rpc<dynamic>(
      'complete_task',
      params: {'p_task_id': taskId, 'p_note': note},
    );
  }

  @override
  Future<void> discardTask(String taskId) async {
    await _client.rpc<dynamic>('discard_task', params: {'p_task_id': taskId});
  }

  @override
  Future<void> deleteCompletedTask(String taskId) async {
    await _client
        .from('tasks')
        .delete()
        .eq('id', taskId)
        .eq('status', 'completed');
  }

  @override
  Future<void> updateCompletedTask(
    String taskId, {
    required String note,
    required int minutes,
    required int amountCents,
  }) async {
    await _client
        .from('tasks')
        .update({'note': note, 'minutes': minutes, 'amount_cents': amountCents})
        .eq('id', taskId)
        .eq('status', 'completed');
  }

  @override
  Future<void> dispose() async {
    await _client.removeChannel(_channel);
    await _changes.close();
  }
}

/// Supabase returns at most this many rows per request.
const _pageSize = 1000;

/// Every row of a query, however many there are.
Future<List<Map<String, dynamic>>> _fetchAll(
  PostgrestTransformBuilder<List<Map<String, dynamic>>> Function() query,
) async {
  final all = <Map<String, dynamic>>[];
  for (var from = 0; ; from += _pageSize) {
    final rows = await query().range(from, from + _pageSize - 1);
    all.addAll(rows);
    if (rows.length < _pageSize) return all;
  }
}

DateTime? _time(Object? value) =>
    value == null ? null : DateTime.parse(value as String).toLocal();

/// Everything for the signed-in user.
Future<TimerData> fetchTimerData(SupabaseClient client) async {
  final (timerRows, sessionRows, projectRows, taskRows) = await (
    _fetchAll(
      () => client
          .from('timers')
          .select('id, name, color, ends_at, created_at, project_id')
          .order('created_at', ascending: false)
          .order('id', ascending: true),
    ),
    _fetchAll(
      () => client
          .from('sessions')
          .select('id, timer_id, started_at, ended_at')
          .order('started_at', ascending: false)
          .order('id', ascending: true),
    ),
    _fetchAll(
      () => client
          .from('projects')
          .select(
            'id, name, color, hourly_rate_cents, task_minutes, created_at',
          )
          .order('created_at', ascending: false)
          .order('id', ascending: true),
    ),
    _fetchAll(
      () => client
          .from('tasks')
          .select(
            'id, project_id, status, kind, note, minutes, hourly_rate_cents, '
            'amount_cents, created_at, completed_at',
          )
          .order('completed_at', ascending: false)
          .order('id', ascending: true),
    ),
  ).wait;

  final sessions = <String, List<TimerSession>>{};
  for (final row in sessionRows) {
    final session = TimerSession.fromJson(row);
    sessions.putIfAbsent(session.timerId, () => []).add(session);
  }
  final running = <String, ({String id, DateTime startedAt})>{};
  final completed = <String, List<CompletedTask>>{};
  for (final row in taskRows) {
    final id = row['id'] as String;
    final projectId = row['project_id'] as String;
    if (row['status'] == 'running') {
      running[projectId] = (id: id, startedAt: _time(row['created_at'])!);
      continue;
    }
    completed
        .putIfAbsent(projectId, () => [])
        .add(
          CompletedTask(
            id: id,
            kind: TaskKind.fromValue(row['kind'] as String?),
            note: row['note'] as String,
            minutes: row['minutes'] as int,
            hourlyRateCents: row['hourly_rate_cents'] as int,
            amountCents: row['amount_cents'] as int,
            completedAt: _time(row['completed_at'])!,
          ),
        );
  }

  return TimerData.from(
    timers: [
      for (final row in timerRows)
        WorkTimer(
          id: row['id'] as String,
          name: row['name'] as String,
          colorHex: row['color'] as String,
          endsAt: _time(row['ends_at']),
          createdAt:
              running[row['project_id']]?.startedAt ?? _time(row['created_at']),
          projectId: row['project_id'] as String?,
          sessions: sessions[row['id']] ?? const [],
        ),
    ],
    projects: [
      for (final row in projectRows)
        Project(
          id: row['id'] as String,
          name: row['name'] as String,
          colorHex: row['color'] as String,
          hourlyRateCents: row['hourly_rate_cents'] as int,
          taskMinutes: row['task_minutes'] as int?,
          runningTaskId: running[row['id']]?.id,
          completedTasks: completed[row['id']] ?? const [],
        ),
    ],
  );
}
